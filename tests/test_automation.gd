# SPDX-License-Identifier: Apache-2.0
# Sequencer v2, phase 5: automation and polish. A lane drawn over the timeline
# moves a track's level, pan, send or an insert's setting; a bake hears it and
# live playback matches the bake, from the top, from part-way in and round a
# loop. A track's level, pan and send sit on its bus, so a mixer move is heard
# under notes already sounding. A track's instrument plays its loops in place
# of their own. The Sequencer page draws lanes and shows the faders' numbers.
extends RefCounted

const OUT := "user://test_automation/"
const SR := 48000
const FILTER := {type = "filter", mode = "lowpass", cutoff_hz = 2000.0, q = 0.707, slope_db = 12.0}


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _loops() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(OUT + "loops/")
	var out := {}
	var beat := AKLoop.new()
	beat.kind = "percussive"
	beat.instrument = AKLibrary.kit("punch")
	beat.notes = [[0, 24, 0, 1.0], [192, 24, 0, 1.0], [96, 24, 1, 0.9], [288, 24, 1, 0.9]]
	for t in range(0, 384, 48):
		beat.notes.append([t, 24, 3, 0.7])
	# A bright, sustained part: a filter, a pan and a fade on it are easy to measure.
	var pad := AKLoop.new()
	pad.kind = "synth"
	pad.instrument = load("res://addons/audio_kit/patches/saw_lead.tres")
	pad.notes = [[0, 372, 57, 0.8], [0, 372, 64, 0.8]]
	# One note four bars long, for moves under a note that is already sounding.
	var drone := AKLoop.new()
	drone.kind = "synth"
	drone.bars = 4
	drone.instrument = load("res://addons/audio_kit/patches/saw_lead.tres")
	drone.notes = [[0, 1530, 57, 0.8]]
	for pair in [["beat", beat], ["pad", pad], ["drone", drone]]:
		var l: AKLoop = pair[1]
		l.resource_name = pair[0]
		var path := OUT + "loops/%s.tres" % pair[0]
		ResourceSaver.save(l, path)
		out[pair[0]] = path
	return out


## 120 bpm, four bars: drums and a pad with a low-pass and a reverb send.
func _arr(p: Dictionary, lanes: Array[Dictionary] = []) -> AKArrangement:
	var a := AKArrangement.new()
	a.tempo = AKTempoMap.make(120.0)
	a.tracks = [{name = "drums", gain_db = -3.0}, {name = "pad", gain_db = -6.0, pan = 0.2, send = 0.3, fx = [FILTER.duplicate()]}]
	a.timeline = [{track = "drums", loop = p.beat, bar = 0.0, bars = 4.0}, {track = "pad", loop = p.pad, bar = 0.0, bars = 4.0}]
	a.scenes = [{name = "a", bars = 0.0, clips = {"drums": p.beat, "pad": p.pad}}]
	a.master_fx = [{type = &"dcblock"}, {type = &"limit", ceiling_db = -1.0}]
	a.automation = lanes
	return a


func _lab(a: AKArrangement) -> AKSequencerLab:
	var lab := AKSequencerLab.new()
	lab.audio_output = false
	_tree().root.add_child(lab)
	lab.set_save_dir(OUT)
	lab.open_arrangement(a)
	return lab


func _live(song: AKSong, sequenced := true) -> AKLive:
	var live := AKLive.new()
	var m := AKCueMap.new()
	m.master_fx = song.master_fx
	m.reverb = song.reverb
	live.prepare([], m, 30.0, 0.0, song, sequenced)
	return live


func _snr(a: AKBuffer, ref: AKBuffer, from_s: float, to_s: float, ref_from_s := -1.0) -> float:
	var se := 0.0
	var ss := 0.0
	var off := roundi((ref_from_s - from_s) * SR) if ref_from_s >= 0.0 else 0
	for i in range(roundi(from_s * SR), mini(roundi(to_s * SR), mini(a.frames(), ref.frames() - off))):
		var el := a.l[i] - ref.l[i + off]
		var er := a.r[i] - ref.r[i + off]
		se += el * el + er * er
		ss += ref.l[i + off] * ref.l[i + off] + ref.r[i + off] * ref.r[i + off]
	return 10.0 * log(ss / maxf(se, 1e-30)) / log(10.0)


