# SPDX-License-Identifier: Apache-2.0
@tool
## An arrangement of loops on tracks, the Sequencer's document. It holds two
## linked views of the same tracks, and compiles either to an AKSong, so it
## plays live (AKLive) and bakes like any song:
##
##   scenes    one loop per track per scene; a game switches scenes on the
##             beat or bar ("menu", "race", "final_lap")
##   timeline  clips of loops at bars, cut into sections at named markers,
##             for a fixed piece
##
##   tempo = AKTempoMap.make(128.0)
##   tracks = [{name = "drums"}, {name = "bass", gain_db = -3.0}, {name = "chords", send = 0.2, intensity = [0.3, 0.7]}]
##   scenes = [{name = "race", bars = 4, clips = {"drums": "res://audio/loops/beat_a.tres", "bass": "res://audio/loops/bass_a.tres"}}]
##   timeline = [{track = "drums", loop = "res://audio/loops/beat_a.tres", bar = 8.0, bars = 16.0, offset_bars = 0.0}]
##   markers = [{name = "intro", bar = 0.0}, {name = "race", bar = 8.0}]
##
## Track keys: name, gain_db, pan, send (reverb, 0..1), mute, solo,
## intensity ([from, to]: the track fades in between these music
## intensities), instrument (see Instruments), fx (the track's insert chain: effect specs as in a patch's
## `effects`, run on the track's mixed lanes, live and baked alike), color. A track plays
## one clip at a time: where clips overlap on a track, the one that starts
## later plays, and the earlier one resumes (in phase) after it. A clip plays its loop from `offset_bars`, repeating,
## for `bars`; a clip that crosses a marker carries on in phase.
##
## Transitions. `transitions` are rules for moving from one scene to another
## while the scenes play (a game's play_scene, the Sequencer's scene buttons):
##
##   transitions = [{from = "verse", to = "chorus", leave = "bar", bars = 1,
##       fill = {"drums": "res://audio/loops/fill.tres"}, keep = true,
##       stinger = "res://audio/samples/crash.sample.tres", stinger_gain_db = -3.0}]
##
## `from` and `to` name scenes ("*" or "" = any); the most specific rule for a
## pair wins (both named, then `to`, then `from`, then any). `leave` is when the
## switch leaves `from`: "bar", "beat", "section" (the scene's end), "now", or
## "" for whatever the caller asked. `fill` maps tracks to a loop or a sound
## played for `bars` (0 = the longest fill's length) between the two scenes: a
## bridge. On the bridge the other tracks carry on with `from`'s loops, in
## phase (`keep`, on unless false), and a bridge always leaves on a bar line.
## `stinger` (a recipe or a sound) plays as `to` starts.
##
## Linked scenes. A timeline entry `{scene = "verse", bar, bars}` is a linked
## block: it plays that scene's loops on their tracks over those bars, from
## the scene's start, as painting the scene there would, and goes on doing so
## when the scene is edited. `unlinked(i)` turns one into ordinary clips.
##
## Parameters. `parameters` are named numbers a game sets while the music
## plays (AKLivePlayer.set_parameter), each moving things in the mix:
##
##   parameters = [{name = "speed", min = 0.0, max = 1.0, default = 0.0,
##       links = [{target = "chords.fx1.cutoff_hz", at_min = 400.0, at_max = 12000.0},
##                {target = "lead.gain_db", at_min = -60.0, at_max = 0.0}],
##       scenes = [{above = 0.0, scene = "cruise"}, {above = 0.8, scene = "chase"}]}]
##
## A link's `target` is "<track>.gain_db" (added to the track's level; -60 is
## as good as silent) or "<track>.fx<n>.<setting>" (a setting of the track's nth
## insert, counted from 1); it goes from `at_min` at the parameter's min to
## `at_max` at its max (settings named *_hz evenly in ratio; `curve` = "lin"
## or "exp" says otherwise). `scenes` play the scene whose `above` the value has
## reached, switching through the transitions. `parameter_values` ({name:
## value}) are the values a bake is made at, and where live playback starts.
##
## Automation. `automation` are lanes drawn over the timeline, each moving one
## thing on one track as the timeline plays (not the scenes):
##
##   automation = [{target = "bass.gain_db", points = [[0.0, -12.0], [8.0, 0.0]]},
##                 {target = "pad.fx1.cutoff_hz", points = [[4.0, 400.0], [12.0, 9000.0]]}]
##
## `target` is "<track>.gain_db" (the track's level: the lane takes the fader's
## place), "<track>.pan", "<track>.send", or "<track>.fx<n>.<setting>" as a
## parameter link's. `points` are [bar, value], straight lines between, held
## before the first and after the last (settings named *_hz move evenly in
## ratio). Where a lane and a parameter link move the same setting, the lane wins.
##
## Instruments. A track's `instrument` (the path of an AKKit, an AKPatch or an
## AKSample) plays every loop of its kind on the track in place of the loop's
## own: change the drum machine once, not in every drum loop.
##
## Audio clips. A clip or a scene cell can hold a sound instead of a loop: its
## `loop` is then an AKSample (or the path of one, or of a .wav/.aif/.ogg,
## which the editor keeps an AKSample beside). The sound plays as recorded
## from the clip's start, once (cut, with a short fade, where the clip ends),
## or again and again with `repeat`. Clip keys for audio: gain_db, fade_in_s,
## fade_out_s, start_s (skip into the sound), repeat. In a scene the sound
## starts again on every pass.
@icon("res://addons/audio_kit/icons/palette.svg")
class_name AKArrangement
extends Resource

