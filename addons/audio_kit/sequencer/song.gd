# SPDX-License-Identifier: Apache-2.0
@tool
## An arrangement: sections of patterns on one tempo map, with lane mixing,
## automation, a shared reverb and a master chain.
##
##   sections = [
##     {name = "intro", bars = 2, patterns = [arp]},
##     {name = "drop",  bars = 4, patterns = [arp, drums], automation = {"arp.cutoff_hz": [[0.0, 600.0], [1.0, 3000.0]]}},
##     {name = "outro", bars = 1, patterns = [arp], mute = ["hat"], gain_db = -4.0},
##   ]
##
## Section keys: name, bars (may be fractional), patterns (AKPattern or
## res:// paths; each restarts at the section start), mute (lane names),
## transpose (semitones), gain_db, automation ("lane.param" -> breakpoints
## [[position 0..1 across the section, value], ...]; param is any voice or
## effect parameter, or gain_db).
##
## Every note can also become a cue (`to_cues`), so motion can follow music.
@icon("res://addons/audio_kit/icons/palette.svg")
class_name AKSong
extends Resource

@export var tempo: AKTempoMap
@export var sections: Array[Dictionary] = []
## Per-lane mix: lane name -> {gain_db, pan, send}. Adds to the lane's own.
@export var mix: Dictionary = {}
## Overall level of the song when mixed under effects (render_cues).
@export var gain_db := 0.0
## The song's shared reverb (as AKCueMap.reverb). Used when rendered alone;
## under a cue map, the cue map's reverb is used for both.
@export var reverb: Dictionary = {room = 0.5, damp = 0.5, width = 1.0, quality = &"full", return_db = 0.0}
## Vertical remixing: lane name -> [from, to] on a 0..1 intensity scale. The
## lane is silent below `from` and fades in (equal power) to full by `to`;
## lanes not listed always play. Live, AKLive.set_music_intensity() moves it
## while the music plays; baked renders use `intensity`.
@export var intensity_lanes: Dictionary = {}
## The intensity baked renders (and live playback, until changed) use.
@export_range(0.0, 1.0) var intensity := 1.0
## Sounds that mark a change of section: a riser into the drop, a hit on
## the downbeat. Each: {to = "drop" or "*", from = "" (any) or a section
## name, recipe = AKRecipe or res:// path, gain_db, intensity}. The most
## specific match plays (from and to, then to, then "*"), on the "stinger"
## lane, landing on the new section's first beat; give the recipe a negative
## offset_s to lead in. Not at the very start of the song. Live, the lead-in
## can be up to AKLive.lookahead_s long.
@export var stingers: Array[Dictionary] = []
## Transitions between sections for the live sequencer (AKLive.song_queue):
## [{from, to, leave, sections}]. `leave` ("" = as asked, or "beat", "bar",
## "section", "now") is when the switch leaves `from`. `sections` are bridge
## sections ({name, bars, patterns}, as in `sections`) played between the two,
## one per bar of `from` the switch can leave at (so what carries on from
## `from` is in phase); empty for none. Bridges aren't part of the song played
## straight through or baked. An arrangement writes these from its transitions.
@export var bridges: Array[Dictionary] = []
## Game parameters (AKLive.set_parameter): named numbers that move the mix
## while the song plays. [{name, min, max, default, value, links, scenes}]:
## `links` are [{kind = "gain", group, at_min, at_max, curve, baked_db}] (a
## group's level in dB; `baked_db` is what `value` already put into `mix`) and
## [{kind = "fx", group, index, key, at_min, at_max, curve}] (a setting of the
## group's insert `index`, counted from 0); `scenes` are [{above, scene}]: the
## section to play while the parameter is at or above `above`. `value` is what
## `mix` and `group_fx` were made with, so a bake is the song at those values.
## An arrangement writes these from its parameters.
@export var parameters: Array[Dictionary] = []
## `group_fx` before the parameters moved its settings: what links start from.
@export var base_group_fx: Dictionary = {}
## Lanes mixed together before effects: lane name -> group (an
## arrangement's track). Live, a group shares one bus (one fader, one meter).
@export var lane_groups: Dictionary = {}
## Insert effects per group (or per lane, for lanes in no group): group ->
## [effect specs] (chorus, flanger, phaser, eq, compressor, saturate, as in a
## patch's `effects`). They run on the group's dry signal, after its notes'
## levels and intensity and before the shared reverb's return is added; the
## reverb send is taken before them. Baked here and live on the group's bus
## (AKLive), the same code (ak::Fx / AKStreamFx).
@export var group_fx: Dictionary = {}
## A group's place in the mix: group -> {gain_db, pan, send}. The level adds
## to every lane's; `pan` (-1..1) balances the group's dry sound after its
## lanes' own pans; `send`, when there, is the reverb send of every note in
## it. Live, these sit on the group's bus (AKLive), so moving one is heard at
## once, under notes already sounding. An arrangement writes its tracks here.
@export var group_mix: Dictionary = {}
## Automation (AKAutomation): [{group, kind, points = [[time_s, value], ...]}]
## with `kind` "gain" (the group's level in dB), "pan", "send" or "fx" (and
## `index`, `key`: a setting of the group's insert `index`, from 0). Level, pan
## and send come on top of `group_mix`. Song time, so they belong to a song
## played straight through. An arrangement writes its timeline's lanes here.
@export var group_automation: Array[Dictionary] = []
## How long a track's insert chain runs past the end of its sound in a bake.
const INSERT_TAIL_S := 1.0
## Master chain when rendered alone.
@export var master_fx: Array[Dictionary] = [{type = &"dcblock"}, {type = &"loudness", target_lufs = -16.0}, {type = &"limit", ceiling_db = -1.5}]