func _rms(x: PackedFloat32Array, from_s: float, to_s: float) -> float:
	var ss := 0.0
	var a := roundi(from_s * SR)
	var b := mini(roundi(to_s * SR), x.size())
	for i in range(a, b):
		ss += x[i] * x[i]
	return sqrt(ss / maxi(1, b - a))


static func _db(x: float) -> float:
	return 20.0 * log(maxf(x, 1e-12)) / log(10.0)


const LANES: Array[Dictionary] = [
	{target = "drums.gain_db", points = [[0.0, -30.0], [2.0, 0.0], [3.0, -6.0]]},
	{target = "pad.pan", points = [[0.0, -0.8], [4.0, 0.8]]},
	{target = "pad.send", points = [[1.0, 0.0], [3.0, 0.6]]},
	{target = "pad.fx1.cutoff_hz", points = [[0.0, 300.0], [3.0, 9600.0]]},
]


func test_curves_and_effect_changes() -> String:
	var c := AKAutomation.curve([[1.0, 4.0], [0.0, 0.0], [2.0, 4.0]], 100)
	if c[0] != PackedInt64Array([0, 100, 200]) or c[1] != PackedFloat64Array([0.0, 4.0, 4.0]):
		return "points in time order, as samples: %s" % [c]
	var got := [AKAutomation.value_at(c[0], c[1], -5), AKAutomation.value_at(c[0], c[1], 25), AKAutomation.value_at(c[0], c[1], 150), AKAutomation.value_at(c[0], c[1], 999)]
	if got != [0.0, 1.0, 4.0, 4.0]:
		return "held before, a line between, held after: %s" % [got]
	# A window keeps the whole curve's values at its ends.
	var w := AKAutomation.window(c[0], c[1], 50, 150)
	if w[0] != PackedInt64Array([50, 100, 149]) or absf(w[1][0] - 2.0) > 1e-9 or absf(w[1][2] - 4.0) > 1e-9:
		return "a window: %s" % [w]
	# Applying a curve to a buffer is the same sum, sample by sample.
	var buf := AKBuffer.new(300, 100)
	buf.l.fill(1.0)
	buf.r.fill(1.0)
	AKAutomation.apply_gain(buf, c[0], PackedFloat64Array([-20.0, 0.0, 0.0]))
	for i in [0, 50, 99, 100, 299]:
		var want := pow(10.0, AKAutomation.value_at(c[0], PackedFloat64Array([-20.0, 0.0, 0.0]), i) / 20.0)
		if absf(buf.l[i] - want) > 1e-6:
			return "level curve at sample %d: %s, not %s" % [i, buf.l[i], want]
	var pb := AKBuffer.new(200, 100)
	pb.l.fill(1.0)
	pb.r.fill(1.0)
	AKAutomation.apply_pan(pb, PackedInt64Array([0, 100]), PackedFloat64Array([-1.0, 1.0]))
	if absf(pb.r[0]) > 1e-6 or absf(pb.l[0] - 1.0) > 1e-6 or absf(pb.l[199]) > 1e-6 or absf(pb.r[150] - 1.0) > 1e-6 or absf(pb.l[75] - 0.5) > 1e-6:
		return "pan curve: left %s %s %s, right %s %s" % [pb.l[0], pb.l[75], pb.l[199], pb.r[0], pb.r[150]]
	# An effect is set where it starts, on a grid while a setting moves, and at each point.
	var lane := {kind = "fx", index = 0, key = "cutoff_hz", points = [[0.0, 200.0], [0.1, 3200.0], [0.2, 3200.0]]}
	var evs := AKAutomation.fx_events([FILTER], [lane], SR)
	var frames: PackedInt64Array = evs.frames
	if frames[0] != 0 or frames[1] != AKAutomation.STEP or frames[frames.size() - 1] != 4800 or frames.size() != 4800 / AKAutomation.STEP + 2:
		return "effect changes at %s ... %s (%d of them)" % [frames[0], frames[frames.size() - 1], frames.size()]
	# Half way in time is half way in ratio for a frequency: two octaves up from 200.
	if absf(AKAutomation.lane_value(lane, 0.05) - 800.0) > 0.5 or absf(float(evs.compiled[0].cutoff_hz) - 200.0) > 0.01:
		return "a frequency moves evenly in ratio: %s at half way" % AKAutomation.lane_value(lane, 0.05)
	# The same changes without the native core (the reference) give the same sound.
	var n := 6000
	var l := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in n:
		l.append(rng.randf_range(-0.5, 0.5))
	var with_native := AKStreamFx.process_events([FILTER], l, l, SR, evs)
	var was := AKDsp.native_enabled
	AKDsp.native_enabled = false
	var without := AKStreamFx.process_events([FILTER], l, l, SR, evs)
	AKDsp.native_enabled = was
	var a := AKBuffer.new(0, SR)
	a.l = with_native[0]
	a.r = with_native[1]
	var b := AKBuffer.new(0, SR)
	b.l = without[0]
	b.r = without[1]
	var snr := _snr(a, b, 0.0, float(n) / SR)
	print("        an automated filter, native against the reference: SNR %.1f dB" % snr)
	if AKDsp.nat() and snr < 90.0:
		return "native and reference effect changes differ: SNR %.1f dB" % snr
	var plain := AKStreamFx.process([FILTER], l, l, SR)
	if plain[0] == with_native[0]:
		return "the changes did nothing to the sound"
	return ""


