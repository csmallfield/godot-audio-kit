# SPDX-License-Identifier: Apache-2.0
@tool
## Live playback through the native mixer: the same recipes and cue maps as
## the baked path, mixed at play time instead of baked to a WAV.
##
## Hits are rendered once (memoised), registered with the mixer and scheduled
## at exact frames on a timeline, so seeking keeps them. Game events can fire
## extra one-shots with `trigger()`, and `voice_start()` runs continuous
## synths whose parameters glide while they play (engines, wind, drones).
## The shared reverb send and the master chain run live too.
##
## Loudness and normalize steps in a master chain need the whole piece to
## measure: `prepare()` measures them once by rendering the scheduled
## timeline offline, then plays it with that fixed gain. Hits added later
## (triggers, voices) don't move it. Every other master effect runs live.
##
## Needs the native core; `AKLive.available()` says whether it's built.
class_name AKLive
extends RefCounted

## Effects, triggers and voices play on bus 0; each song lane gets its own
## bus (`lane_bus()`), so lanes have faders and duck under the effects.
const FX_BUS := 0
const _FIRST_LANE_BUS := 16

## The AudioStream to give an AudioStreamPlayer (an AKLiveStream).
var stream: AudioStream
## Fixed master gain (dB) each loudness/normalize step measured, in order.
var measured_db: Array[float] = []

var _cue_map: AKCueMap
var _ids := {}
var _buffers := {}
var _counts := {}
var _length_frames := 0
var _end_frame := 0
var _lane_buses := {}
var _bus_fx := {}
var _probe_song: AKSong
var _music_song: AKSong
var _music_intensity := 1.0
## Game parameters: name -> {value, target, rate (per second, 0 = there)}.
var _params := {}
var _param_frame := -1
## The scene each parameter last asked for, so it only asks on a change.
var _param_scene := {}
## How many times a parameter retuned an insert chain in place, and how many
## times it had to set one afresh (the chain restarts: the native core is too
## old, or a setting changed a buffer's size).
## Automation as it's laid on the mixer: the stretches of straight play, each
## [the frame it starts at, its shift in seconds] (a looped section starts a
## new one every pass), and the frame song time 0 would be at with no shift.
var _auto_segs: Array = []
var _auto_origin := 0
## Faders set from outside (set_lane_gain, set_bus_gain): bus -> linear gain.
var _bus_trim := {}
var parameter_retunes := 0
var parameter_restarts := 0

## Game triggers. A pooled cue (pool()) plays one of a few variants rendered
## up front, picked at random without repeating, at the nearest prepared
## intensity: no rendering on the frame of the event. Unpooled triggers render
## on first use and are cached; at most `max_trigger_buffers` of those are
## kept (oldest dropped), so a long session doesn't grow without bound.
var max_trigger_buffers := 128
## The random source for pooled picks (seed it for repeatable runs).
var rng := RandomNumberGenerator.new()
## Microseconds the last trigger() spent rendering (0 for pooled cues).
var last_trigger_render_usec := 0
var _pools := {}            # String cue -> {recipe, steps: PackedFloat64Array, ids: Array, last: PackedInt32Array, data}
var _trigger_keys := {}     # bake key -> true, oldest first (unpooled trigger cache)

## Live sequencer: how far ahead (seconds) update() renders and schedules
## song notes. Edits and section changes land after at most this long when
## quantized to "now"; bar and section changes land exactly on the boundary
## as long as it's further away than this.
var lookahead_s := 0.5
## Emitted when a section starts sounding (from update(), once the mixer
## reaches `frame`; it was scheduled a lookahead earlier).
signal section_started(section_name: String, frame: int)
## Emitted when a section is scheduled, a lookahead before it sounds: the
## moment to prepare visuals that must land with it.
signal section_scheduled(section_name: String, frame: int)
## Emitted when the live sequencer reaches the end with nothing to follow.
signal song_finished()

const _SONG_TAG := 3
var _seq_song: AKSong
var _seq_follow := &"song"
var _seq_origin := 0
var _seq_until := 0
var _seq_inst: Dictionary = {}
var _seq_queue := -1
## The section to go on to after the queued one (a bridge's destination), or -1.
var _seq_then := -1
## How many of _seq_layout's entries are the song's own sections; the rest are bridges.
var _seq_sections := 0
## "from\tto" -> {leave, first, count}: where a bridge's sections are in _seq_layout.
var _seq_bridges := {}
var _seq_takes := {}
var _seq_counts := {}
var _seq_pan := {}
var _seq_layout := []
var _seq_announce := []


static func available() -> bool:
	return ClassDB.class_exists(&"AKLiveStream")


func _init() -> void:
	if available():
		stream = ClassDB.instantiate(&"AKLiveStream")
	else:
		push_error("AKLive: the native core isn't built (see native/README.md)")


## The mixer's position on its timeline, in frames at AK.sample_rate.
func get_frame() -> int:
	return stream.get_frame()


## The frame being heard now: the mixer's position less what the audio
## output still holds (its latency), plus the time since Godot last mixed.
## What a player playing along heard when they pressed a key.
func heard_frame() -> float:
	return float(stream.get_frame()) + (minf(AudioServer.get_time_since_last_mix(), 0.1) - AudioServer.get_output_latency()) * AK.sample_rate


func seek(seconds: float) -> void:
	stream.seek_frame(roundi(seconds * AK.sample_rate))