## Start time (seconds) and length (bars) of each section, in order.
func layout() -> Array:
	var out := []
	var bar := 0.0
	for s in sections:
		var bars := float(s.get("bars", 1.0))
		out.append({name = String(s.get("name", "")), start_bar = bar, bars = bars,
			start_s = tempo.bar_to_seconds(bar), end_s = tempo.bar_to_seconds(bar + bars)})
		bar += bars
	return out


func length_s() -> float:
	var l := layout()
	return l[l.size() - 1].end_s if not l.is_empty() else 0.0


## Every note event, in time order, with section, bar and automation applied.
func events() -> Array:
	var out := []
	var lay := layout()
	for si in sections.size():
		out.append_array(section_events(si, lay, 0, si - 1))
	out.sort_custom(_before)
	return out


## Time order with ties broken by lane, then pitch, so every caller sees the
## same sequence (per-lane variant counters depend on it).
static func _before(a: Dictionary, b: Dictionary) -> bool:
	if a.time_s != b.time_s:
		return a.time_s < b.time_s
	if String(a.lane) != String(b.lane):
		return String(a.lane) < String(b.lane)
	return int(a.get("midi", -1)) < int(b.get("midi", -1))


## The bridge from one section to another ({} = none).
func bridge_for(from_name: String, to_name: String) -> Dictionary:
	for b: Dictionary in bridges:
		if String(b.get("from", "")) == from_name and String(b.get("to", "")) == to_name:
			return b
	return {}


func _stinger(from_name: String, to_name: String) -> Dictionary:
	var best := {}
	var rank := 0
	for st: Dictionary in stingers:
		var t := String(st.get("to", "*"))
		var f := String(st.get("from", ""))
		if (t != to_name and t != "*") or (f != "" and f != from_name):
			continue
		var r := (2 if t == to_name else 0) + (1 if f != "" else 0) + 1
		if r > rank:
			rank = r
			best = st
	return best


## A lane's level (linear) at intensity `x`: 1 for lanes not in
## intensity_lanes, else silent below `from`, equal-power fade-in to `to`.
func intensity_gain(lane: Variant, x: float) -> float:
	var r: Variant = intensity_lanes.get(String(lane), intensity_lanes.get(StringName(lane)))
	if r == null:
		return 1.0
	var lo := float(r[0])
	var hi := float(r[1])
	if hi <= lo:
		return 1.0 if x >= lo else 0.0
	return sin(clampf((x - lo) / (hi - lo), 0.0, 1.0) * PI * 0.5)