func test_lanes_compile_into_the_song() -> String:
	var a := _arr(_loops(), LANES)
	if a.automation_target("pad.pan") != {kind = "pan", track = "pad"} or a.automation_target("pad.send") != {kind = "send", track = "pad"}:
		return "pan and send targets"
	if a.automation_target("pad.fx1.cutoff_hz") != {kind = "fx", track = "pad", index = 0, key = "cutoff_hz"} or not a.automation_target("nobody.pan").is_empty():
		return "an effect target, and one that names nothing"
	var targets := a.automation_targets()
	var names := targets.map(func(t: Dictionary) -> String: return t.target)
	for want in ["drums.gain_db", "drums.pan", "drums.send", "pad.fx1.cutoff_hz", "pad.fx1.q"]:
		if not names.has(want):
			return "the menu lacks %s: %s" % [want, names]
	var cut: Dictionary = targets[names.find("pad.fx1.cutoff_hz")]
	if not bool(cut.ratio) or float(cut.value) != 2000.0 or float(cut.min) <= 0.0:
		return "a frequency target: %s" % [cut]
	var s := a.to_song("timeline")
	if s.group_automation.size() != 4:
		return "lanes in the song: %s" % [s.group_automation]
	var by := s.automation_by_group()
	# Bars become seconds (120 bpm: a bar is 2 s), and a lane takes the track's own setting's place.
	if by["drums"].gain.points != [[0.0, -30.0], [4.0, 0.0], [6.0, -6.0]]:
		return "the level lane in seconds: %s" % [by["drums"].gain.points]
	if float(s.mix_of("drums").gain_db) != 0.0 or float(s.mix_of("pad").pan) != 0.0 or float(s.mix_of("pad").send) != 1.0 or float(s.mix_of("pad").gain_db) != -6.0:
		return "a lane takes the fader's, the pan's and the send's place: %s" % [s.group_mix]
	if by["pad"].fx.size() != 1 or int(by["pad"].fx[0].index) != 0 or String(by["pad"].fx[0].key) != "cutoff_hz":
		return "the effect lane: %s" % [by["pad"].get("fx")]
	# The scenes are a game's to drive: lanes belong to the timeline.
	var sc := a.to_song("scenes")
	if not sc.group_automation.is_empty() or float(sc.mix_of("drums").gain_db) != -3.0:
		return "the scenes play the tracks' own settings: %s %s" % [sc.group_automation, sc.group_mix]
	# A lane changes the song's hash; one that names nothing does not break it.
	var plain := _arr(_loops())
	var odd := _arr(_loops(), [{target = "nobody.gain_db", points = [[0.0, 0.0]]}])
	if plain.key() == a.key() or not odd.to_song("timeline").group_automation.is_empty():
		return "keys and lanes that name nothing"
	return ""