@export var tempo: AKTempoMap
@export var tracks: Array[Dictionary] = []
@export var scenes: Array[Dictionary] = []
@export var timeline: Array[Dictionary] = []
@export var markers: Array[Dictionary] = []
## The timeline's length in bars; 0 = to the end of the last clip.
@export var length_bars := 0.0
## As AKSong.stingers: sounds that mark a change of section (or scene).
@export var stingers: Array[Dictionary] = []
## Rules for moving between scenes: {from, to, leave, bars, fill, keep, stinger, stinger_gain_db}.
@export var transitions: Array[Dictionary] = []
## Numbers a game sets: {name, min, max, default, links, scenes}.
@export var parameters: Array[Dictionary] = []
## Lanes over the timeline: {target, points = [[bar, value], ...]}.
@export var automation: Array[Dictionary] = []
## The parameters' values for bakes and for where live playback starts ({name: value}).
@export var parameter_values: Dictionary = {}
@export var reverb: Dictionary = {room = 0.5, damp = 0.5, width = 1.0, quality = &"full", return_db = 0.0}
@export var master_fx: Array[Dictionary] = [{type = &"dcblock"}, {type = &"loudness", target_lufs = -16.0}, {type = &"limit", ceiling_db = -1.5}]
## The music intensity baked renders use (tracks with an `intensity` range follow it).
@export_range(0.0, 1.0) var intensity := 1.0

static var _songs := {}
## Sounds read from audio files with no AKSample beside them, and sounds as loops (audio_loop).
static var _file_samples := {}
static var _audio_loops := {}


func _init() -> void:
	if tempo == null:
		tempo = AKTempoMap.make(120.0)


# ------------------------------------------------------------------ queries

func track_index(track_name: String) -> int:
	for i in tracks.size():
		if String(tracks[i].get("name", "")) == track_name:
			return i
	return -1


func track_names() -> Array:
	return tracks.map(func(t: Dictionary) -> String: return String(t.get("name", "")))


func scene_index(scene_name: String) -> int:
	for i in scenes.size():
		if String(scenes[i].get("name", "")) == scene_name:
			return i
	return -1


func scene_names() -> Array:
	return scenes.map(func(s: Dictionary) -> String: return String(s.get("name", "")))


## A loop from a resource or a res:// path (null when it isn't one).
static func loop_of(v: Variant) -> AKLoop:
	if v is AKLoop:
		return v
	if (v is String or v is StringName) and String(v) != "" and ResourceLoader.exists(String(v)):
		return load(String(v)) as AKLoop
	return null


## The sound of an audio clip or cell: an AKSample, the path of one, or the
## path of a .wav/.aif/.ogg (the AKSample saved beside it when there is one,
## else the file read now, which only works where the file itself is: the
## editor), or the path of a recipe (a kit-made sound). Null when `v` isn't a sound.
static func sample_of(v: Variant) -> AKSample:
	if v is AKSample:
		return v
	if not (v is String or v is StringName) or String(v) == "":
		return null
	var p := String(v)
	if AKAudioFile.is_audio_ext(p.get_extension()):
		var beside := p.get_basename() + ".sample.tres"
		if ResourceLoader.exists(beside):
			return load(beside) as AKSample
		if not _file_samples.has(p):
			var s := AKSample.new()
			s.source = p
			s.resource_name = p.get_file().get_basename()
			_file_samples[p] = s if s.import_source(true) == "" else null
		return _file_samples[p]
	if p.get_extension().to_lower() in ["tres", "res"] and ResourceLoader.exists(p):
		var r: Resource = load(p)
		if r is AKRecipe:   # a kit-made sound: the recipe as a sample
			if not _file_samples.has(p):
				var rs := AKSample.from_recipe(r)
				rs.resource_name = p.get_file().get_basename()
				_file_samples[p] = rs
			return _file_samples[p]
		return r as AKSample
	return null


## True when a clip's or cell's `loop` is a sound, not a loop.
static func is_audio(v: Variant) -> bool:
	if v is AKSample:
		return true
	if v is AKLoop or v == null:
		return false
	var p := String(v)
	if AKAudioFile.is_audio_ext(p.get_extension()):
		return true
	return p.ends_with(".sample.tres") or (loop_of(v) == null and sample_of(v) != null)


## How many bars a sound lasts from `at_bar` at the arrangement's tempo, after
## skipping `start_s` of it.
func audio_bars(v: Variant, at_bar := 0.0, start_s := 0.0) -> float:
	var s := sample_of(v)
	if s == null:
		return 0.0
	var secs := maxf(0.0, s.seconds() - maxf(0.0, start_s))
	return tempo.seconds_to_bar(tempo.bar_to_seconds(at_bar) + secs) - at_bar


