# SPDX-License-Identifier: Apache-2.0
# Sequencer v2, phase 3: game parameters. An arrangement's parameters move a
# track's level and its inserts' settings, and choose scenes: a bake is the
# song at the parameters' values; live playback at a value matches that bake,
# whether the value was there from the start or set by the game; a sweep
# retunes the insert in place (no restart) and ends where the bake at the new
# value is; a parameter crossing into another scene's range switches through
# the transitions; and the Sequencer page edits parameters and rehearses them.
extends RefCounted

const OUT := "user://test_parameters/"
const SR := 48000


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _loops() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(OUT + "loops/")
	var out := {}
	var kit := AKLibrary.kit("punch")
	var beat := AKLoop.new()
	beat.kind = "percussive"
	beat.instrument = kit
	beat.notes = [[0, 24, 0, 1.0], [192, 24, 0, 1.0], [96, 24, 1, 0.9], [288, 24, 1, 0.9]]
	for t in range(0, 384, 48):
		beat.notes.append([t, 24, 3, 0.7])
	var fill := AKLoop.new()
	fill.kind = "percussive"
	fill.instrument = kit
	for t in range(0, 384, 24):
		fill.notes.append([t, 24, 1, 0.8])
	# A bright, sustained part, so a low-pass on it is easy to hear and measure.
	var pad := AKLoop.new()
	pad.kind = "synth"
	pad.instrument = load("res://addons/audio_kit/patches/saw_lead.tres")
	pad.notes = [[0, 372, 57, 0.8], [0, 372, 64, 0.8]]
	for pair in [["beat", beat], ["fill", fill], ["pad", pad]]:
		var l: AKLoop = pair[1]
		l.resource_name = pair[0]
		var path := OUT + "loops/%s.tres" % pair[0]
		ResourceSaver.save(l, path)
		out[pair[0]] = path
	return out


## 120 bpm. Scene a: beat and pad; b: pad alone. The pad's track has a
## low-pass that "speed" opens, and "speed" also fades the drums in.
func _arr(p: Dictionary) -> AKArrangement:
	var a := AKArrangement.new()
	a.tempo = AKTempoMap.make(120.0)
	a.tracks = [{name = "drums"}, {name = "pad", gain_db = -6.0, fx = [{type = "filter", mode = "lowpass", cutoff_hz = 1000.0, q = 0.707, slope_db = 12.0}]}]
	a.scenes = [{name = "a", bars = 0.0, clips = {"drums": p.beat, "pad": p.pad}}, {name = "b", bars = 0.0, clips = {"pad": p.pad}}]
	a.master_fx = [{type = &"dcblock"}, {type = &"limit", ceiling_db = -1.0}]
	a.parameters = [{name = "speed", min = 0.0, max = 1.0, default = 0.0,
		links = [{target = "pad.fx1.cutoff_hz", at_min = 300.0, at_max = 9600.0}, {target = "drums.gain_db", at_min = -18.0, at_max = 0.0}]}]
	return a


func _lab(a: AKArrangement) -> AKSequencerLab:
	var lab := AKSequencerLab.new()
	lab.audio_output = false
	_tree().root.add_child(lab)
	lab.set_save_dir(OUT)
	lab.open_arrangement(a)
	return lab


func _snr(a: AKBuffer, ref: AKBuffer, from_s: float, to_s: float) -> float:
	var se := 0.0
	var ss := 0.0
	for i in range(roundi(from_s * SR), mini(roundi(to_s * SR), mini(a.frames(), ref.frames()))):
		var el := a.l[i] - ref.l[i]
		var er := a.r[i] - ref.r[i]
		se += el * el + er * er
		ss += ref.l[i] * ref.l[i] + ref.r[i] * ref.r[i]
	return 10.0 * log(ss / maxf(se, 1e-30)) / log(10.0)


func _rms(buf: AKBuffer, from_s: float, to_s: float) -> float:
	var ss := 0.0
	var a := roundi(from_s * SR)
	var b := mini(roundi(to_s * SR), buf.frames())
	for i in range(a, b):
		ss += buf.l[i] * buf.l[i]
	return sqrt(ss / maxi(1, b - a))