## Index of the section called `section_name`, or -1.
func section_index(section_name: String) -> int:
	for i in sections.size():
		if String(sections[i].get("name", "")) == section_name:
			return i
	return -1


## One section's note events in song time (as `events()` gives them), sorted.
## `take` > 0 reseeds humanize and probability for a repeat of the section
## (the live sequencer's loops), so repeats aren't identical.
##
## `from_si` is the section played before (-1 = none): it picks the stinger.
func section_events(si: int, lay: Array = [], take := 0, from_si := -1) -> Array:
	if lay.is_empty():
		lay = layout()
	var out := []
	if from_si >= 0:
		var st := _stinger(String(sections[from_si].get("name", "")), String(sections[si].get("name", "")))
		if not st.is_empty():
			var r: Variant = st.get("recipe")
			var recipe: AKRecipe = load(r) if r is String else r
			if recipe:
				var L0: Dictionary = lay[si]
				out.append({time_s = float(L0.start_s), lane = "stinger", recipe = recipe, velocity = float(st.get("intensity", 1.0)),
					midi = -1, note_hz = 0.0, gate_s = 0.0, step = 0, beat = 0.0, keytrack = false,
					gain_db = float(st.get("gain_db", 0.0)) + float(mix.get("stinger", {}).get("gain_db", 0.0)),
					pan = float(mix.get("stinger", {}).get("pan", 0.0)), send = float(mix.get("stinger", {}).get("send", -1.0)),
					section = L0.name, bar = floori(float(L0.start_bar) + 1e-6), overrides = {}})
	out.append_array(events_of(sections[si], lay[si], si * 31, take))
	out.sort_custom(_before)
	return out


## The note events of one section dictionary laid out as `L` ({name,
## start_bar, bars, start_s, end_s}): what section_events gives for a section
## of the song, and what the live sequencer plays for a bridge.
func events_of(s: Dictionary, L: Dictionary, seed_base := 0, take := 0) -> Array:
	var out := []
	var beats := float(L.bars) * tempo.beats_per_bar_at(L.start_bar)
	var auto: Dictionary = s.get("automation", {})
	for pi in s.get("patterns", []).size():
		var p := _pattern(s.patterns[pi])
		if p == null:
			continue
		for e in p.events(tempo, L.start_bar, beats, int(s.get("transpose", 0)), s.get("mute", []), seed_base + pi + take * 1009):
			e["section"] = L.name
			e["bar"] = floori(tempo.seconds_to_bar(e.time_s) + 1e-6)
			e["gain_db"] = float(e.gain_db) + float(s.get("gain_db", 0.0)) + float(mix.get(e.lane, {}).get("gain_db", 0.0))
			e["pan"] = clampf(float(e.pan) + float(mix.get(e.lane, {}).get("pan", 0.0)), -1.0, 1.0)
			if mix.get(e.lane, {}).has("send"):
				e["send"] = float(mix[e.lane].send)
			var ov := {}
			var pos := (float(e.time_s) - float(L.start_s)) / maxf(1e-6, float(L.end_s) - float(L.start_s))
			for k in auto:
				var ks := String(k)
				if ks.begins_with(String(e.lane) + "."):
					var v := _curve_at(auto[k], pos)
					var param := ks.substr(String(e.lane).length() + 1)
					if param == "gain_db":
						e["gain_db"] = float(e.gain_db) + v
					else:
						ov[param] = v
			e["overrides"] = ov
			out.append(e)
	out.sort_custom(_before)
	return out


## The render overrides for one event (pitch, gate, automation).
static func event_overrides(e: Dictionary) -> Dictionary:
	var ov: Dictionary = e.get("overrides", {}).duplicate()
	ov["_gate_s"] = snappedf(float(e.gate_s), 1e-5)
	if float(e.get("cut_s", 0.0)) > 0.0:
		ov["_cut_s"] = snappedf(float(e.cut_s), 1e-5)
	if e.has("controls"):
		ov["_controls"] = e.controls
	if int(e.midi) >= 0:
		ov["_note_hz"] = snappedf(float(e.note_hz), 1e-4)
		ov["_keytrack"] = bool(e.keytrack)
	return ov