## A sound as a loop of one note, so it plays through everything a loop does.
## `opts` are a clip's audio keys (gain_db, fade_in_s, fade_out_s, start_s,
## repeat). With `play_bars` > 0 and no repeat the sound is cut there (with at
## least a 10 ms fade); else the loop is as long as the sound, in whole bars,
## and repeats. Null when `v` isn't a sound or nothing of it is left to play.
func audio_loop(v: Variant, opts := {}, play_bars := 0.0, at_bar := 0.0) -> AKLoop:
	var base := sample_of(v)
	if base == null:
		return null
	var total := base.seconds()
	var skip := clampf(float(opts.get("start_s", 0.0)), 0.0, total)
	var left := total - skip
	if left <= 1e-4:
		return null
	var repeat := bool(opts.get("repeat", false)) or play_bars <= 0.0
	var bar_beats := tempo.beats_per_bar_at(at_bar)
	var whole := maxf(1.0, ceilf(audio_bars(base, at_bar, skip) - 1e-6))
	var bars := whole if repeat else maxf(whole, ceilf(play_bars - 1e-6))
	var fade_out := maxf(0.0, float(opts.get("fade_out_s", 0.0)))
	var cut := 0.0
	if not repeat:
		var play_s := tempo.bar_to_seconds(at_bar + play_bars) - tempo.bar_to_seconds(at_bar)
		if play_s < left - 1e-4:
			cut = play_s
			fade_out = maxf(fade_out, 0.01)
	var k := str([base.get_instance_id(), base.describe(), skip, cut, bars, bar_beats, fade_out,
		float(opts.get("gain_db", 0.0)), float(opts.get("fade_in_s", 0.0))])
	if _audio_loops.has(k):
		return _audio_loops[k]
	var st: Array = base.stereo_samples()
	var s := AKSample.new()
	s.recipe = base.source_recipe()
	s.data = st[0] if s.recipe == null else PackedFloat32Array()
	s.data_r = st[1] if s.recipe == null else PackedFloat32Array()
	s.data_rate = int(st[2]) if s.recipe == null else 0
	s.resource_name = base.resource_name
	s.root_note = 60.0
	s.mode = "oneshot"
	s.reverse = base.reverse
	s.start_s = base.start_s + skip
	s.end_s = base.start_s + skip + cut if cut > 0.0 else base.end_s
	s.gain_db = base.gain_db + float(opts.get("gain_db", 0.0))
	s.fade_in_s = minf(maxf(0.0, float(opts.get("fade_in_s", 0.0))), cut if cut > 0.0 else left)
	s.fade_out_s = minf(fade_out, cut if cut > 0.0 else left)
	var l := AKLoop.new()
	l.kind = "sample"
	l.resource_name = base.resource_name if base.resource_name != "" else "audio"
	l.instrument = s
	l.set_bar_beats(bar_beats)
	l.bars = int(bars)
	l.notes = [[0, l.length_ticks(), 60, 1.0]]
	if _audio_loops.size() > 256:
		_audio_loops.clear()
	_audio_loops[k] = l
	return l


func parameter_index(parameter_name: String) -> int:
	for i in parameters.size():
		if String(parameters[i].get("name", "")) == parameter_name:
			return i
	return -1


## A parameter's value: `parameter_values`', else its default, within its range.
func parameter_value(parameter_name: String) -> float:
	var i := parameter_index(parameter_name)
	if i < 0:
		return 0.0
	var p: Dictionary = parameters[i]
	var lo := minf(float(p.get("min", 0.0)), float(p.get("max", 1.0)))
	var hi := maxf(float(p.get("min", 0.0)), float(p.get("max", 1.0)))
	return clampf(float(parameter_values.get(parameter_name, parameter_values.get(StringName(parameter_name), p.get("default", lo)))), lo, hi)


## A link's target taken apart: {kind = "gain", track} or {kind = "fx", track,
## index (from 0), key}, or {} when it names nothing here.
func link_target(target: String) -> Dictionary:
	if target.ends_with(".gain_db"):
		var tn := target.trim_suffix(".gain_db")
		return {kind = "gain", track = tn} if track_index(tn) >= 0 else {}
	var at := target.rfind(".fx")
	if at < 0:
		return {}
	var rest := target.substr(at + 3)
	var dot := rest.find(".")
	if dot <= 0 or not rest.substr(0, dot).is_valid_int():
		return {}
	var tn2 := target.substr(0, at)
	var ti := track_index(tn2)
	var idx := rest.substr(0, dot).to_int() - 1
	if ti < 0 or idx < 0 or idx >= (tracks[ti].get("fx", []) as Array).size():
		return {}
	return {kind = "fx", track = tn2, index = idx, key = rest.substr(dot + 1)}


## The targets a link can have, for menus: [{target, label}], a level per
## track and every setting of each track's inserts that can move as it plays.
func link_targets() -> Array:
	var out := []
	for t in tracks:
		var tn := String(t.get("name", ""))
		out.append({target = tn + ".gain_db", label = "%s level (dB)" % tn})
		var fx: Array = t.get("fx", [])
		for i in fx.size():
			var type := String(fx[i].get("type", ""))
			for k in AKStreamFx.MOD_KEYS.get(type, {}):
				out.append({target = "%s.fx%d.%s" % [tn, i + 1, k], label = "%s %s %s" % [tn, type, String(k).replace("_", " ")]})
	return out


## An automation lane's target taken apart: {kind = "gain" | "pan" | "send",
## track}, or {kind = "fx", track, index (from 0), key}; {} when it names
## nothing here.
func automation_target(target: String) -> Dictionary:
	for k: String in ["pan", "send"]:
		if target.ends_with("." + k):
			var tn := target.trim_suffix("." + k)
			return {kind = k, track = tn} if track_index(tn) >= 0 else {}
	return link_target(target)


## What a lane can move, for menus: [{target, label, min, max, value (what the
## track has now), ratio (true: drawn and moved evenly in ratio)}]: each
## track's level, pan and send, and every setting of its inserts that can move
## as it plays.
func automation_targets() -> Array:
	var out := []
	for t in tracks:
		var tn := String(t.get("name", ""))
		out.append({target = tn + ".gain_db", label = "%s level (dB)" % tn, min = -48.0, max = 12.0, value = float(t.get("gain_db", 0.0)), ratio = false})
		out.append({target = tn + ".pan", label = "%s pan" % tn, min = -1.0, max = 1.0, value = float(t.get("pan", 0.0)), ratio = false})
		out.append({target = tn + ".send", label = "%s reverb send" % tn, min = 0.0, max = 1.0, value = float(t.get("send", 0.0)), ratio = false})
		var fx: Array = t.get("fx", [])
		for i in fx.size():
			var type := String(fx[i].get("type", ""))
			var keys: Dictionary = AKStreamFx.MOD_KEYS.get(type, {})
			for k in keys:
				var now := float(fx[i].get(k, AKStreamFx.DEFAULTS.get(type, {}).get(k, keys[k][0])))
				out.append({target = "%s.fx%d.%s" % [tn, i + 1, k], label = "%s %s %s" % [tn, type, String(k).replace("_", " ")],
					min = float(keys[k][0]), max = float(keys[k][1]), value = now, ratio = String(k).ends_with("_hz")})
	return out