## A bake of scene a, repeated, with the parameters at `values`.
func _bake(a: AKArrangement, values: Dictionary, passes := 4) -> AKBuffer:
	var b := a.duplicate(true) as AKArrangement
	b.parameter_values = values
	AKArrangement.clear_cache()
	var s := b.to_song("scenes")
	var ref := AKSong.new()
	ref.tempo = b.tempo
	ref.mix = s.mix
	ref.group_mix = s.group_mix
	ref.lane_groups = s.lane_groups
	ref.group_fx = s.group_fx
	ref.reverb = b.reverb
	ref.master_fx = b.master_fx
	var secs: Array[Dictionary] = []
	for i in passes:
		secs.append(s.sections[0])
	ref.sections = secs
	return ref.render().mix


func test_links_and_what_a_bake_hears() -> String:
	var a := _arr(_loops())
	if a.link_target("pad.fx1.cutoff_hz") != {kind = "fx", track = "pad", index = 0, key = "cutoff_hz"}:
		return "an effect setting's target: %s" % [a.link_target("pad.fx1.cutoff_hz")]
	if a.link_target("drums.gain_db") != {kind = "gain", track = "drums"} or not a.link_target("nobody.gain_db").is_empty() or not a.link_target("pad.fx2.cutoff_hz").is_empty():
		return "level targets, and targets that name nothing"
	var targets := a.link_targets().map(func(t: Dictionary) -> String: return t.target)
	if not targets.has("pad.fx1.cutoff_hz") or not targets.has("drums.gain_db") or not targets.has("pad.gain_db"):
		return "the menu's targets: %s" % [targets]
	var s := a.to_song("scenes")
	if s.parameters.size() != 1 or (s.parameters[0].links as Array).size() != 2:
		return "the song carries the parameter and its links"
	# At speed 0: cutoff 300, drums -18 dB. Half way: cutoff sqrt(300 * 9600), -9 dB.
	if absf(float(s.group_fx["pad"][0].cutoff_hz) - 300.0) > 0.01 or absf(float(s.mix["drums.kick"].gain_db) + 18.0) > 0.01:
		return "the default value is in the song: cutoff %s, kick %s dB" % [s.group_fx["pad"][0].cutoff_hz, s.mix["drums.kick"].gain_db]
	a.parameter_values = {"speed": 0.5}
	AKArrangement.clear_cache()
	s = a.to_song("scenes")
	if absf(float(s.group_fx["pad"][0].cutoff_hz) - sqrt(300.0 * 9600.0)) > 0.5 or absf(float(s.mix["drums.kick"].gain_db) + 9.0) > 0.01:
		return "half way: cutoff %s (evenly in ratio), kick %s dB" % [s.group_fx["pad"][0].cutoff_hz, s.mix["drums.kick"].gain_db]
	# The pad is brighter and the drums louder at speed 1.
	var slow := _bake(a, {"speed": 0.0}, 1)
	var fast := _bake(a, {"speed": 1.0}, 1)
	if _rms(fast, 0.0, 2.0) < 1.5 * _rms(slow, 0.0, 2.0):
		return "a bake at speed 1 is louder and brighter than at 0: %f against %f" % [_rms(fast, 0.0, 2.0), _rms(slow, 0.0, 2.0)]
	return ""


func test_live_at_a_value_matches_the_bake() -> String:
	if not AKLive.available():
		return ""
	var p := _loops()
	# The value in the arrangement, there from the start.
	var a := _arr(p)
	a.parameter_values = {"speed": 0.3}
	var lab := _lab(a)
	lab.play_scene("a")
	var live := lab.live.render_playing(roundi(6.0 * SR))
	lab.stop()
	lab.queue_free()
	var snr := _snr(live, _bake(a, {"speed": 0.3}), 0.0, 6.0)
	# The value set by the game before the music starts, on an arrangement at its default.
	var b := _arr(p)
	var pl := AKLivePlayer.new()
	pl.audio_output = false
	_tree().root.add_child(pl)
	pl.arrangement = b
	pl.set_parameter("speed", 0.7, 0.0)
	pl.play_scene("a")
	var live2 := pl.live.render_playing(roundi(6.0 * SR))
	pl.queue_free()
	var snr2 := _snr(live2, _bake(b, {"speed": 0.7}), 0.0, 6.0)
	print("        parameter at a fixed value: live vs bake SNR %.1f dB (from the arrangement), %.1f dB (set by the game)" % [snr, snr2])
	if snr < 90.0 or snr2 < 90.0:
		return "live vs bake at a value: %.1f dB and %.1f dB" % [snr, snr2]
	return ""