## Set up the reverb and master chain from `cue_map`, schedule every cue (and
## the song's notes), and measure any loudness steps. Returns the placements
## like render_cues' `cues`. `length_s` is the picture length (for end_fade_s).
##
## `live_song`: sequence the song's notes as they play (song_play) instead of
## scheduling them all now, so it can be edited, queued and looped while it
## plays. Loudness is still measured with the song in.
func prepare(cues: Array, cue_map: AKCueMap, fps := 30.0, length_s := 0.0, song: AKSong = null, live_song := false) -> Array:
	_cue_map = cue_map
	stream.clear()
	_counts.clear()
	var sr := AK.sample_rate
	var placed := []
	var end := roundi(length_s * sr)
	var send_end := 0
	for c: Dictionary in cues:
		if String(c.get("data", {}).get("source", "")) == "song":
			continue
		var name := String(c.get("name", ""))
		var t: float = float(c.time) if c.has("time") else float(c.get("frame", 0.0)) / fps
		var recipe := cue_map.recipe_for(StringName(name))
		if recipe == null:
			placed.append({name = name, time = t, missing = true})
			continue
		var idx: int = _counts.get(name, 0)
		_counts[name] = idx + 1
		var intensity := float(c.get("intensity", 1.0))
		var data: Dictionary = c.get("data", {})
		var id := _buffer_for(recipe, intensity, data, idx)
		var buf: AKBuffer = _buffers[id]
		var at := roundi((t + recipe.offset_s) * sr)
		stream.schedule(id, at, 1.0, 1.0, buf.send, 1)
		end = maxi(end, at + buf.frames())
		if buf.send > 0.0:
			send_end = maxi(send_end, at + buf.frames())
		placed.append({name = name, time = t, sample = at, intensity = intensity, frames = buf.frames()})
	_probe_song = song if live_song else null
	_seq_song = null
	_auto_segs.clear()
	_auto_origin = 0
	if stream.has_method(&"clear_automation"):
		stream.clear_automation()
	_apply_group_fx(song, true)
	if song:
		var r := _schedule_song(song, live_song)
		end = maxi(end, r.end)
		send_end = maxi(send_end, r.send_end)
		if not live_song and not song.group_automation.is_empty():
			_auto_segs = [[0, 0.0]]
			_lay_automation(song)
	var rv := cue_map.reverb
	var has_send := send_end > 0
	# Always on: triggers, voices and live-sequenced notes added later send to
	# it too (a reverb of silence is silence, so a bake still matches).
	stream.set_reverb(true, float(rv.get("room", 0.5)), float(rv.get("damp", 0.5)), float(rv.get("width", 1.0)),
		StringName(rv.get("quality", &"full")) == &"small", AKDsp.db_to_gain(float(rv.get("return_db", 0.0))))
	if has_send:
		var room := clampf(float(rv.get("room", 0.5)), 0.0, 1.0)
		var tail := float(rv.get("tail_s", -1.0))
		end = maxi(end, send_end + roundi((tail if tail >= 0.0 else 0.3 + 2.2 * room) * sr))
	_end_frame = end
	_apply_duck()
	if song:
		_music_song = song
		set_music_intensity(song.intensity, 0.0)
		_apply_bus_levels(0.0, true)
	_length_frames = roundi(length_s * sr) if cue_map.end_fade_s > 0.0 and length_s > 0.0 else end
	_length_frames += AK.master_tail_frames(cue_map.master_fx, sr)
	_build_chain(length_s)
	if _probe_song:
		song_play(_probe_song)
	return placed


## Frames the prepared piece lasts (what render_cues' mix would hold).
func length_frames() -> int:
	return _length_frames


## The bus a song lane plays on: its own, or its group's (AKSong.lane_groups:
## an arrangement's track), so a track's lanes share one fader, meter and
## insert chain. `song` defaults to the one playing or prepared.
func lane_bus(lane: Variant, song: AKSong = null) -> int:
	var s := song if song else (_seq_song if _seq_song else _music_song)
	var key := StringName(s.group_of(lane) if s else String(lane))
	if not _lane_buses.has(key):
		_lane_buses[key] = _FIRST_LANE_BUS + _lane_buses.size()
		_apply_duck()
	return _lane_buses[key]


## Put `song`'s track inserts (AKSong.group_fx) on their buses. `fresh`
## restarts every chain (a new play from its first frame, as a bake starts);
## otherwise only chains whose settings changed restart.
func _apply_group_fx(song: AKSong, fresh: bool) -> void:
	var want := {}
	if song:
		for g in song.group_fx:
			var fx := _fx_specs(song, String(g), fresh)
			if fx.is_empty():
				continue
			var compiled := []
			for spec in fx:
				compiled.append(AKStreamFx.compile(spec))
			want[lane_bus(g, song)] = compiled
	for bus in _bus_fx.keys():
		if not want.has(bus):
			stream.set_bus_fx(bus, [])
			_bus_fx.erase(bus)
	for bus in want:
		if fresh or not _bus_fx.has(bus):
			stream.set_bus_fx(bus, want[bus])
		elif var_to_str(_bus_fx[bus]) != var_to_str(want[bus]):
			# The same effects with other settings keep running; a chain of
			# another shape starts afresh.
			if not (stream.has_method(&"retune_bus_fx") and stream.retune_bus_fx(bus, want[bus])):
				stream.set_bus_fx(bus, want[bus])
		_bus_fx[bus] = want[bus]


## A group's insert specs as they are now: with the parameters' values, and
## (unless `base`) each automated setting at the value its lane has now.
func _fx_specs(song: AKSong, group: String, base := false) -> Array:
	var fx := song.fx_at(group, _parameter_values(song)) if not song.parameters.is_empty() else song.fx_of(group)
	var lanes: Array = song.automation_by_group().get(group, {}).get("fx", []) if not song.group_automation.is_empty() else []
	if lanes.is_empty() or base:
		return fx
	var out := []
	for spec: Dictionary in fx:
		out.append(spec.duplicate(true))
	var t := _song_time()
	for lane: Dictionary in lanes:
		var i := int(lane.get("index", -1))
		if i >= 0 and i < out.size():
			out[i][String(lane.key)] = AKAutomation.lane_value(lane, t)
	return out


## Song time (seconds) at the mixer's position, by the stretch playing now.
func _song_time() -> float:
	var now: int = stream.get_frame()
	var shift := 0.0
	for seg: Array in _auto_segs:
		if int(seg[0]) <= now:
			shift = float(seg[1])
	return float(now - _auto_origin) / AK.sample_rate - shift


## True when the native mixer has a balance and a send level on each bus (a
## track's pan and send move there; an older core has them in each note).
func _bus_mix() -> bool:
	return stream.has_method(&"set_bus_mix")


## Lay the song's automation on the mixer for the stretches in `_auto_segs`:
## a curve per automated level, pan and send, and the changes to each automated
## insert, at the frames a bake has them.
func _lay_automation(song: AKSong = null) -> void:
	if not stream.has_method(&"set_bus_curve"):
		return
	stream.clear_automation()
	if song == null:
		song = _seq_song if _seq_song else _music_song
	if song == null or song.group_automation.is_empty():
		return
	if _auto_segs.is_empty():
		if _seq_inst.is_empty():
			return
		_auto_origin = _seq_origin
		_auto_segs = [[int(_seq_inst.start_f), float(_seq_inst.shift)]]
	var sr := AK.sample_rate
	var auto := song.automation_by_group()
	var far := 1 << 46
	for g: String in auto:
		var bus := lane_bus(g, song)
		for kind: String in ["gain", "pan", "send"]:
			if not auto[g].has(kind):
				continue
			var base := AKAutomation.curve(auto[g][kind].points, sr)
			var frames := PackedInt64Array()
			var values := PackedFloat64Array()
			for k in _auto_segs.size():
				var off := _auto_origin + roundi(float(_auto_segs[k][1]) * sr)
				var part := base
				if _auto_segs.size() > 1:
					var a := int(_auto_segs[k][0]) if k > 0 else -far
					var b := int(_auto_segs[k + 1][0]) if k + 1 < _auto_segs.size() else far
					part = AKAutomation.window(base[0], base[1], a - off, b - off)
				for i in (part[0] as PackedInt64Array).size():
					frames.append(int(part[0][i]) + off)
					values.append(float(part[1][i]))
			stream.set_bus_curve(bus, kind, frames, values)
		if auto[g].has("fx"):
			var specs := _fx_specs(song, g, true)
			var frames := PackedInt64Array()
			var indices := PackedInt32Array()
			var compiled := []
			for k in _auto_segs.size():
				var off := _auto_origin + roundi(float(_auto_segs[k][1]) * sr)
				var a := int(_auto_segs[k][0])
				var to_s := float(int(_auto_segs[k + 1][0]) - off) / sr if k + 1 < _auto_segs.size() else INF
				var evs := AKAutomation.fx_events(specs, auto[g].fx, sr, maxf(0.0, float(a - off) / sr), to_s)
				for i in (evs.frames as PackedInt64Array).size():
					frames.append(int(evs.frames[i]) + off)
					indices.append(int(evs.indices[i]))
					compiled.append(evs.compiled[i])
			stream.set_bus_fx_events(bus, frames, indices, compiled)