## The lane on `target`: its index in `automation`, or -1.
func automation_index(target: String) -> int:
	for i in automation.size():
		if String(automation[i].get("target", "")) == target:
			return i
	return -1


## Put the timeline's automation lanes into a compiled song (bars to seconds).
## A level lane takes the track's fader's place, a pan lane its pan, and a send
## lane its send.
func _compile_automation(song: AKSong) -> void:
	for a: Dictionary in automation:
		var tg := automation_target(String(a.get("target", "")))
		var pts: Array = a.get("points", [])
		if tg.is_empty() or pts.is_empty():
			continue
		var sorted := pts.duplicate()
		sorted.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		var out := []
		for p: Array in sorted:
			out.append([tempo.bar_to_seconds(maxf(0.0, float(p[0]))), float(p[1])])
		var lane := {group = String(tg.track), kind = String(tg.kind), points = out}
		var gm: Dictionary = song.group_mix.get(String(tg.track), {})
		match String(tg.kind):
			"gain":
				gm["gain_db"] = 0.0
			"pan":
				gm["pan"] = 0.0
			"send":
				gm["send"] = 1.0
			"fx":
				lane["index"] = int(tg.index)
				lane["key"] = String(tg.key)
		song.group_mix[String(tg.track)] = gm
		song.group_automation.append(lane)


## A track's `instrument` (null for none).
func track_instrument(track_name: String) -> Resource:
	var ti := track_index(track_name)
	if ti < 0:
		return null
	var v: Variant = tracks[ti].get("instrument")
	if v is Resource:
		return v
	if (v is String or v is StringName) and String(v) != "" and ResourceLoader.exists(String(v)):
		return load(String(v))
	return null


## `l` as track `track_name` plays it: with the track's instrument in place of
## its own when that suits the loop's kind (a kit for a drum loop, a patch
## for a synth loop, a sample for a sample loop), else `l` itself.
func track_loop(l: AKLoop, track_name: String) -> AKLoop:
	if l == null:
		return null
	var inst := track_instrument(track_name)
	if inst == null or inst == l.instrument:
		return l
	if not ((l.kind == "percussive" and inst is AKKit) or (l.kind == "synth" and inst is AKPatch) or (l.kind == "sample" and inst is AKSample)):
		return l
	var d: AKLoop = l.duplicate()
	d.instrument = inst
	d.resource_name = l.lane_name()
	return d


## Put the parameters into a compiled song: its `parameters` for live moves,
## and their current values into its levels and inserts, as a bake hears them.
func _compile_parameters(song: AKSong, lanes: Dictionary) -> void:
	if parameters.is_empty():
		return
	song.base_group_fx = song.group_fx.duplicate(true)
	for p: Dictionary in parameters:
		var pname := String(p.get("name", ""))
		if pname == "":
			continue
		var v := parameter_value(pname)
		var links := []
		for l: Dictionary in p.get("links", []):
			var tg := link_target(String(l.get("target", "")))
			if tg.is_empty():
				continue
			var out := {kind = tg.kind, group = String(tg.track), at_min = float(l.get("at_min", 0.0)), at_max = float(l.get("at_max", 0.0)), curve = String(l.get("curve", ""))}
			if tg.kind == "fx":
				out["index"] = int(tg.index)
				out["key"] = String(tg.key)
			links.append(out)
		var scs := []
		for s: Dictionary in p.get("scenes", []):
			if scene_index(String(s.get("scene", ""))) >= 0:
				scs.append({above = float(s.get("above", 0.0)), scene = String(s.scene)})
		var entry := {name = pname, min = float(p.get("min", 0.0)), max = float(p.get("max", 1.0)), default = float(p.get("default", 0.0)), value = v, links = links, scenes = scs}
		for l2: Dictionary in links:
			if l2.kind == "gain":
				l2["baked_db"] = AKSong.link_value(l2, entry, v)
		song.parameters.append(entry)
	var values := {}
	for group in song.parameter_groups():
		var db := song.parameter_gain_db(group, values)
		if db != 0.0:
			for lane in lanes:
				if String(lanes[lane]) == group:
					var m: Dictionary = song.mix.get(lane, {})
					m["gain_db"] = float(m.get("gain_db", 0.0)) + db
					song.mix[lane] = m
		if song.base_group_fx.has(group):
			song.group_fx[group] = song.fx_at(group, values)


## The rule for going from one scene to another: its index in `transitions`,
## or -1. Both scenes named beats `to` named, then `from` named, then any.
func transition_for(from_scene: String, to_scene: String) -> int:
	var best := -1
	var rank := -1
	for i in transitions.size():
		var r: Dictionary = transitions[i]
		var f := String(r.get("from", "*"))
		var t := String(r.get("to", "*"))
		var any_f := f == "*" or f == ""
		var any_t := t == "*" or t == ""
		if (not any_f and f != from_scene) or (not any_t and t != to_scene):
			continue
		var k := (0 if any_t else 2) + (0 if any_f else 1)
		if k > rank:
			rank = k
			best = i
	return best