func test_a_bake_hears_each_lane() -> String:
	var p := _loops()
	var plain: AKBuffer = _arr(p).to_song("timeline").render(false, false).mix
	# Level: the drums fade in from -30 dB over two bars.
	var a := _arr(p, [{target = "drums.gain_db", points = [[0.0, -30.0], [2.0, 0.0]]}])
	a.tracks[1]["mute"] = true
	var fade: AKBuffer = a.to_song("timeline").render(false, false).mix
	var early := _db(_rms(fade.l, 0.0, 0.5))
	var late := _db(_rms(fade.l, 4.0, 4.5))
	if late - early < 18.0:
		return "a level lane fading in: %.1f dB early, %.1f dB late" % [early, late]
	# Pan: the pad goes from the left to the right.
	var b := _arr(p, [{target = "pad.pan", points = [[0.0, -1.0], [4.0, 1.0]]}])
	b.tracks[0]["mute"] = true
	b.tracks[1].erase("send")
	var pan: AKBuffer = b.to_song("timeline").render(false, false).mix
	var first := _db(_rms(pan.l, 0.2, 1.0)) - _db(_rms(pan.r, 0.2, 1.0))
	var last := _db(_rms(pan.l, 7.0, 7.8)) - _db(_rms(pan.r, 7.0, 7.8))
	if first < 12.0 or last > -12.0:
		return "a pan lane left to right: left over right %.1f dB at first, %.1f dB at last" % [first, last]
	# Send: no reverb until the lane opens it.
	var c := _arr(p, [{target = "pad.send", points = [[0.0, 0.0], [2.0, 0.0], [2.5, 1.0]]}])
	c.tracks[0]["mute"] = true
	var dry := _arr(p)
	dry.tracks[0]["mute"] = true
	dry.tracks[1]["send"] = 0.0
	var send: AKBuffer = c.to_song("timeline").render(false, false).mix
	var none: AKBuffer = dry.to_song("timeline").render(false, false).mix
	if _snr(send, none, 0.0, 3.9) < 90.0 or _snr(send, none, 5.5, 7.5) > 40.0:
		return "a send lane: dry until it opens (SNR %.1f dB against no send), then not (%.1f dB)" % [_snr(send, none, 0.0, 3.9), _snr(send, none, 5.5, 7.5)]
	# An effect setting: the low-pass opens, so the top comes up.
	var d := _arr(p, [{target = "pad.fx1.cutoff_hz", points = [[0.0, 200.0], [4.0, 12000.0]]}])
	d.tracks[0]["mute"] = true
	var sweep: AKBuffer = d.to_song("timeline").render(false, false).mix
	# Held against the filter fixed at each end: the sweep starts as the closed
	# one sounds and ends as the open one does.
	var ends := []
	for hz in [200.0, 12000.0]:
		var e := _arr(p)
		e.tracks[0]["mute"] = true
		e.tracks[1]["fx"] = [FILTER.merged({cutoff_hz = hz}, true)]
		ends.append(e.to_song("timeline").render(false, false).mix)
	var closed := _db(_rms(sweep.l, 0.05, 0.3)) - _db(_rms((ends[0] as AKBuffer).l, 0.05, 0.3))
	var open := _db(_rms(sweep.l, 7.6, 7.9)) - _db(_rms((ends[1] as AKBuffer).l, 7.6, 7.9))
	var apart := _db(_rms((ends[1] as AKBuffer).l, 7.6, 7.9)) - _db(_rms((ends[0] as AKBuffer).l, 7.6, 7.9))
	if absf(closed) > 1.5 or absf(open) > 1.5 or apart < 3.0:
		return "a filter lane opening: %.1f dB from the closed filter at first, %.1f dB from the open one at last (they are %.1f dB apart)" % [closed, open, apart]
	if plain.frames() == 0:
		return "nothing baked"
	return ""