## Render the song: {mix, stems, events}. `send_bus`, when given, collects
## the reverb sends instead of a reverb here (render_cues shares one reverb).
## `master` applies the master chain.
func render(with_stems := false, master := true, send_bus: AKBuffer = null) -> Dictionary:
	var sr := AK.sample_rate
	var out := AKBuffer.new(roundi(length_s() * sr), sr)
	var lane_bufs := {}
	var own_send := send_bus == null
	var bus := AKBuffer.new(0, sr) if own_send else send_bus
	var memo := {}
	var counts := {}
	var evs := events()
	var auto := automation_by_group()
	var group_sends := {}   # groups whose send is shaped by automation: their sends, apart
	for e in evs:
		var recipe: AKRecipe = e.recipe
		var ov := event_overrides(e)
		var idx: int = counts.get(e.lane, 0)
		counts[e.lane] = idx + 1
		if not lane_bufs.has(e.lane):
			lane_bufs[e.lane] = {buf = AKBuffer.new(0, sr), send = AKBuffer.new(0, sr), pan = float(e.pan)}
		var grp_e := group_of(e.lane)
		var gm := mix_of(grp_e)
		var g := AKDsp.db_to_gain(float(e.gain_db) + gain_db + float(gm.get("gain_db", 0.0))) * intensity_gain(e.lane, intensity)
		if g <= 0.0:
			continue   # a lane faded out by intensity: nothing to render
		var key := AK.bake_key(recipe, float(e.velocity), {}, idx, ov)
		var buf: AKBuffer = memo.get(key)
		if buf == null:
			buf = AK.render(recipe, float(e.velocity), {}, idx, ov)
			memo[key] = buf
		var at := roundi((float(e.time_s) + recipe.offset_s) * sr)
		buf.mix_into(lane_bufs[e.lane].buf, at, g)
		var send := float(gm.send) if gm.has("send") else (float(e.send) if float(e.send) >= 0.0 else buf.send)
		if send > 0.0:
			var a: Dictionary = auto.get(grp_e, {})
			if a.has("gain") or a.has("send"):
				if not group_sends.has(grp_e):
					group_sends[grp_e] = AKBuffer.new(0, sr)
				buf.mix_into(group_sends[grp_e], at, g * send)
			else:
				buf.mix_into(bus, at, g * send)
	var stems := {}
	var groups := {}
	for lane in lane_bufs:
		var lb: AKBuffer = lane_bufs[lane].buf
		AK._balance(lb, float(lane_bufs[lane].pan))
		var grp := group_of(lane)
		AK._balance(lb, clampf(float(mix_of(grp).get("pan", 0.0)), -1.0, 1.0))
		if not fx_of(grp).is_empty() or auto.has(grp):
			if not groups.has(grp):
				groups[grp] = AKBuffer.new(0, sr)
			lb.mix_into(groups[grp], 0)
			continue
		lb.mix_into(out, 0)
		if with_stems:
			stems["music." + String(lane)] = lb
	# Track automation and inserts: each group's sum through its level and pan
	# curves and then its chain, from song time 0 over the whole song and a
	# settling tail (delay lines ring on, and filters and compressors keep
	# moving after the last note), as the live bus runs on.
	for grp in groups:
		var gb: AKBuffer = groups[grp]
		var a: Dictionary = auto.get(grp, {})
		var gs: AKBuffer = group_sends.get(grp)
		if a.has("gain"):
			var c := AKAutomation.curve(a.gain.points, sr)
			AKAutomation.apply_gain(gb, c[0], c[1])
			if gs:
				AKAutomation.apply_gain(gs, c[0], c[1])
		if a.has("pan"):
			var c := AKAutomation.curve(a.pan.points, sr)
			AKAutomation.apply_pan(gb, c[0], c[1])
		if gs:
			if a.has("send"):
				var c := AKAutomation.curve(a.send.points, sr)
				AKAutomation.apply_scale(gs, c[0], c[1])
			gs.mix_into(bus, 0)
		var fx := fx_of(grp)
		if not fx.is_empty():
			gb.resize(maxi(gb.frames(), out.frames()) + roundi(maxf(INSERT_TAIL_S, AKStreamFx.tail_s(fx)) * sr))
			var lr := AKStreamFx.process_events(fx, gb.l, gb.r, sr, AKAutomation.fx_events(fx, a.get("fx", []), sr) if a.has("fx") else {})
			gb.l = lr[0]
			gb.r = lr[1]
		gb.mix_into(out, 0)
		if with_stems:
			stems["music." + String(grp)] = gb
	if own_send and bus.frames() > 0 and bus.peak() > 0.0:
		var wet := AKReverb.wet(bus, float(reverb.get("room", 0.5)), float(reverb.get("damp", 0.5)), float(reverb.get("width", 1.0)),
			float(reverb.get("tail_s", -1.0)), StringName(reverb.get("quality", &"full")))
		wet.mix_into(out, 0, AKDsp.db_to_gain(float(reverb.get("return_db", 0.0))))
		if with_stems:
			stems["music.reverb"] = wet
	if master:
		for f in master_fx:
			AK.apply_fx(out, f)
	for k in stems:
		stems[k].resize(out.frames())
	return {mix = out, stems = stems, events = evs}