## How many bars a rule's bridge lasts: its `bars`, or its longest fill's (0 = no bridge).
func transition_bars(ri: int) -> float:
	var r: Dictionary = transitions[ri]
	var fill: Dictionary = r.get("fill", {})
	var longest := 0.0
	for t in fill:
		if track_index(String(t)) >= 0 and (loop_of(fill[t]) != null or sample_of(fill[t]) != null):
			longest = maxf(longest, source_bars(fill[t]))
	if longest <= 0.0:
		return 0.0
	return float(r.get("bars", 0.0)) if float(r.get("bars", 0.0)) > 0.0 else longest


## A new timeline with rule `ri`'s fill written over the bars before `at_bar`
## (as many as its bridge lasts): on a fixed timeline the change is known
## ahead, so the fill plays into it. Only the fill's tracks are touched.
func painted_transition(ri: int, at_bar: float) -> Array[Dictionary]:
	var bars := transition_bars(ri)
	var from_bar := maxf(0.0, at_bar - bars)
	var fill: Dictionary = transitions[ri].get("fill", {})
	var out: Array[Dictionary] = []
	for c in timeline:
		out.append(c.duplicate())
	if bars <= 0.0 or at_bar <= from_bar:
		return out
	var keep_timeline := timeline
	for t in fill:
		if track_index(String(t)) < 0 or (loop_of(fill[t]) == null and sample_of(fill[t]) == null):
			continue
		var v: Variant = fill[t]
		timeline = out
		out = with_clip({track = String(t), loop = v.resource_path if v is Resource else String(v), bar = from_bar, bars = at_bar - from_bar})
	timeline = keep_timeline
	return out


## The stinger of a rule as a recipe (null for none): a recipe, or a sound.
func _stinger_recipe(v: Variant) -> AKRecipe:
	if v is AKRecipe:
		return v
	if (v is String or v is StringName) and String(v) != "" and ResourceLoader.exists(String(v)):
		var r: Resource = load(String(v))
		if r is AKRecipe:
			return r
	var s := sample_of(v)
	return s.to_recipe() if s else null


## The bridges and stingers `transitions` give a scenes song: for every pair
## of scenes with a rule, a bridge section per bar of the scene left (what
## carries on from it starts at that bar), and the rule's stinger.
func _compile_transitions(song: AKSong, lanes: Dictionary) -> void:
	for fi in scenes.size():
		var fname := String(scenes[fi].get("name", "scene%d" % fi))
		for ti in scenes.size():
			if ti == fi:
				continue
			var tname := String(scenes[ti].get("name", "scene%d" % ti))
			var ri := transition_for(fname, tname)
			if ri < 0:
				continue
			var r: Dictionary = transitions[ri]
			var bars := transition_bars(ri)
			var entry := {from = fname, to = tname, leave = String(r.get("leave", "")), sections = []}
			if bars > 0.0:
				var fill: Dictionary = r.get("fill", {})
				var clips: Dictionary = scenes[fi].get("clips", {})
				var beats := tempo.beats_at_bar(bars) - tempo.beats_at_bar(0.0)
				for k in maxi(1, ceili(scene_bars(fi) - 1e-6)):
					var pats := []
					for t in tracks:
						var tn := String(t.get("name", ""))
						if not _audible(tn):
							continue
						var fv: Variant = fill.get(tn, fill.get(StringName(tn)))
						var l := _played(fv, tn) if fv != null else null
						var phase := 0.0
						if l == null and bool(r.get("keep", true)):
							# What the scene was playing carries on from bar k of it.
							var cv: Variant = clips.get(tn, clips.get(StringName(tn)))
							l = track_loop(loop_of(cv), tn)
							phase = tempo.beats_at_bar(float(k)) - tempo.beats_at_bar(0.0)
						if l == null:
							continue
						var p := l.to_pattern(beats, tn, phase, 0.0, -1.0, tn)
						_note_lanes(p, tn, lanes)
						pats.append(p)
					entry.sections.append({name = "%s>%s@%d" % [fname, tname, k + 1], bars = bars, patterns = pats})
			song.bridges.append(entry)
			var sr := _stinger_recipe(r.get("stinger"))
			if sr:
				song.stingers.append({from = fname, to = tname, recipe = sr, gain_db = float(r.get("stinger_gain_db", 0.0))})


## What a scene cell plays: its loop, or its sound as a loop (`audio_loop`).
func source_loop(v: Variant, at_bar := 0.0) -> AKLoop:
	var l := loop_of(v)
	return l if l else audio_loop(v, {}, 0.0, at_bar)


## What a cell or a fill plays on a track: its loop with the track's
## instrument, or its sound as a loop.
func _played(v: Variant, track_name: String, at_bar := 0.0) -> AKLoop:
	var l := loop_of(v)
	return track_loop(l, track_name) if l else audio_loop(v, {}, 0.0, at_bar)


## How long a loop or a sound is in bars, for a new clip (at least 1).
func source_bars(v: Variant, at_bar := 0.0) -> float:
	var l := loop_of(v)
	if l:
		return float(l.bars)
	return maxf(1.0, ceilf(audio_bars(v, at_bar) - 1e-6)) if sample_of(v) else 1.0


## A scene's length in bars: its `bars`, or its longest loop's or sound's (at least 1).
func scene_bars(si: int) -> float:
	var s: Dictionary = scenes[si]
	if float(s.get("bars", 0.0)) > 0.0:
		return float(s.bars)
	var bars := 1.0
	for t in s.get("clips", {}):
		bars = maxf(bars, source_bars(s.clips[t]))
	return bars