## Peak levels of the last mixed block (linear, after faders and inserts):
## {lane or group name: [left, right], "master": [left, right]}. For meters.
func levels() -> Dictionary:
	var p: Dictionary = stream.get_peaks()
	var out := {}
	for k in _lane_buses:
		if p.has(_lane_buses[k]):
			out[String(k)] = p[_lane_buses[k]]
	out["master"] = p.get("out", [0.0, 0.0])
	return out


## Vertical remix: set the music's intensity (0..1, see
## AKSong.intensity_lanes); its lanes fade in and out over about `glide_s`.
func set_music_intensity(x: float, glide_s := 1.0) -> void:
	_music_intensity = clampf(x, 0.0, 1.0)
	_apply_bus_levels(glide_s)


## Each music bus's fader: its group's level (AKSong.group_mix), times its
## intensity fade, times what the parameters add to the group's level (against
## what the song was compiled with), times a fader set from outside
## (set_lane_gain); and its group's pan and send.
func _apply_bus_levels(glide_s: float, reset := false) -> void:
	var song := _seq_song if _seq_song else _music_song
	if song == null:
		return
	var values := _parameter_values(song)
	var on_bus := _bus_mix()
	var gains := {}   # bus -> linear gain
	var groups := {}
	for g in song.group_mix:
		groups[String(g)] = true
	for g: String in song.parameter_groups():
		groups[g] = true
	for g: String in groups:
		var gm := song.mix_of(g)
		var bus := lane_bus(g, song)
		gains[bus] = (AKDsp.db_to_gain(float(gm.get("gain_db", 0.0))) if on_bus else 1.0) * _parameter_gain(song, g, values)
		if on_bus:
			stream.set_bus_mix(bus, clampf(float(gm.get("pan", 0.0)), -1.0, 1.0), float(gm.send) if gm.has("send") else 1.0, glide_s)
	var fades := {}
	for lane in song.intensity_lanes:
		fades[lane_bus(lane, song)] = song.intensity_gain(lane, _music_intensity)
	for bus in fades:
		gains[bus] = float(gains.get(bus, 1.0)) * float(fades[bus])
	for bus in _bus_trim:
		if not gains.has(bus):
			gains[bus] = 1.0
	if reset:
		# A song starting: buses it doesn't use go back to plain.
		for k in _lane_buses:
			var bus: int = _lane_buses[k]
			if not gains.has(bus):
				gains[bus] = 1.0
				if on_bus:
					stream.set_bus_mix(bus, 0.0, 1.0, 0.0)
	for bus in gains:
		stream.set_bus_gain(bus, float(gains[bus]) * float(_bus_trim.get(bus, 1.0)), glide_s)


func _parameter_gain(song: AKSong, group: String, values: Dictionary) -> float:
	if song.parameters.is_empty():
		return 1.0
	return AKDsp.db_to_gain(song.parameter_gain_db(group, values) - song.parameter_gain_db(group, {}))


## The parameters' values now, for `song` ({name: value}).
func _parameter_values(song: AKSong) -> Dictionary:
	var out := {}
	for p: Dictionary in song.parameters:
		var n := String(p.name)
		out[n] = float(_params[n].value) if _params.has(n) else float(p.get("value", p.get("default", 0.0)))
	return out


## Set a game parameter of the song (AKSong.parameters, from an arrangement's
## parameters): the levels and effect settings linked to it move there over
## `glide_s`, and a parameter with scenes switches to the one for its value on
## the next bar, through the song's transitions. Values keep across songs, so
## set one before or after starting the music. Call update() every frame
## while one glides (AKLivePlayer does).
func set_parameter(parameter_name: String, value: float, glide_s := 0.0) -> void:
	var cur := get_parameter(parameter_name)
	var st: Dictionary = _params.get(parameter_name, {value = cur, target = cur, rate = 0.0})
	st.target = value
	if glide_s <= 0.0 or is_equal_approx(cur, value):
		st.value = value
		st.rate = 0.0
	else:
		st.rate = absf(value - float(st.value)) / glide_s
	_params[parameter_name] = st
	_param_frame = stream.get_frame()
	_apply_parameters()


## A parameter's value now (mid-glide, where the glide has got to).
func get_parameter(parameter_name: String) -> float:
	if _params.has(parameter_name):
		return float(_params[parameter_name].value)
	var song := _seq_song if _seq_song else _music_song
	if song:
		for p: Dictionary in song.parameters:
			if String(p.name) == parameter_name:
				return float(p.get("value", p.get("default", 0.0)))
	return 0.0


## Move gliding parameters on by the time since the last call.
func _advance_parameters() -> void:
	var now: int = stream.get_frame()
	var dt := float(now - _param_frame) / AK.sample_rate if _param_frame >= 0 else 0.0
	_param_frame = now
	var moved := false
	for n in _params:
		var st: Dictionary = _params[n]
		if float(st.rate) <= 0.0:
			continue
		st.value = move_toward(float(st.value), float(st.target), float(st.rate) * maxf(dt, 0.0))
		if is_equal_approx(float(st.value), float(st.target)):
			st.value = st.target
			st.rate = 0.0
		moved = true
	if moved:
		_apply_parameters()