func test_a_sweep_retunes_in_place_and_arrives() -> String:
	if not AKLive.available():
		return ""
	var a := _arr(_loops())
	var lab := _lab(a)
	lab.play_scene("a")
	var out := AKBuffer.new(0, SR)
	var first := lab.live.render_playing(roundi(1.0 * SR))
	first.mix_into(out, 0)
	lab.live.set_parameter("speed", 1.0, 1.0)
	var mid := lab.live.get_parameter("speed")
	var rest := lab.live.render_playing(roundi(7.0 * SR))
	rest.mix_into(out, first.frames())
	var retunes := lab.live.parameter_retunes
	var restarts := lab.live.parameter_restarts
	var arrived := lab.live.get_parameter("speed")
	lab.stop()
	lab.queue_free()
	if mid != 0.0 or arrived != 1.0:
		return "the value glides: %s at once, %s at the end" % [mid, arrived]
	if retunes < 10 or restarts != 0:
		return "the filter is retuned as it runs, never restarted: %d retunes, %d restarts" % [retunes, restarts]
	# Before the sweep it is the bake at 0; well after it, the bake at 1.
	var before := _snr(out, _bake(a, {"speed": 0.0}), 0.0, 0.95)
	var after := _snr(out, _bake(a, {"speed": 1.0}), 4.0, 8.0)
	# In between, the level rises steadily: no dropout where the chain would restart.
	var lo := INF
	for k in 10:
		lo = minf(lo, _rms(out, 1.0 + k * 0.1, 1.1 + k * 0.1))
	print("        parameter sweep: before %.1f dB, after %.1f dB against the bakes; %d retunes" % [before, after, retunes])
	if before < 90.0 or after < 60.0:
		return "the sweep starts and ends on the bakes: %.1f dB before, %.1f dB after" % [before, after]
	if lo < 0.5 * _rms(out, 0.0, 0.95):
		return "no dropout during the sweep: quietest tenth %f against %f before it" % [lo, _rms(out, 0.0, 0.95)]
	return ""


func test_a_parameter_chooses_scenes_through_the_transitions() -> String:
	if not AKLive.available():
		return ""
	var p := _loops()
	var a := _arr(p)
	a.parameters[0]["scenes"] = [{above = 0.0, scene = "a"}, {above = 0.5, scene = "b"}]
	a.transitions = [{from = "a", to = "b", fill = {"drums": p.fill}}]
	if AKSong.scene_at(a.parameters[0], 0.2) != "a" or AKSong.scene_at(a.parameters[0], 0.5) != "b":
		return "the scene for a value"
	var pl := AKLivePlayer.new()
	pl.audio_output = false
	_tree().root.add_child(pl)
	pl.arrangement = a
	pl.play_scene("a")
	var landed := []
	pl.live.section_started.connect(func(sec: String, frame: int) -> void: landed.append([sec, frame - pl.live._seq_origin]))
	pl.live.render_playing(roundi(0.5 * SR))
	pl.set_parameter("speed", 0.4, 0.0)   # still a's range: nothing
	pl.live.render_playing(roundi(0.3 * SR))
	pl.set_parameter("speed", 0.9, 0.0)   # into b's: the fill, then b
	pl.live.render_playing(roundi(4.0 * SR))
	var scene_then := pl.current_scene
	pl.set_parameter("speed", 0.1, 0.0)   # back: no rule from b to a, so a on the next bar
	pl.live.render_playing(roundi(2.5 * SR))
	var scene_last := pl.current_scene
	pl.queue_free()
	var hits := landed.filter(func(x: Array) -> bool: return int(x[1]) > 0)
	if hits != [["a>b@1", 2 * SR], ["b", 4 * SR], ["a", 6 * SR]]:
		return "the parameter switches scenes on bar lines, through the bridge: %s" % [hits]
	if scene_then != "b" or scene_last != "a":
		return "the player's current_scene follows: %s then %s" % [scene_then, scene_last]
	return ""