## True when a timeline entry is a linked scene block, not a clip.
static func is_block(c: Dictionary) -> bool:
	return c.has("scene")


## What a timeline entry plays, as clips: the clip itself, or for a linked
## scene block one clip per track the scene has a loop or a sound on (a sound
## repeating, as in the scene). A block whose scene is gone plays nothing.
func clip_parts(c: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_block(c):
		out.append(c)
		return out
	var si := scene_index(String(c.scene))
	if si < 0:
		return out
	var clips: Dictionary = scenes[si].get("clips", {})
	for t in tracks:
		var tn := String(t.get("name", ""))
		var lv: Variant = clips.get(tn, clips.get(StringName(tn)))
		if lv == null or (loop_of(lv) == null and sample_of(lv) == null):
			continue
		var part := {track = tn, loop = lv, bar = float(c.get("bar", 0.0)), bars = float(c.get("bars", 1.0)), offset_bars = 0.0}
		if loop_of(lv) == null:
			part["repeat"] = true
		out.append(part)
	return out


## The timeline as clips only, linked blocks expanded in place; each clip has
## `_from`, the index of the timeline entry it came from.
func flat_timeline() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in timeline.size():
		for part in clip_parts(timeline[i]):
			var d := part.duplicate()
			d["_from"] = i
			out.append(d)
	return out


## A new timeline with scene `si` linked over bars [from_bar, to_bar): clips
## there on its tracks, and other blocks, are trimmed or split around it.
func linked(si: int, from_bar: float, to_bar: float) -> Array[Dictionary]:
	var keep_timeline := timeline
	var cleared := painted(si, from_bar, to_bar).filter(func(c: Dictionary) -> bool:
		return is_block(c) or not (float(c.get("bar", 0.0)) == from_bar and float(c.get("bars", 0.0)) == to_bar - from_bar and _in_scene(si, c)))
	var out: Array[Dictionary] = []
	for c: Dictionary in cleared:
		if not is_block(c):
			out.append(c)
			continue
		var b0 := float(c.get("bar", 0.0))
		var b1 := b0 + float(c.get("bars", 1.0))
		if b1 <= from_bar or b0 >= to_bar:
			out.append(c)
			continue
		if b0 < from_bar:
			var left: Dictionary = c.duplicate()
			left["bars"] = from_bar - b0
			out.append(left)
		if b1 > to_bar:
			var right: Dictionary = c.duplicate()
			right["bar"] = to_bar
			right["bars"] = b1 - to_bar
			out.append(right)
	timeline = keep_timeline
	out.append({scene = String(scenes[si].get("name", "")), bar = from_bar, bars = to_bar - from_bar})
	return out


## True when `c` is the clip painting scene `si` would write on its track.
func _in_scene(si: int, c: Dictionary) -> bool:
	var clips: Dictionary = scenes[si].get("clips", {})
	var tn := String(c.get("track", ""))
	var lv: Variant = clips.get(tn, clips.get(StringName(tn)))
	if lv == null:
		return false
	return (lv.resource_path if lv is Resource else String(lv)) == (c.loop.resource_path if c.get("loop") is Resource else String(c.get("loop", "")))


## A new timeline with linked block `ci` as ordinary clips, free of its scene.
func unlinked(ci: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in timeline.size():
		if i != ci or not is_block(timeline[i]):
			out.append(timeline[i].duplicate())
			continue
		for part in clip_parts(timeline[i]):
			var d := part.duplicate()
			var lv: Variant = d.loop
			d["loop"] = lv.resource_path if lv is Resource and (lv as Resource).resource_path != "" else lv
			out.append(d)
	return out


## The stretches [from, to) in bars where clip `ci` sounds: its own span,
## less wherever a clip that starts later on the same track covers it (one
## clip per track at a time; the earlier one resumes, in phase, after).
## `tl` is the list of clips `ci` indexes (default: the flat timeline, with
## `ci` a plain clip's index in `timeline`).
func clip_spans(ci: int, tl: Array = []) -> Array:
	if tl.is_empty():
		tl = flat_timeline()
		for k in tl.size():
			if int(tl[k].get("_from", -1)) == ci:
				ci = k
				break
	return _spans(tl, ci)


func _spans(timeline: Array, ci: int) -> Array:
	var c: Dictionary = timeline[ci]
	var b0 := float(c.get("bar", 0.0))
	var spans := [[b0, b0 + float(c.get("bars", 1.0))]]
	for j in timeline.size():
		var d: Dictionary = timeline[j]
		if j == ci or String(d.track) != String(c.track):
			continue
		var d0 := float(d.get("bar", 0.0))
		if d0 < b0 or (d0 == b0 and j < ci):
			continue
		var d1 := d0 + float(d.get("bars", 1.0))
		var cut := []
		for sp in spans:
			if d1 <= sp[0] or d0 >= sp[1]:
				cut.append(sp)
				continue
			if sp[0] < d0:
				cut.append([sp[0], d0])
			if d1 < sp[1]:
				cut.append([d1, sp[1]])
		spans = cut
	return spans


## The timeline's length: `length_bars`, or the end of its last clip.
func timeline_bars() -> float:
	if length_bars > 0.0:
		return length_bars
	var end := 0.0
	for c in timeline:
		end = maxf(end, float(c.get("bar", 0.0)) + float(c.get("bars", 1.0)))
	return end


## The timeline's sections: [{name, bar, bars}], cut at the markers (before
## the first marker, a section called "start").
func timeline_sections() -> Array:
	var end := timeline_bars()
	var ms := markers.duplicate()
	ms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.bar) < float(b.bar))
	var cuts := []
	if ms.is_empty() or float(ms[0].bar) > 0.0:
		cuts.append({name = "start", bar = 0.0})
	for m in ms:
		if float(m.bar) < end and (cuts.is_empty() or float(m.bar) > float(cuts[-1].bar)):
			cuts.append({name = String(m.name), bar = float(m.bar)})
	var out := []
	for i in cuts.size():
		var b0 := float(cuts[i].bar)
		var b1 := float(cuts[i + 1].bar) if i + 1 < cuts.size() else end
		if b1 > b0:
			out.append({name = String(cuts[i].name), bar = b0, bars = b1 - b0})
	return out