## Put the parameters' values on the mix: bus levels, insert settings (retuned
## in place when the native core can), and the scene a parameter asks for.
func _apply_parameters() -> void:
	var song := _seq_song if _seq_song else _music_song
	if song == null or song.parameters.is_empty():
		return
	var values := _parameter_values(song)
	_apply_bus_levels(0.03)
	for g: String in song.base_group_fx:
		var compiled := []
		for spec in _fx_specs(song, g):
			compiled.append(AKStreamFx.compile(spec))
		var bus := lane_bus(g, song)
		if compiled.is_empty() or (_bus_fx.has(bus) and var_to_str(_bus_fx[bus]) == var_to_str(compiled)):
			continue
		if _bus_fx.has(bus) and stream.has_method(&"retune_bus_fx") and stream.retune_bus_fx(bus, compiled):
			parameter_retunes += 1
		else:
			stream.set_bus_fx(bus, compiled)
			parameter_restarts += 1
		_bus_fx[bus] = compiled
	if _seq_song == song and not _seq_inst.is_empty() and _seq_follow == &"loop":
		for p: Dictionary in song.parameters:
			if (p.get("scenes", []) as Array).is_empty():
				continue
			var want := AKSong.scene_at(p, float(values[String(p.name)]))
			if want == "" or _param_scene.get(String(p.name), "") == want:
				continue
			_param_scene[String(p.name)] = want
			var heading := int(_seq_then) if _seq_then >= 0 else (int(_seq_queue) if _seq_queue >= 0 else int(_seq_inst.si))
			if heading < _seq_sections and String(_seq_layout[heading].name) == want:
				continue
			song_queue(want, &"bar")


func get_music_intensity() -> float:
	return _music_intensity


## Glide the shared reverb to another space (`settings` as AKCueMap.reverb:
## room, damp, width, return_db) over about `glide_s`. Tails carry on into
## the new space; the quality (small or full) stays as prepared.
func set_reverb_space(settings: Dictionary, glide_s := 0.6) -> void:
	stream.set_reverb_params(float(settings.get("room", 0.5)), float(settings.get("damp", 0.5)),
		float(settings.get("width", 1.0)), AKDsp.db_to_gain(float(settings.get("return_db", 0.0))), glide_s)


## The reverb the cue map gave prepare().
func default_reverb() -> Dictionary:
	return _cue_map.reverb if _cue_map else {}


## Fade a song lane to `db` over about `glide_s` (0 = at once).
func set_lane_gain(lane: StringName, db: float, glide_s := 0.1) -> void:
	set_bus_gain(lane_bus(lane), db, glide_s)


## Fade a bus (FX_BUS or a lane bus) to `db`.
func set_bus_gain(bus: int, db: float, glide_s := 0.1) -> void:
	if bus >= _FIRST_LANE_BUS:
		# A lane's fader multiplies whatever the song itself puts on its bus.
		_bus_trim[bus] = AKDsp.db_to_gain(db)
		if _seq_song or _music_song:
			_apply_bus_levels(glide_s)
			return
	stream.set_bus_gain(bus, AKDsp.db_to_gain(db), glide_s)


func _apply_duck() -> void:
	var dk := _cue_map.duck_settings() if _cue_map else {}
	for lane in _lane_buses:
		if dk.is_empty():
			stream.set_bus_duck(_lane_buses[lane], -1, 0.0, 1.0, 0.01, 0.3)
		else:
			stream.set_bus_duck(_lane_buses[lane], FX_BUS, dk.depth_db, AKDsp.db_to_gain(dk.full_at_db), dk.attack_s, dk.release_s)


## Fire a cue now (plus `delay_s`), outside the prepared timeline: for game
## events. Uses the cue map given to prepare() or `cue_map`.
## `gain_db` and `pan` (-1..1, a balance on the stereo sound) place it, as
## AKLivePlayer.trigger_at does from a position. A pooled cue (pool()) with
## no `data` of its own plays a prepared variant; anything else renders on
## first use (see last_trigger_render_usec).
func trigger(cue_name: StringName, intensity := 1.0, data := {}, delay_s := 0.0, cue_map: AKCueMap = null, gain_db := 0.0, pan := 0.0) -> void:
	last_trigger_render_usec = 0
	var id := -1
	var recipe: AKRecipe
	var pool: Dictionary = _pools.get(String(cue_name), {}) if cue_map == null and data.is_empty() else {}
	if not pool.is_empty():
		recipe = pool.recipe
		id = _pick(pool, intensity)
	else:
		var map := cue_map if cue_map else _cue_map
		recipe = map.recipe_for(cue_name) if map else null
		if recipe == null:
			push_warning("AKLive: no recipe for cue '%s'" % cue_name)
			return
		var idx: int = _counts.get(String(cue_name), 0)
		_counts[String(cue_name)] = idx + 1
		var key := AK.bake_key(recipe, intensity, data, idx)
		if not _ids.has(key):
			var t0 := Time.get_ticks_usec()
			id = _buffer_for(recipe, intensity, data, idx)
			last_trigger_render_usec = Time.get_ticks_usec() - t0
			_trigger_keys[key] = true
			_evict_triggers()
		else:
			id = _ids[key]
			if _trigger_keys.has(key):      # most recently used last
				_trigger_keys.erase(key)
				_trigger_keys[key] = true
	var buf: AKBuffer = _buffers[id]
	var g := AKDsp.db_to_gain(gain_db)
	var gl := g * (1.0 - pan if pan > 0.0 else 1.0)
	var gr := g * (1.0 + pan if pan < 0.0 else 1.0)
	stream.play_now(id, gl, gr, g * buf.send, roundi(maxf(0.0, delay_s + recipe.offset_s) * AK.sample_rate))


## Prepare `cue_name` for game triggers: render `variants` takes of its recipe
## (seeded by the recipe's `vary`, so give it some) at `intensity_steps`
## intensities spread over 0..1 (1 step: intensity 1 only; recipes without an
## intensity binding always use one step). Later triggers pick a variant at
## random, never the one just played, at the nearest step, and render nothing.
## Call it at load, off the critical path. Returns the buffers rendered.
func pool(cue_name: StringName, variants := 8, intensity_steps := 1, cue_map: AKCueMap = null) -> int:
	var map := cue_map if cue_map else _cue_map
	var recipe := map.recipe_for(cue_name) if map else null
	if recipe == null:
		push_warning("AKLive: no recipe for cue '%s'" % cue_name)
		return 0
	var n := maxi(variants, 1)
	if recipe.vary.is_empty():
		n = mini(n, recipe.round_robin) if recipe.round_robin > 0 else 1       # else every take would be identical
	elif recipe.vary_variants > 0:
		n = mini(n, recipe.vary_variants)
	var steps := PackedFloat64Array()
	var k := maxi(intensity_steps, 1) if recipe.bind.has("intensity") else 1
	for i in k:
		steps.append(1.0 if k == 1 else float(i) / float(k - 1))
	var ids := []
	var last := PackedInt32Array()
	for st in steps:
		var row: Array[int] = []
		for v in n:
			row.append(_buffer_for(recipe, st, {}, v))
		ids.append(row)
		last.append(-1)
	_pools[String(cue_name)] = {recipe = recipe, steps = steps, ids = ids, last = last}
	return n * k