func test_live_matches_the_bake() -> String:
	if not AKLive.available():
		print("        (native core not built: skipped)")
		return ""
	var a := _arr(_loops(), LANES)
	var song := a.to_song("timeline")
	var baked: AKBuffer = song.render().mix
	var secs := 8.0
	var live := _live(song)
	live.song_play(song, &"song")
	var seq := live.render_playing(roundi(secs * SR))
	var whole := _live(song, false).render_offline(roundi(secs * SR))
	var s1 := _snr(seq, baked, 0.0, secs)
	var s2 := _snr(whole, baked, 0.0, secs)
	# Without the lanes the bake is another sound: the match is the lanes'.
	var other: AKBuffer = _arr(_loops()).to_song("timeline").render().mix
	var apart := _snr(seq, other, 0.0, secs)
	print("        level, pan, send and filter lanes: live vs bake SNR %.1f dB sequenced, %.1f dB scheduled whole (against a bake without lanes: %.1f dB)" % [s1, s2, apart])
	if s1 < 90.0 or s2 < 90.0:
		return "live vs bake with automation: %.1f dB sequenced, %.1f dB scheduled whole" % [s1, s2]
	if apart > 30.0:
		return "the lanes change nothing: %.1f dB against a bake without them" % apart
	return ""


func test_part_way_in_and_round_a_loop() -> String:
	if not AKLive.available():
		print("        (native core not built: skipped)")
		return ""
	# Lanes with no memory (level and pan on dry tracks), so a start part-way
	# in can be held against the bake from there.
	var p := _loops()
	var a := _arr(p, [{target = "drums.gain_db", points = [[0.0, -24.0], [4.0, 0.0]]}, {target = "pad.pan", points = [[0.0, -0.9], [4.0, 0.9]]}])
	a.tracks = [{name = "drums", send = 0.0}, {name = "pad", gain_db = -6.0, send = 0.0}]
	a.markers = [{name = "one", bar = 0.0}, {name = "two", bar = 2.0}]
	a.master_fx = []
	var song := a.to_song("timeline")
	var baked: AKBuffer = song.render(false, false).mix
	var live := _live(song)
	live.song_play(song, &"song", "two")
	var from_two := live.render_playing(roundi(4.0 * SR))
	# Live time 0 is the bake's 4 s (bar 2); skip the first half second, where
	# the bake still has the tails of bar 2's last notes.
	var s1 := _snr(from_two, baked, 0.6, 3.9, 4.6)
	# Looping "two": every pass has the lanes as bars 2 and 3 have them.
	var loop := _live(song)
	loop.song_play(song, &"loop", "two")
	var passes := loop.render_playing(roundi(12.0 * SR))
	var second := AKBuffer.new(0, SR)
	second.l = passes.l.slice(4 * SR, 8 * SR)
	second.r = passes.r.slice(4 * SR, 8 * SR)
	var third := AKBuffer.new(0, SR)
	third.l = passes.l.slice(8 * SR, 12 * SR)
	third.r = passes.r.slice(8 * SR, 12 * SR)
	var s2 := _snr(third, second, 0.0, 4.0)
	var s3 := _snr(second, baked, 0.6, 3.9, 4.6)
	print("        from bar 3: live vs bake SNR %.1f dB; looped: a pass vs the one before %.1f dB, vs the bake %.1f dB" % [s1, s2, s3])
	if s1 < 90.0:
		return "starting part-way in: live vs bake SNR %.1f dB" % s1
	if s2 < 90.0 or s3 < 90.0:
		return "round a loop: pass against pass %.1f dB, against the bake %.1f dB" % [s2, s3]
	return ""