func _audible(track_name: String) -> bool:
	var ti := track_index(track_name)
	if ti < 0:
		return true
	if bool(tracks[ti].get("mute", false)):
		return false
	var soloed := tracks.filter(func(t: Dictionary) -> bool: return bool(t.get("solo", false)))
	return soloed.is_empty() or bool(tracks[ti].get("solo", false))


# ------------------------------------------------------------------ editing helpers

## A new timeline with scene `si`'s clips written over bars [from_bar,
## to_bar) on its tracks (clips there are trimmed or split around it).
func painted(si: int, from_bar: float, to_bar: float) -> Array[Dictionary]:
	var s: Dictionary = scenes[si]
	var clips: Dictionary = s.get("clips", {})
	var out: Array[Dictionary] = []
	for c in timeline:
		if is_block(c) or (not clips.has(String(c.track)) and not clips.has(StringName(c.track))):
			out.append(c.duplicate())
			continue
		var b0 := float(c.get("bar", 0.0))
		var b1 := b0 + float(c.get("bars", 1.0))
		if b1 <= from_bar or b0 >= to_bar:
			out.append(c.duplicate())
			continue
		if b0 < from_bar:
			var left: Dictionary = c.duplicate()
			left["bars"] = from_bar - b0
			out.append(left)
		if b1 > to_bar:
			var right: Dictionary = c.duplicate()
			right["bar"] = to_bar
			right["bars"] = b1 - to_bar
			right["offset_bars"] = float(c.get("offset_bars", 0.0)) + (to_bar - b0)
			out.append(right)
	for t in clips:
		var lv: Variant = clips[t]
		if loop_of(lv) == null and sample_of(lv) == null:
			continue
		var clip := {track = String(t), loop = lv.resource_path if lv is Resource else String(lv), bar = from_bar, bars = to_bar - from_bar, offset_bars = 0.0}
		if loop_of(lv) == null:
			clip["repeat"] = true   # as in the scene: the sound again on every pass
		out.append(clip)
	return out


## A new timeline with `clip` ({track, loop, bar, bars, offset_bars}) placed
## and the other clips on its track trimmed or split around it (a recorded
## take lands this way).
func with_clip(clip: Dictionary) -> Array[Dictionary]:
	var track := String(clip.track)
	var from_bar := float(clip.get("bar", 0.0))
	var to_bar := from_bar + float(clip.get("bars", 1.0))
	var out: Array[Dictionary] = []
	for c in timeline:
		var b0 := float(c.get("bar", 0.0))
		var b1 := b0 + float(c.get("bars", 1.0))
		if is_block(c) or String(c.track) != track or b1 <= from_bar or b0 >= to_bar:
			out.append(c.duplicate())
			continue
		if b0 < from_bar:
			var left: Dictionary = c.duplicate()
			left["bars"] = from_bar - b0
			out.append(left)
		if b1 > to_bar:
			var right: Dictionary = c.duplicate()
			right["bar"] = to_bar
			right["bars"] = b1 - to_bar
			right["offset_bars"] = float(c.get("offset_bars", 0.0)) + (to_bar - b0)
			out.append(right)
	var placed := clip.duplicate()
	placed["track"] = track
	placed["offset_bars"] = float(clip.get("offset_bars", 0.0))
	out.append(placed)
	return out


# ------------------------------------------------------------------ compiling