## True when `cue_name` has a pool.
func is_pooled(cue_name: StringName) -> bool:
	return _pools.has(String(cue_name))


## The variant pool's shape: {variants, steps} ({} if not pooled).
func pool_info(cue_name: StringName) -> Dictionary:
	var p: Dictionary = _pools.get(String(cue_name), {})
	if p.is_empty():
		return {}
	return {variants = (p.ids[0] as Array).size(), steps = p.steps}


func _pick(pool: Dictionary, intensity: float) -> int:
	var steps: PackedFloat64Array = pool.steps
	var si := 0
	for i in steps.size():
		if absf(steps[i] - intensity) < absf(steps[si] - intensity):
			si = i
	var row: Array = pool.ids[si]
	var last: PackedInt32Array = pool.last
	var v := 0
	if row.size() > 1:
		v = rng.randi_range(0, row.size() - 2)
		if last[si] >= 0 and v >= last[si]:
			v += 1
	last[si] = v
	pool.last = last
	return row[v]


func _evict_triggers() -> void:
	while _trigger_keys.size() > maxi(max_trigger_buffers, 1):
		var key: String = _trigger_keys.keys()[0]
		_trigger_keys.erase(key)
		var id: int = _ids.get(key, -1)
		_ids.erase(key)
		if id >= 0:
			_buffers.erase(id)
			stream.remove_buffer(id)     # hits already playing keep their copy


## Play any AKBuffer now (gain in dB, send 0..1).
func play_buffer(buf: AKBuffer, gain_db := 0.0, send := -1.0, delay_s := 0.0) -> void:
	var id: int = stream.add_buffer(buf.l, buf.r)
	_buffers[id] = buf
	var g := AKDsp.db_to_gain(gain_db)
	stream.play_now(id, g, g, g * (send if send >= 0.0 else buf.send), roundi(delay_s * AK.sample_rate))


## Start a continuous voice (see loop_start for recipe loops). `params`:
## shape (sine, saw, square, triangle, noise), freq_hz, gain, cutoff_hz (0 = no filter), q, pan, send, width
## (square pulse width), noise (0..1 noise mixed in), attack_s, seed.
func voice_start(params: Dictionary) -> int:
	return stream.voice_start(params)


## Start a loop voice: `recipe` rendered once, made seamless (its last
## `xfade_s` crossfaded into its start) and played round and round. `params`
## as voice_start, plus `rate` (playback speed, 1 = as rendered; glide it
## like any parameter: an engine's rpm). Render the recipe long enough to not
## sound repetitive (a second or more) through its own length parameters.
## The loop plays in mono through the voice's pan.
func loop_start(recipe: AKRecipe, params := {}, xfade_s := 0.1, intensity := 1.0, data := {}) -> int:
	var key := "loop:%s:%s" % [AK.bake_key(recipe, intensity, data), snappedf(xfade_s, 1e-4)]
	var id: int
	if _ids.has(key):
		id = _ids[key]
	else:
		var loop := make_loop(AK.render(recipe, intensity, data), xfade_s)
		if loop.frames() < 8:
			push_warning("AKLive: recipe too short to loop")
			return -1
		id = stream.add_buffer(loop.l, loop.r)
		_ids[key] = id
		_buffers[id] = loop
	var p := params.duplicate()
	p["shape"] = "loop"
	p["buffer"] = id
	p["send"] = float(params.get("send", recipe.send))
	return stream.voice_start(p)


## A seamless loop from `buf`: its last `xfade_s` is faded out over its first
## (equal power, which suits noisy and dense material), so the end runs
## straight back into the start. The loop is `xfade_s` shorter than `buf`.
static func make_loop(buf: AKBuffer, xfade_s := 0.1) -> AKBuffer:
	var n := buf.frames()
	var x := clampi(roundi(xfade_s * buf.sample_rate), 1, n / 2)
	var length := n - x
	var out := AKBuffer.new(0, buf.sample_rate)
	out.l = buf.l.slice(0, length)
	out.r = buf.r.slice(0, length)
	for i in x:
		var t := (float(i) + 0.5) / x
		var gi := sin(t * PI * 0.5)
		var go := cos(t * PI * 0.5)
		out.l[i] = buf.l[i] * gi + buf.l[length + i] * go
		out.r[i] = buf.r[i] * gi + buf.r[length + i] * go
	return out


## Glide a voice parameter to `value` over roughly `glide_s`.
func voice_set(id: int, param: String, value: float, glide_s := 0.05) -> void:
	stream.voice_set(id, param, value, glide_s)


func voice_stop(id: int, release_s := 0.1) -> void:
	stream.voice_stop(id, release_s)


## Render `frames` offline from the current position (tests, previews).
func render_offline(frames: int) -> AKBuffer:
	var res: Array = stream.render_offline(frames)
	var b := AKBuffer.new(0, AK.sample_rate)
	b.l = res[0]
	b.r = res[1]
	return b


## Render `frames` offline with update() between chunks, as playback runs
## the sequencer: what a listener would hear, for tests and reviews.
func render_playing(frames: int, chunk_s := 0.02) -> AKBuffer:
	var out := AKBuffer.new(0, AK.sample_rate)
	var chunk := maxi(64, roundi(chunk_s * AK.sample_rate))
	while out.frames() < frames:
		update()
		var part := render_offline(mini(chunk, frames - out.frames()))
		out.l.append_array(part.l)
		out.r.append_array(part.r)
	return out


# ------------------------------------------------------------------ live sequencer

## Play `song` on the timeline, its notes rendered as they come up rather
## than all at prepare(). Call update() regularly (AKLivePlayer and the bridge
## do, every frame). `follow`: "song" plays sections in order and stops,
## "loop" repeats the current section until song_queue() moves on.
## `section` starts there instead of the top; `delay_s` from now.
func song_play(song: AKSong, follow: StringName = &"song", section := "", delay_s := 0.0) -> void:
	song_stop()
	_seq_announce.clear()
	_seq_song = song
	_music_song = song
	_seq_follow = follow
	set_music_intensity(song.intensity, 0.0)
	_lay_out(song)
	_seq_takes.clear()
	_seq_counts.clear()
	_seq_pan.clear()
	_seq_queue = -1
	_seq_then = -1
	_param_scene.clear()
	for p: Dictionary in song.parameters:
		# The scene the song starts on is the caller's choice: a parameter only
		# switches when its value moves to another scene's range.
		_param_scene[String(p.name)] = AKSong.scene_at(p, float(_parameter_values(song)[String(p.name)]))
	_apply_bus_levels(0.0, true)
	var now: int = stream.get_frame() + roundi(maxf(0.0, delay_s) * AK.sample_rate)
	_seq_origin = now
	_auto_segs.clear()
	_auto_origin = now
	if stream.has_method(&"clear_automation"):
		stream.clear_automation()
	_apply_group_fx(song, true)
	var si := maxi(0, song.section_index(section)) if section != "" else 0
	if _seq_layout.is_empty():
		return
	# Starting at the top keeps song time exactly (shift 0), so a straight
	# play-through places every note where prepare() would.
	var shift := 0.0 if si == 0 else -float(_seq_layout[si].start_s)
	_start_instance(si, shift, now, -1)
	update()