## The group a lane is mixed in (its own name when it's in none).
func group_of(lane: Variant) -> String:
	return String(lane_groups.get(String(lane), lane_groups.get(StringName(lane), String(lane))))


## A group's `group_mix` entry ({} for none).
func mix_of(group: Variant) -> Dictionary:
	var v: Variant = group_mix.get(String(group), group_mix.get(StringName(group), {}))
	return v if v is Dictionary else {}


## The automation lanes by group: {group: {gain: lane, pan: lane, send: lane,
## fx: [lanes]}}, lanes without points left out (the last lane of a kind wins).
func automation_by_group() -> Dictionary:
	var out := {}
	for lane: Dictionary in group_automation:
		var kind := String(lane.get("kind", ""))
		if not kind in AKAutomation.KINDS or (lane.get("points", []) as Array).is_empty():
			continue
		var g := String(lane.get("group", ""))
		if not out.has(g):
			out[g] = {}
		if kind == "fx":
			if not out[g].has("fx"):
				out[g]["fx"] = []
			out[g].fx.append(lane)
		else:
			out[g][kind] = lane
	return out


## A parameter link's value when its parameter `p` is at `v`: from `at_min` at
## the parameter's min to `at_max` at its max, along a line ("lin") or, for
## frequencies and times, evenly in ratio ("exp": the default for settings
## named *_hz, when both ends are above 0).
static func link_value(link: Dictionary, p: Dictionary, v: float) -> float:
	var lo := float(p.get("min", 0.0))
	var hi := float(p.get("max", 1.0))
	var t := clampf((v - lo) / (hi - lo), 0.0, 1.0) if hi != lo else 0.0
	var a := float(link.get("at_min", 0.0))
	var b := float(link.get("at_max", 0.0))
	var curve := String(link.get("curve", ""))
	if curve == "":
		curve = "exp" if String(link.get("key", "")).ends_with("_hz") else "lin"
	if curve == "exp" and a > 0.0 and b > 0.0:
		return a * pow(b / a, t)
	return lerpf(a, b, t)


## The section a parameter with `scenes` asks for at `v` ("" = none).
static func scene_at(p: Dictionary, v: float) -> String:
	var best := ""
	var best_above := -INF
	for s: Dictionary in p.get("scenes", []):
		var above := float(s.get("above", 0.0))
		if v >= above and above >= best_above:
			best_above = above
			best = String(s.get("scene", ""))
	return best


## What the parameters add to a group's level in dB, at `values` ({name: value};
## a parameter missing there is at the value the song was made with).
func parameter_gain_db(group: String, values: Dictionary) -> float:
	var db := 0.0
	for p: Dictionary in parameters:
		var v := float(values.get(String(p.name), p.get("value", p.get("default", 0.0))))
		for l: Dictionary in p.get("links", []):
			if String(l.get("kind", "")) == "gain" and String(l.get("group", "")) == group:
				db += link_value(l, p, v)
	return db