## The arrangement as a song: `mode` "timeline" (sections at the markers) or
## "scenes" (a section per scene). Tracks become lanes (a drum loop on
## track "drums" gives drums.kick, drums.snare ...); a track's gain, pan and
## send become the song's `mix`, its `intensity` range `intensity_lanes`, its
## lanes one group (`lane_groups`) with the track's `fx` (`group_fx`).
## Muted tracks (and, when any track is soloed, the others) are left out.
## Cached by a hash of the arrangement and its loops.
func to_song(mode := "timeline") -> AKSong:
	var k := key(mode)
	if _songs.has(k):
		return _songs[k]
	var song := AKSong.new()
	song.tempo = tempo
	song.reverb = reverb.duplicate(true)
	song.master_fx = master_fx.duplicate(true)
	song.stingers = stingers.duplicate(true)
	song.intensity = intensity
	var lanes := {}
	if mode == "scenes":
		for si in scenes.size():
			var s: Dictionary = scenes[si]
			var bars := scene_bars(si)
			var start := 0.0
			for sec in song.sections:
				start += float(sec.bars)
			var beats := tempo.beats_at_bar(start + bars) - tempo.beats_at_bar(start)
			var pats := []
			for t in tracks:
				var tn := String(t.get("name", ""))
				var clips: Dictionary = s.get("clips", {})
				var lv: Variant = clips.get(tn, clips.get(StringName(tn)))
				var l := _played(lv, tn, start)
				if l == null or not _audible(tn):
					continue
				var p := l.to_pattern(beats, tn, 0.0, 0.0, -1.0, tn)
				_note_lanes(p, tn, lanes)
				pats.append(p)
			song.sections.append({name = String(s.get("name", "scene%d" % si)), bars = bars, patterns = pats})
		_compile_transitions(song, lanes)
	else:
		var flat := flat_timeline()
		for sec: Dictionary in timeline_sections():
			var s0 := float(sec.bar)
			var s1 := s0 + float(sec.bars)
			var beat0 := tempo.beats_at_bar(s0)
			var beats := tempo.beats_at_bar(s1) - beat0
			var pats := []
			for ci in flat.size():
				var c: Dictionary = flat[ci]
				var tn := String(c.get("track", ""))
				if track_index(tn) < 0 or not _audible(tn):
					continue
				var l := track_loop(loop_of(c.get("loop")), tn)
				var cb := float(c.get("bar", 0.0))
				if l == null and sample_of(c.get("loop")) != null:
					if bool(c.get("repeat", false)):
						l = audio_loop(c.get("loop"), c, 0.0, cb)
					else:
						# Played once: each stretch of the clip that sounds starts in the
						# section it begins in and runs on across markers, cut at its end.
						for sp in _spans(flat, ci):
							var a0 := float(sp[0])
							if a0 < s0 or a0 >= s1:
								continue
							var o := c.duplicate()
							var lead := tempo.bar_to_seconds(a0) - tempo.bar_to_seconds(cb - float(c.get("offset_bars", 0.0)))
							o["start_s"] = float(c.get("start_s", 0.0)) + maxf(0.0, lead)
							if a0 > cb + 1e-6:
								o["fade_in_s"] = maxf(float(c.get("fade_in_s", 0.0)), 0.005)
							var al := audio_loop(c.get("loop"), o, float(sp[1]) - a0, a0)
							if al == null:
								continue
							var pa := al.to_pattern(beats, tn, 0.0, tempo.beats_at_bar(a0) - beat0, minf(al.length_beats(), beats - (tempo.beats_at_bar(a0) - beat0)), tn)
							_note_lanes(pa, tn, lanes)
							pats.append(pa)
						continue
				if l == null:
					continue
				for sp in _spans(flat, ci):
					var from := maxf(s0, float(sp[0]))
					var to := minf(s1, float(sp[1]))
					if to <= from:
						continue
					var phase := tempo.beats_at_bar(from) - tempo.beats_at_bar(cb) + float(c.get("offset_bars", 0.0)) * l.bar_beats()
					var at := tempo.beats_at_bar(from) - beat0
					var p := l.to_pattern(beats, tn, phase, at, tempo.beats_at_bar(to) - tempo.beats_at_bar(from), tn)
					_note_lanes(p, tn, lanes)
					pats.append(p)
			song.sections.append({name = String(sec.name), bars = float(sec.bars), patterns = pats})
	for lane in lanes:
		var t: Dictionary = tracks[track_index(lanes[lane])]
		# The track's level, pan and send are its group's (live: one fader on
		# one bus, so a move is heard under notes already sounding).
		var m := {gain_db = float(t.get("gain_db", 0.0)), pan = float(t.get("pan", 0.0))}
		if t.has("send"):
			m["send"] = float(t.send)
		song.group_mix[String(lanes[lane])] = m
		song.lane_groups[lane] = String(lanes[lane])
		if t.has("intensity"):
			song.intensity_lanes[lane] = (t.intensity as Array).duplicate()
		var fx: Array = t.get("fx", [])
		if not fx.is_empty():
			song.group_fx[String(lanes[lane])] = fx.duplicate(true)
	if mode != "scenes":
		_compile_automation(song)
	_compile_parameters(song, lanes)
	_songs[k] = song
	return song


func _note_lanes(p: AKPattern, track_name: String, lanes: Dictionary) -> void:
	for l in p.lanes:
		lanes[String(l.name)] = track_name


## Forget compiled songs (they're also re-made whenever the hash changes).
static func clear_cache() -> void:
	_songs.clear()
	_file_samples.clear()
	_audio_loops.clear()


## Hash of everything that changes the compiled song in `mode`.
func key(mode := "timeline") -> String:
	return JSON.stringify({mode = mode, a = AK._hashable(describe())}, "", true, true).sha256_text()


func describe() -> Dictionary:
	var loops := {}
	for s in scenes:
		for t in s.get("clips", {}):
			_describe_loop(s.clips[t], loops)
	for c in timeline:
		_describe_loop(c.get("loop"), loops)
	for r in transitions:
		for t in r.get("fill", {}):
			_describe_loop(r.fill[t], loops)
		if sample_of(r.get("stinger")) != null:
			_describe_loop(r.get("stinger"), loops)
	for t in tracks:
		var inst := track_instrument(String(t.get("name", "")))
		if inst:
			loops["instrument:" + String(t.get("name", ""))] = AK._hashable(inst)
	return {tempo = {bpm = tempo.bpm, beats_per_bar = tempo.beats_per_bar, offset_s = tempo.offset_s, changes = tempo.changes},
		tracks = tracks, scenes = scenes, timeline = timeline, markers = markers, length_bars = length_bars,
		stingers = stingers, transitions = transitions, parameters = parameters, parameter_values = parameter_values, automation = automation, reverb = reverb, master_fx = master_fx, intensity = intensity, loops = loops}


func _describe_loop(v: Variant, into: Dictionary) -> void:
	var l := loop_of(v)
	if l == null:
		var s := sample_of(v)
		if s:
			into[s.resource_path if s.resource_path != "" else str(s.get_instance_id())] = s.describe()
		return
	var id: String = l.resource_path if l.resource_path != "" else str(l.get_instance_id())
	into[id] = l.describe()