## Jump a straight play-through to song time `t_s` (after a seek). Notes
## already scheduled are dropped and those from `t_s` on are rescheduled;
## notes that started before `t_s` don't resume.
func song_seek(t_s: float) -> void:
	if _seq_song == null:
		return
	stream.cancel(_SONG_TAG)
	_seq_queue = -1
	_seq_then = -1
	_seq_announce.clear()
	var si := _seq_sections - 1
	for i in _seq_sections:
		if t_s < float(_seq_layout[i].end_s):
			si = i
			break
	if si < 0 or t_s >= float(_seq_layout[_seq_sections - 1].end_s):
		_seq_inst = {}
		return
	var now := _seq_origin + roundi(t_s * AK.sample_rate)
	_auto_segs.clear()
	_start_instance(si, 0.0, _seq_origin + roundi(float(_seq_layout[si].start_s) * AK.sample_rate), si - 1)
	while _seq_inst.next < _seq_inst.events.size() and int(_seq_inst.events[_seq_inst.next].t_f) < now:
		_seq_inst.next += 1
	_seq_until = now
	update()


## Change section at the next `quantize` boundary: "now", "beat", "bar" or
## "section" (when the current one ends). When the song has a bridge from the
## section playing to `section_name` (AKSong.bridges), its `leave` replaces
## `quantize` and its bridge section plays in between, the one for the bar the
## switch leaves at; a bridge always leaves on a bar line. Asked during a
## bridge, the switch only changes where the bridge arrives.
func song_queue(section_name: String, quantize: StringName = &"bar") -> void:
	if _seq_song == null:
		return
	var si := _seq_song.section_index(section_name)
	if si < 0:
		push_warning("AKLive: no section '%s'" % section_name)
		return
	if _seq_inst.is_empty():
		var now: int = stream.get_frame()
		_start_instance(si, float(now - _seq_origin) / AK.sample_rate - float(_seq_layout[si].start_s), now, -1)
		update()
		return
	var cur := int(_seq_inst.si)
	if cur >= _seq_sections:
		_seq_queue = si   # on a bridge already: arrive there instead
		_seq_then = -1
		return
	var br: Dictionary = _seq_bridges.get(String(_seq_layout[cur].name) + "\t" + section_name, {})
	if not br.is_empty() and String(br.leave) != "":
		quantize = StringName(br.leave)
	if int(br.get("count", 0)) > 0 and quantize in [&"beat", &"now"]:
		quantize = &"bar"
	var b := _boundary(quantize)
	_seq_queue = si
	_seq_then = -1
	if int(br.get("count", 0)) > 0:
		var L: Dictionary = _seq_layout[cur]
		var bar_f := float(L.end_s - L.start_s) / maxf(1e-6, float(L.bars)) * AK.sample_rate
		var at_bar := roundi(float(b - int(_seq_inst.start_f)) / bar_f)
		_seq_queue = int(br.first) + posmod(at_bar, int(br.count))
		_seq_then = si
	_seq_announce = _seq_announce.filter(func(a: Array) -> bool: return int(a[1]) < b)
	if b < int(_seq_inst.end_f):
		_seq_inst.end_f = b
		stream.cancel_after(_SONG_TAG, b)
		_seq_until = mini(_seq_until, b)
	update()


## Stop the song at a boundary ("now", "beat", "bar", "section"); notes
## already sounding ring out.
func song_stop(quantize: StringName = &"now") -> void:
	if _seq_song == null or _seq_inst.is_empty():
		_seq_inst = {}
		return
	var b := _boundary(quantize)
	stream.cancel_after(_SONG_TAG, b)
	_seq_announce = _seq_announce.filter(func(x: Array) -> bool: return int(x[1]) < b)
	_seq_inst.end_f = b
	_seq_until = mini(_seq_until, b)
	_seq_follow = &"stop"
	_seq_queue = -1
	_seq_then = -1


## The song was edited (patterns, mutes, automation, mix): re-derive the
## notes not yet sounding. The section in progress keeps its place.
func song_changed() -> void:
	if _seq_song == null or _seq_inst.is_empty():
		return
	var now: int = stream.get_frame()
	var was_bridge := int(_seq_inst.si) >= _seq_sections
	var bridge_name := String(_seq_layout[int(_seq_inst.si)].name)
	_lay_out(_seq_song)
	if was_bridge:
		# The bridge playing may have moved or gone: find it again by name.
		var found := -1
		for i in range(_seq_sections, _seq_layout.size()):
			if String(_seq_layout[i].name) == bridge_name:
				found = i
		if found < 0:
			return
		_seq_inst.si = found
	_apply_group_fx(_seq_song, false)
	_apply_bus_levels(0.03)
	_lay_automation()
	stream.cancel_after(_SONG_TAG, now)
	_seq_inst.events = _instance_events(int(_seq_inst.si), float(_seq_inst.shift), int(_seq_inst.take), int(_seq_inst.from))
	_seq_inst.next = 0
	while _seq_inst.next < _seq_inst.events.size() and int(_seq_inst.events[_seq_inst.next].t_f) < now:
		_seq_inst.next += 1
	_seq_until = now
	update()


## Where the sequencer is: {section, bar (within the section), beat}, or {}.
func song_position() -> Dictionary:
	if _seq_inst.is_empty():
		return {}
	var L: Dictionary = _seq_layout[int(_seq_inst.si)]
	var bar_f := float(L.end_s - L.start_s) / maxf(1e-6, float(L.bars)) * AK.sample_rate
	var into := float(stream.get_frame() - int(_seq_inst.start_f)) / bar_f
	var bpb := float(_seq_song.tempo.beats_per_bar_at(L.start_bar))
	return {section = String(L.name), bar = floori(into), beat = fposmod(into, 1.0) * bpb}


## Render and schedule what the next `lookahead_s` needs. Cheap when nothing
## is due; call it every frame.
func update() -> void:
	_advance_parameters()
	if _seq_song == null:
		return
	var now: int = stream.get_frame()
	while not _seq_announce.is_empty() and int(_seq_announce[0][1]) <= now:
		var a: Array = _seq_announce.pop_front()
		section_started.emit(a[0], a[1])
	var target: int = stream.get_frame() + roundi(lookahead_s * AK.sample_rate)
	var guard := 0
	while not _seq_inst.is_empty() and _seq_until < target and guard < 64:
		guard += 1
		var inst := _seq_inst
		var stop := mini(target, int(inst.end_f))
		var evs: Array = inst.events
		while int(inst.next) < evs.size() and int(evs[inst.next].t_f) < stop:
			var ev: Dictionary = evs[inst.next]
			inst.next += 1
			_schedule_note(ev.e, float(inst.shift))
		_seq_until = stop
		if stop >= int(inst.end_f):
			_next_instance()