func test_mixer_moves_reach_sounding_notes() -> String:
	if not AKLive.available():
		print("        (native core not built: skipped)")
		return ""
	var p := _loops()
	var a := AKArrangement.new()
	a.tempo = AKTempoMap.make(120.0)
	a.tracks = [{name = "drone"}]
	a.scenes = [{name = "a", bars = 4.0, clips = {"drone": p.drone}}]
	a.master_fx = []
	var lab := _lab(a)
	lab._views.current_tab = 2
	lab.play_scene(0)
	if lab.live.stream.has_method(&"set_bus_mix") == false:
		lab.stop()
		lab.queue_free()
		print("        (this native core has no bus mix: skipped)")
		return ""
	# One note, four bars long, is sounding from here on: nothing new starts.
	var before := lab.live.render_playing(roundi(1.0 * SR))
	var notes: int = lab.live.stream.hit_count()
	lab.mixer.set_track(0, "gain_db", -20.0, true)
	lab.live.render_playing(roundi(0.5 * SR))   # the fader's short glide
	var quiet := lab.live.render_playing(roundi(1.0 * SR))
	var drop := _db(_rms(quiet.l, 0.0, 1.0)) - _db(_rms(before.l, 0.5, 1.0))
	lab.mixer.set_track(0, "pan", 1.0, true)
	lab.live.render_playing(roundi(0.5 * SR))
	var right := lab.live.render_playing(roundi(1.0 * SR))
	var left_db := _db(_rms(right.l, 0.0, 1.0)) - _db(_rms(right.r, 0.0, 1.0))
	var same_note: bool = lab.live.stream.hit_count() == notes
	lab.stop()
	lab.queue_free()
	print("        under one sounding note: the fader to -20 dB moved it %.1f dB; pan right left the left side %.1f dB under the right" % [drop, left_db])
	if not same_note:
		return "a new note started: the test needs one note sounding throughout"
	if absf(drop + 20.0) > 1.5:
		return "the fader under a sounding note: %.1f dB, not -20" % drop
	if left_db > -40.0:
		return "pan under a sounding note: left %.1f dB under right" % left_db
	return ""


func test_a_tracks_instrument_plays_its_loops() -> String:
	var p := _loops()
	var a := _arr(p)
	var own := a.to_song("timeline")
	var kit_path := "res://addons/audio_kit/library/kits/boom.tres"
	a.tracks[0]["instrument"] = kit_path
	var boom: AKKit = load(kit_path)
	var s := a.to_song("timeline")
	var kicks := s.events().filter(func(e: Dictionary) -> bool: return String(e.lane).begins_with("drums."))
	var own_kicks := own.events().filter(func(e: Dictionary) -> bool: return String(e.lane).begins_with("drums."))
	if kicks.is_empty() or kicks.size() != own_kicks.size():
		return "the same notes: %d against %d" % [kicks.size(), own_kicks.size()]
	var recipes := {}
	for i in boom.pieces.size():
		recipes[boom.piece_recipe(i)] = true
	if not kicks.all(func(e: Dictionary) -> bool: return recipes.has(e.recipe)):
		return "the track's kit plays every drum note"
	if own.key() == s.key() or (load(p.beat) as AKLoop).instrument != AKLibrary.kit("punch"):
		return "the song changed and the loop did not"
	# The scenes too; and an instrument of another kind is left alone.
	var sc := a.to_song("scenes").events().filter(func(e: Dictionary) -> bool: return String(e.lane).begins_with("drums."))
	if not sc.all(func(e: Dictionary) -> bool: return recipes.has(e.recipe)):
		return "the scenes play the track's kit too"
	var wrong := _arr(p)
	wrong.tracks[0]["instrument"] = "res://addons/audio_kit/patches/saw_lead.tres"
	if wrong.to_song("timeline").key() != _arr(p).to_song("timeline").key():
		return "a patch on a drum track should change nothing"
	# A patch on the pad's track plays the pad's notes.
	var synth := _arr(p)
	synth.tracks[1]["instrument"] = "res://addons/audio_kit/patches/pluck.tres"
	var pad := synth.to_song("timeline").events().filter(func(e: Dictionary) -> bool: return String(e.lane) == "pad")
	if pad.is_empty() or synth.to_song("timeline").key() == _arr(p).to_song("timeline").key():
		return "a patch on a synth track"
	return ""