func test_the_sequencer_page_edits_and_rehearses_parameters() -> String:
	var p := _loops()
	var a := _arr(p)
	a.parameters = []
	var lab := _lab(a)
	var err := ""
	var pi := lab.add_parameter()
	var box := lab._game_box.find_child("param_0", true, false)
	if pi != 0 or box == null:
		err = "a block for the new parameter"
	if err == "":
		(lab._game_box.find_child("param_0", true, false).find_child("name", true, false) as LineEdit).text_submitted.emit("speed")
		if String(lab.arrangement.parameters[0].name) != "speed":
			err = "the name box renames it"
	if err == "":
		# + Link, then pick the filter's cutoff and its two ends.
		lab.add_link(0)
		var row := lab._game_box.find_child("param_0", true, false).find_child("link_0", true, false)
		var menu := row.find_child("target", true, false) as OptionButton
		var want := -1
		var targets := lab.arrangement.link_targets()
		for i in targets.size():
			if String(targets[i].target) == "pad.fx1.cutoff_hz":
				want = i
		if want < 0:
			err = "the target menu offers the filter's cutoff"
		else:
			menu.select(want)
			menu.item_selected.emit(want)
			(lab._game_box.find_child("param_0", true, false).find_child("link_0", true, false).find_child("at_min", true, false) as SpinBox).value = 300.0
			(lab._game_box.find_child("param_0", true, false).find_child("link_0", true, false).find_child("at_max", true, false) as SpinBox).value = 9600.0
			var l: Dictionary = lab.arrangement.parameters[0].links[0]
			if String(l.target) != "pad.fx1.cutoff_hz" or float(l.at_min) != 300.0 or float(l.at_max) != 9600.0:
				err = "the link's controls: %s" % [l]
	if err == "":
		lab.add_scene_rule(0, 0.0, "a")
		lab.add_scene_rule(0, 0.5, "b")
		if (lab.arrangement.parameters[0].scenes as Array).size() != 2 or lab._game_box.find_child("param_0", true, false).find_child("scene_1", true, false) == null:
			err = "scene rules and their rows"
	if err == "" and AKLive.available():
		# Rehearse: the slider moves the playing music and sets what a bake uses.
		lab.play_scene("a")
		var landed := []
		lab.live.section_started.connect(func(sec: String, _f: int) -> void: landed.append(sec))
		lab.live.render_playing(roundi(0.5 * SR))
		var before := lab.live.parameter_retunes
		var slider := lab._game_box.find_child("param_0", true, false).find_child("value", true, false) as HSlider
		slider.value = 0.8
		lab.live.render_playing(roundi(3.0 * SR))
		if absf(lab.arrangement.parameter_value("speed") - 0.8) > 1e-6:
			err = "the slider sets the value a bake uses: %s" % lab.arrangement.parameter_value("speed")
		elif absf(lab.live.get_parameter("speed") - 0.8) > 1e-6 or lab.live.parameter_retunes <= before:
			err = "the music playing follows the slider: live value %s, %d retunes" % [lab.live.get_parameter("speed"), lab.live.parameter_retunes - before]
		elif not landed.has("b"):
			err = "crossing 0.5 switches to scene b: %s" % [landed]
		elif lab._game_box.find_child("param_0", true, false).find_child("value", true, false) != slider:
			err = "the slider isn't rebuilt while it's dragged"
		lab.stop()
	if err == "":
		lab.arrangement.resource_name = "parameter_test"
		var path := lab.save_arrangement()
		var back := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AKArrangement
		if back == null or back.parameters.size() != 1 or String(back.parameters[0].links[0].target) != "pad.fx1.cutoff_hz":
			err = "saved and loaded: %s" % [back.parameters if back else null]
	if err == "":
		lab.delete_parameter(0)
		if not lab.arrangement.parameters.is_empty() or lab.arrangement.parameter_values.has("speed"):
			err = "x deletes the parameter and its value"
	lab.stop()
	lab.queue_free()
	return err