func _boundary(quantize: StringName) -> int:
	var now: int = stream.get_frame()
	if _seq_inst.is_empty() or quantize == &"now":
		return now
	if quantize == &"section":
		return int(_seq_inst.end_f)
	var L: Dictionary = _seq_layout[int(_seq_inst.si)]
	var bar_f := float(L.end_s - L.start_s) / maxf(1e-6, float(L.bars)) * AK.sample_rate
	var unit := bar_f
	if quantize == &"beat":
		unit = bar_f / maxf(1.0, float(_seq_song.tempo.beats_per_bar_at(L.start_bar)))
	var start := int(_seq_inst.start_f)
	var k := ceili(float(now - start) / unit - 1e-9)
	return mini(start + roundi(k * unit), int(_seq_inst.end_f))


func _start_instance(si: int, shift: float, start_f: int, from_si: int) -> void:
	var take: int = _seq_takes.get(si, 0)
	_seq_takes[si] = take + 1
	var L: Dictionary = _seq_layout[si]
	var end_f := _seq_origin + roundi((float(L.end_s) + shift) * AK.sample_rate)
	_seq_inst = {si = si, shift = shift, take = take, start_f = start_f, end_f = maxi(end_f, start_f + 1),
		events = _instance_events(si, shift, take, from_si), next = 0, from = from_si}
	_seq_until = start_f
	if not _seq_song.group_automation.is_empty() and (_auto_segs.is_empty() or not is_equal_approx(float(_auto_segs[-1][1]), shift)):
		# Song time jumps here (a start, a looped pass, a queued section): the
		# automation follows from this frame on.
		var here: int = stream.get_frame()
		_auto_segs = _auto_segs.filter(func(sg: Array) -> bool: return int(sg[0]) < start_f)
		while _auto_segs.size() >= 2 and int(_auto_segs[1][0]) <= here:
			_auto_segs.pop_front()
		_auto_segs.append([start_f, shift])
		_auto_origin = _seq_origin
		_lay_automation()
	section_scheduled.emit(String(L.name), start_f)
	_seq_announce.append([String(L.name), start_f])


func _instance_events(si: int, shift: float, take: int, from_si := -1) -> Array:
	var out := []
	var evs: Array
	if si >= _seq_sections:
		evs = _seq_song.events_of(_seq_layout[si].section, _seq_layout[si], si * 31, take)
		evs.sort_custom(AKSong._before)
	else:
		evs = _seq_song.section_events(si, _seq_layout, take, from_si if from_si < _seq_sections else -1)
	for e in evs:
		out.append({e = e, t_f = _seq_origin + roundi((float(e.time_s) + shift) * AK.sample_rate)})
	return out


## The song's sections laid out, then its bridges' after them (played only on
## the way from one section to another).
func _lay_out(song: AKSong) -> void:
	_seq_layout = song.layout()
	_seq_sections = _seq_layout.size()
	_seq_bridges = {}
	var bar := 0.0
	for L: Dictionary in _seq_layout:
		bar = maxf(bar, float(L.start_bar) + float(L.bars))
	for b: Dictionary in song.bridges:
		var secs: Array = b.get("sections", [])
		_seq_bridges[String(b.get("from", "")) + "\t" + String(b.get("to", ""))] = {leave = String(b.get("leave", "")), first = _seq_layout.size(), count = secs.size()}
		for sd: Dictionary in secs:
			var bars := float(sd.get("bars", 1.0))
			_seq_layout.append({name = String(sd.get("name", "")), start_bar = bar, bars = bars,
				start_s = song.tempo.bar_to_seconds(bar), end_s = song.tempo.bar_to_seconds(bar + bars), section = sd})


func _next_instance() -> void:
	var cur := _seq_inst
	var si := int(cur.si)
	var next := -1
	# What the next section follows, for its stinger: across a bridge, the
	# section the bridge left.
	var from := int(cur.get("left", si))
	if _seq_queue >= 0:
		next = _seq_queue
		_seq_queue = _seq_then
		_seq_then = -1
	elif si >= _seq_sections:
		next = -1   # a bridge with nowhere to arrive: stop
	elif _seq_follow == &"loop":
		next = si
	elif _seq_follow == &"song" and si + 1 < _seq_sections:
		next = si + 1
	if next < 0:
		_seq_inst = {}
		song_finished.emit()
		return
	var shift: float
	if next == si + 1 and int(cur.end_f) == _seq_origin + roundi((float(_seq_layout[si].end_s) + float(cur.shift)) * AK.sample_rate):
		shift = float(cur.shift)   # straight on: song time carries over exactly
	else:
		shift = float(int(cur.end_f) - _seq_origin) / AK.sample_rate - float(_seq_layout[next].start_s)
	_start_instance(next, shift, int(cur.end_f), from)
	if next >= _seq_sections:
		_seq_inst["left"] = from


func _schedule_note(e: Dictionary, shift: float) -> void:
	var sr := AK.sample_rate
	var recipe: AKRecipe = e.recipe
	var ov := AKSong.event_overrides(e)
	var lane := StringName(e.lane)
	var idx: int = _seq_counts.get(lane, 0)
	_seq_counts[lane] = idx + 1
	var id := _buffer_for(recipe, float(e.velocity), {}, idx, ov)
	var buf: AKBuffer = _buffers[id]
	var at := _seq_origin + roundi((float(e.time_s) + shift + recipe.offset_s) * sr)
	var m := _note_mix(_seq_song, e, buf)
	if not _seq_pan.has(lane):
		_seq_pan[lane] = float(m.pan)
	var pan: float = _seq_pan[lane]
	var g := AKDsp.db_to_gain(float(m.gain_db))
	var gl := g * (1.0 - pan if pan > 0.0 else 1.0)
	var gr := g * (1.0 + pan if pan < 0.0 else 1.0)
	var send := float(m.send)
	stream.schedule(id, at, gl, gr, g * send if send > 0.0 else 0.0, _SONG_TAG, lane_bus(lane))