func test_the_sequencer_page_draws_lanes() -> String:
	var p := _loops()
	var lab := _lab(_arr(p))
	lab._views.current_tab = 1
	var tv := lab.timeline_view
	var fail := ""
	# The menu lists what can move; picking one shows the lane under the tracks.
	if not lab._lane_targets.has("pad.fx1.cutoff_hz") or lab._lane_targets[0] != "":
		fail = "the lane menu: %s" % [lab._lane_targets]
	lab.show_lane("drums.gain_db")
	var r := tv.lane_rect()
	if fail == "" and (r.size.y <= 0.0 or r.position.y < tv.track_y(1) + AKTimelineView.TRACK_H):
		fail = "the lane's place: %s" % r
	# A click adds a point where it lands; dragging one moves it; right-click removes it.
	if fail == "":
		var at := Vector2(tv.bar_to_x(2.0), tv.value_to_y(-12.0))
		tv._press(at, false)
		tv._release(at)
		var pts: Array = lab.arrangement.automation[0].points if lab.arrangement.automation.size() == 1 else []
		if pts.size() != 1 or float(pts[0][0]) != 2.0 or absf(float(pts[0][1]) + 12.0) > 0.6:
			fail = "a click adds a point: %s" % [lab.arrangement.automation]
	if fail == "":
		var from := Vector2(tv.bar_to_x(2.0), tv.value_to_y(float(lab.arrangement.automation[0].points[0][1])))
		var to := Vector2(tv.bar_to_x(3.0), tv.value_to_y(0.0))
		tv._press(from, false)
		tv._motion(to)
		tv._release(to)
		var pts2: Array = lab.arrangement.automation[0].points
		if pts2.size() != 1 or float(pts2[0][0]) != 3.0 or absf(float(pts2[0][1])) > 0.6:
			fail = "dragging a point: %s" % [pts2]
	if fail == "":
		lab.set_lane_point("drums.gain_db", 0.0, -30.0)
		lab.set_lane_point("drums.gain_db", 0.0, -24.0)
		var pts3: Array = lab.arrangement.automation[0].points
		if pts3.size() != 2 or pts3[0] != [0.0, -24.0]:
			fail = "points in bar order, one to a bar: %s" % [pts3]
	if fail == "":
		tv._right(Vector2(tv.bar_to_x(3.0), tv.value_to_y(float(lab.arrangement.automation[0].points[1][1]))))
		if lab.arrangement.automation[0].points.size() != 1:
			fail = "right-click removes a point: %s" % [lab.arrangement.automation[0].points]
	# The mixer shows the fader's number, and marks a level that has a lane.
	if fail == "":
		var num := lab.mixer.find_child("level_db", true, false) as Label
		if num == null or not num.text.begins_with("-3.0 dB") or not num.text.ends_with("lane"):
			fail = "the fader's number: %s" % (num.text if num else "none")
	# A lane follows its track's name, and goes with the track.
	if fail == "":
		lab.rename_track(0, "kit")
		if String(lab.arrangement.automation[0].target) != "kit.gain_db" or tv.lane_target != "kit.gain_db":
			fail = "a renamed track's lane: %s, showing %s" % [lab.arrangement.automation[0].target, tv.lane_target]
	if fail == "":
		lab.undo_last()
		lab.show_lane("drums.gain_db")
		lab.clear_lane("drums.gain_db")
		if not lab.arrangement.automation.is_empty():
			fail = "clear lane: %s" % [lab.arrangement.automation]
		lab.undo_last()
		if lab.arrangement.automation.size() != 1:
			fail = "undo brings the lane back"
	# A track's instrument from the page, and the timeline plays the lane live as it bakes.
	if fail == "":
		lab.set_track_instrument(0, "res://addons/audio_kit/library/kits/boom.tres")
		if String(lab.arrangement.tracks[0].get("instrument", "")) != "res://addons/audio_kit/library/kits/boom.tres" or lab.track_instrument("drums") != load("res://addons/audio_kit/library/kits/boom.tres"):
			fail = "the track's instrument: %s" % [lab.arrangement.tracks[0]]
		lab.set_track_instrument(0, "")
		if lab.arrangement.tracks[0].has("instrument"):
			fail = "taking the instrument away"
	if fail == "" and AKLive.available():
		lab.set_lane_point("drums.gain_db", 2.0, 0.0)
		lab.play_timeline(0.0)
		var live := lab.live.render_playing(roundi(8.0 * SR))
		lab.stop()
		var baked: AKBuffer = lab.arrangement.to_song("timeline").render().mix
		var snr := _snr(live, baked, 0.0, 8.0)
		print("        a lane drawn on the page: timeline live vs baked SNR %.1f dB" % snr)
		if snr < 90.0:
			fail = "the page's timeline with a lane: live vs baked SNR %.1f dB" % snr
	lab.queue_free()
	return fail