## A group's insert effects with the parameters at `values`.
func fx_at(group: String, values: Dictionary) -> Array:
	var base: Variant = base_group_fx.get(group, fx_of(group))
	var out := []
	for spec: Dictionary in (base if base is Array else []):
		out.append(spec.duplicate(true))
	for p: Dictionary in parameters:
		var v := float(values.get(String(p.name), p.get("value", p.get("default", 0.0))))
		for l: Dictionary in p.get("links", []):
			if String(l.get("kind", "")) == "fx" and String(l.get("group", "")) == group:
				var i := int(l.get("index", -1))
				if i >= 0 and i < out.size():
					out[i][String(l.key)] = link_value(l, p, v)
	return out


## The groups a parameter moves (levels and effects).
func parameter_groups() -> Array:
	var out := []
	for p: Dictionary in parameters:
		for l: Dictionary in p.get("links", []):
			if not out.has(String(l.get("group", ""))):
				out.append(String(l.get("group", "")))
	return out


## A group's insert effects ([] for none).
func fx_of(group: Variant) -> Array:
	var v: Variant = group_fx.get(String(group), group_fx.get(StringName(group), []))
	return v if v is Array else []


## Hash of everything that changes the song's sound.
func key() -> String:
	var parts := []
	var counts := {}
	for e in events():
		var idx: int = counts.get(e.lane, 0)
		counts[e.lane] = idx + 1
		parts.append([snappedf(float(e.time_s), 1e-6), e.lane, snappedf(float(e.gain_db), 1e-4), snappedf(float(e.pan), 1e-4),
			snappedf(float(e.send), 1e-4), AK.bake_key(e.recipe, float(e.velocity), {}, idx, event_overrides(e))])
	var payload := {events = parts, gain = gain_db, reverb = reverb, master = master_fx, length = length_s(),
		intensity = intensity, intensity_lanes = intensity_lanes}
	if not group_fx.is_empty():
		payload["groups"] = lane_groups
		payload["group_fx"] = group_fx
	if not group_mix.is_empty():
		payload["group_mix"] = group_mix
		payload["groups"] = lane_groups
	if not group_automation.is_empty():
		payload["group_automation"] = group_automation
		payload["groups"] = lane_groups
	return JSON.stringify(payload, "", true, true).sha256_text()


## The song as motion kit-style cues: "music.<lane>" per note (intensity =
## velocity; data: lane, note, section, bar, source = "song") and
## "music.section" at each section start. Renderers skip cues whose
## data.source is "song", so adding them to a composition doesn't play twice.
func to_cues(fps := 30.0) -> Array:
	var out := []
	for L in layout():
		out.append({name = "music.section", time = L.start_s, frame = L.start_s * fps, intensity = 1.0,
			data = {source = "song", section = L.name}})
	for e in events():
		out.append({name = "music." + String(e.lane), time = e.time_s, frame = float(e.time_s) * fps, intensity = e.velocity,
			data = {source = "song", lane = e.lane, note = e.midi, section = e.section, bar = e.bar}})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	return out


static func _pattern(p: Variant) -> AKPattern:
	if p is AKPattern:
		return p
	if (p is String or p is StringName) and ResourceLoader.exists(String(p)):
		return load(String(p))
	push_error("AKSong: pattern %s not found" % p)
	return null


static func _curve_at(points: Variant, pos: float) -> float:
	var pts: Array = points
	if pts.is_empty():
		return 0.0
	if pos <= float(pts[0][0]):
		return float(pts[0][1])
	for i in range(1, pts.size()):
		var a: Array = pts[i - 1]
		var b: Array = pts[i]
		if pos <= float(b[0]):
			var u := (pos - float(a[0])) / maxf(1e-9, float(b[0]) - float(a[0]))
			return lerpf(float(a[1]), float(b[1]), u)
	return float(pts[pts.size() - 1][1])