## A song note's level (dB), pan and send as it's scheduled, and `heard_send`
## (what of it reaches the reverb). The group's level, pan and send
## (AKSong.group_mix) are on its bus, so they're left out here; with a native
## core too old for that, they're in the note as a bake has them.
func _note_mix(song: AKSong, e: Dictionary, buf: AKBuffer) -> Dictionary:
	var gm := song.mix_of(song.group_of(e.lane))
	var own := float(e.send) if float(e.send) >= 0.0 else buf.send
	if _bus_mix():
		return {gain_db = float(e.gain_db) + song.gain_db, pan = float(e.pan), send = 1.0 if gm.has("send") else own,
			heard_send = float(gm.send) if gm.has("send") else own}
	var snd := float(gm.send) if gm.has("send") else own
	return {gain_db = float(e.gain_db) + song.gain_db + float(gm.get("gain_db", 0.0)),
		pan = clampf(float(e.pan) + float(gm.get("pan", 0.0)), -1.0, 1.0), send = snd, heard_send = snd}


# ------------------------------------------------------------------ inside

func _buffer_for(recipe: AKRecipe, intensity: float, data: Dictionary, idx: int, ov := {}) -> int:
	var key := AK.bake_key(recipe, intensity, data, idx, ov)
	if _ids.has(key):
		return _ids[key]
	var buf := AK.render(recipe, intensity, data, idx, ov)
	var id: int = stream.add_buffer(buf.l, buf.r)
	_ids[key] = id
	_buffers[id] = buf
	return id


func _schedule_song(song: AKSong, extent_only := false) -> Dictionary:
	var sr := AK.sample_rate
	var end := roundi(song.length_s() * sr)
	var send_end := 0
	var lane_pan := {}
	var counts := {}
	for e in song.events():
		var recipe: AKRecipe = e.recipe
		var ov := AKSong.event_overrides(e)
		var idx: int = counts.get(e.lane, 0)
		counts[e.lane] = idx + 1
		var id := _buffer_for(recipe, float(e.velocity), {}, idx, ov)
		var buf: AKBuffer = _buffers[id]
		var at := roundi((float(e.time_s) + recipe.offset_s) * sr)
		var audible := song.intensity_gain(e.lane, song.intensity) > 0.0
		var m := _note_mix(song, e, buf)
		if extent_only:
			# Only the extent: the sequencer schedules these as they come up.
			var snd := float(m.heard_send)
			if audible:
				end = maxi(end, at + buf.frames())
				if snd > 0.0:
					send_end = maxi(send_end, at + buf.frames())
			continue
		if not lane_pan.has(e.lane):
			lane_pan[e.lane] = float(m.pan)
		var pan: float = lane_pan[e.lane]
		var g := AKDsp.db_to_gain(float(m.gain_db))
		var gl := g * (1.0 - pan if pan > 0.0 else 1.0)
		var gr := g * (1.0 + pan if pan < 0.0 else 1.0)
		var send := float(m.send)
		stream.schedule(id, at, gl, gr, g * send if send > 0.0 else 0.0, 2, lane_bus(e.lane, song))
		if audible:
			end = maxi(end, at + buf.frames())
			if float(m.heard_send) > 0.0:
				send_end = maxi(send_end, at + buf.frames())
	return {end = end, send_end = send_end}


## The live master chain: end fade, then the cue map's master_fx with each
## loudness/normalize step measured offline into a fixed gain.
func _build_chain(length_s: float) -> void:
	var sr := AK.sample_rate
	var steps := []
	if _cue_map.end_fade_s > 0.0 and length_s > 0.0:
		var e := roundi(length_s * sr)
		steps.append({type = "fade_end", start = maxi(0, e - roundi(_cue_map.end_fade_s * sr)), end = e})
	measured_db.clear()
	for fx: Dictionary in _cue_map.master_fx:
		var type := StringName(fx.get("type", &""))
		match type:
			&"dcblock":
				steps.append({type = "highpass1", cutoff_hz = float(fx.get("cutoff_hz", 10.0))})
			&"highpass1", &"lowpass1":
				steps.append({type = String(type), cutoff_hz = float(fx.get("cutoff_hz", 100.0 if type == &"highpass1" else 1000.0))})
			&"lowpass", &"highpass", &"bandpass", &"notch":
				var mode: int = {&"lowpass": 0, &"highpass": 1, &"bandpass": 2, &"notch": 3}[type]
				steps.append({type = "svf", mode = mode, cutoff_hz = float(fx.get("cutoff_hz", 1000.0)), q = float(fx.get("q", 0.707)),
					stages = 2 if float(fx.get("slope_db", 12.0)) >= 24.0 else 1})
			&"gain":
				steps.append({type = "gain", gain = AKDsp.db_to_gain(float(fx.get("db", 0.0)))})
			&"limit":
				var rel := float(fx.get("release_s", 0.08))
				steps.append({type = "limit", ceiling = AKDsp.db_to_gain(float(fx.get("ceiling_db", -1.0))),
					release_k = exp(-1.0 / maxf(1e-4, rel * sr))})
			&"loudness", &"normalize":
				var probe := _measure(steps)
				var db := 0.0
				if type == &"loudness":
					var now := AKDynamics.lufs(probe)
					db = float(fx.get("target_lufs", -16.0)) - now if is_finite(now) else 0.0
				else:
					var p := probe.peak()
					db = float(fx.get("peak_db", -1.0)) - linear_to_db(p) if p > 0.0 else 0.0
				measured_db.append(db)
				steps.append({type = "gain", gain = AKDsp.db_to_gain(db)})
			&"room":
				var room := float(fx.get("room", 0.5))
				var mix := float(fx.get("mix", 0.2))
				if mix > 0.0:
					steps.append({type = "room", room = room, damp = float(fx.get("damp", 0.5)), mix = mix,
						width = float(fx.get("width", 1.0)), small = StringName(fx.get("quality", &"full")) == &"small"})
			&"echo":
				steps.append({type = "echo", delay = maxi(1, roundi(float(fx.get("time_s", 0.25)) * sr)),
					feedback = float(fx.get("feedback", 0.35)), mix = float(fx.get("mix", 0.3))})
			&"drive":
				steps.append({type = "drive", amount = float(fx.get("amount", 0.3))})
			&"bitcrush":
				steps.append({type = "bitcrush", bits = float(fx.get("bits", 8.0)), hold = int(fx.get("hold", 1))})
			_:
				push_warning("AKLive: master effect '%s' can't run live; skipped" % type)
	stream.set_chain(steps)
	stream.seek_frame(0)


func _measure(steps: Array) -> AKBuffer:
	stream.set_chain(steps)
	stream.seek_frame(0)
	if _probe_song == null:
		return render_offline(_length_frames)
	# Run the sequencer through the probe as playback would, then clear it.
	song_play(_probe_song)
	var out := render_playing(_length_frames, lookahead_s * 0.5)
	stream.cancel(_SONG_TAG)
	_seq_song = null
	_seq_inst = {}
	_auto_segs.clear()
	if stream.has_method(&"clear_automation"):
		stream.clear_automation()
	return out
