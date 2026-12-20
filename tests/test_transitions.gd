# SPDX-License-Identifier: Apache-2.0
# Sequencer v2, phase 2: transitions. Rules for moving between an
# arrangement's scenes: which rule applies, the bridge sections they compile
# to, and the live sequencer playing them: a switch asked for mid-bar leaves
# on the bar line, plays the rule's fill while the other tracks carry on in
# phase, and lands on the next scene to the sample, matching a bake of the
# same sequence; `leave` overrides what was asked; a switch asked during a
# bridge changes where it arrives; the stinger plays on arrival; without a
# rule nothing changes; and a rule's fill can be painted onto the timeline.
extends RefCounted

const OUT := "user://test_transitions/"
const SR := 48000


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _loops() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(OUT + "loops/")
	var out := {}
	var kit := AKLibrary.kit("punch")
	var beat_a := AKLoop.new()
	beat_a.kind = "percussive"
	beat_a.instrument = kit
	beat_a.notes = [[0, 24, 0, 1.0], [192, 24, 0, 1.0], [96, 24, 1, 0.9], [288, 24, 1, 0.9]]
	var beat_b: AKLoop = beat_a.duplicate(true)
	beat_b.instrument = kit
	for t in range(0, 384, 48):
		beat_b.notes.append([t, 24, 3, 0.7])
	var fill := AKLoop.new()
	fill.kind = "percussive"
	fill.instrument = kit
	for t in range(0, 384, 24):
		fill.notes.append([t, 24, 1, 0.5 + 0.5 * t / 384.0])
	# Two bars that differ, so the bar a bridge carries on from can be told.
	var bass := AKLoop.new()
	bass.kind = "synth"
	bass.instrument = load("res://addons/audio_kit/patches/wavetable_bass.tres")
	bass.bars = 2
	bass.notes = [[0, 84, 45, 0.9], [192, 84, 45, 0.8], [384, 84, 52, 0.9], [480, 84, 50, 0.8], [576, 84, 48, 0.8], [672, 84, 47, 0.8]]
	for pair in [["beat_a", beat_a], ["beat_b", beat_b], ["fill", fill], ["bass", bass]]:
		var l: AKLoop = pair[1]
		l.resource_name = pair[0]
		var path := OUT + "loops/%s.tres" % pair[0]
		ResourceSaver.save(l, path)
		out[pair[0]] = path
	return out


## 120 bpm (a bar is 2 s). Scene a: beat and the two-bar bass; b: another beat;
## c: the bass alone.
func _arr(p: Dictionary, rules: Array) -> AKArrangement:
	var a := AKArrangement.new()
	a.tempo = AKTempoMap.make(120.0)
	a.tracks = [{name = "drums"}, {name = "bass", gain_db = -3.0, pan = -0.2, send = 0.15}]
	a.scenes = [{name = "a", bars = 0.0, clips = {"drums": p.beat_a, "bass": p.bass}},
		{name = "b", bars = 0.0, clips = {"drums": p.beat_b}},
		{name = "c", bars = 0.0, clips = {"bass": p.bass}}]
	a.master_fx = [{type = &"dcblock"}, {type = &"limit", ceiling_db = -1.0}]
	var tr: Array[Dictionary] = []
	for r: Dictionary in rules:
		tr.append(r)
	a.transitions = tr
	return a


func _lab(a: AKArrangement) -> AKSequencerLab:
	var lab := AKSequencerLab.new()
	lab.audio_output = false
	_tree().root.add_child(lab)
	lab.set_save_dir(OUT)
	lab.open_arrangement(a)
	return lab


func _snr(a: AKBuffer, ref: AKBuffer, n: int) -> float:
	var se := 0.0
	var ss := 0.0
	for i in mini(n, mini(a.frames(), ref.frames())):
		var el := a.l[i] - ref.l[i]
		var er := a.r[i] - ref.r[i]
		se += el * el + er * er
		ss += ref.l[i] * ref.l[i] + ref.r[i] * ref.r[i]
	return 10.0 * log(ss / maxf(se, 1e-30)) / log(10.0)


## A song of `sections` with the scenes song's mix, to bake a reference.
func _ref(a: AKArrangement, sections: Array) -> AKSong:
	var s := a.to_song("scenes")
	var ref := AKSong.new()
	ref.tempo = a.tempo
	ref.mix = s.mix
	ref.group_mix = s.group_mix
	ref.lane_groups = s.lane_groups
	ref.group_fx = s.group_fx
	ref.reverb = a.reverb
	ref.master_fx = a.master_fx
	ref.stingers = s.stingers
	var secs: Array[Dictionary] = []
	for x: Dictionary in sections:
		secs.append(x)
	ref.sections = secs
	return ref


func _cut(section: Dictionary, bars: float, a: AKArrangement, scene: int) -> Dictionary:
	var one := a.duplicate(true) as AKArrangement
	one.transitions = []
	one.scenes[scene]["bars"] = bars
	AKArrangement.clear_cache()
	return one.to_song("scenes").sections[scene]


func test_which_rule_applies() -> String:
	var a := _arr(_loops(), [{from = "*", to = "*"}, {from = "a", to = "*"}, {from = "*", to = "b"}, {from = "a", to = "b"}])
	if a.transition_for("a", "b") != 3 or a.transition_for("c", "b") != 2 or a.transition_for("a", "c") != 1 or a.transition_for("c", "a") != 0:
		return "most specific rule: %d %d %d %d" % [a.transition_for("a", "b"), a.transition_for("c", "b"), a.transition_for("a", "c"), a.transition_for("c", "a")]
	a.transitions = [{from = "a", to = "b"}]
	if a.transition_for("b", "a") != -1:
		return "no rule the other way"
	return ""


func test_rules_compile_to_bridges() -> String:
	var p := _loops()
	var a := _arr(p, [{from = "a", to = "b", fill = {"drums": p.fill}}])
	var s := a.to_song("scenes")
	if s.sections.size() != 3:
		return "bridges aren't sections of the song: %d sections" % s.sections.size()
	if s.bridges.size() != 1 or String(s.bridges[0].from) != "a" or String(s.bridges[0].to) != "b":
		return "one bridge, a to b: %s" % [s.bridges.map(func(b: Dictionary) -> String: return "%s>%s" % [b.from, b.to])]
	var secs: Array = s.bridges[0].sections
	if secs.size() != 2 or String(secs[0].name) != "a>b@1" or String(secs[1].name) != "a>b@2" or float(secs[0].bars) != 1.0:
		return "a bridge section per bar of the two-bar scene left, a bar long: %s" % [secs.map(func(x: Dictionary) -> String: return "%s %s" % [x.name, x.bars])]
	if (secs[0].patterns as Array).size() != 2:
		return "the fill on drums, and the bass carrying on"
	if a.transition_bars(0) != 1.0:
		return "the bridge is as long as its fill"
	# keep = false: only the fill plays.
	a.transitions[0]["keep"] = false
	AKArrangement.clear_cache()
	if (a.to_song("scenes").bridges[0].sections[0].patterns as Array).size() != 1:
		return "keep = false leaves only the fill"
	# A rule with no fill has no bridge, but still sets when to leave.
	var b := _arr(p, [{from = "a", to = "b", leave = "section"}])
	var sb := b.to_song("scenes")
	if sb.bridges.size() != 1 or not (sb.bridges[0].sections as Array).is_empty() or String(sb.bridges[0].leave) != "section":
		return "a rule without a fill: no bridge sections, leave kept"
	# The timeline's song has none.
	if not a.to_song("timeline").bridges.is_empty():
		return "bridges are for scenes"
	return ""


func test_a_switch_plays_the_fill_and_lands_on_the_bar() -> String:
	if not AKLive.available():
		return ""
	var p := _loops()
	var a := _arr(p, [{from = "a", to = "b", fill = {"drums": p.fill}}])
	var lab := _lab(a)
	lab.play_scene("a")
	var landed := []
	lab.live.section_started.connect(func(sec: String, frame: int) -> void: landed.append([sec, frame]))
	# 1.3 bars in (in the second bar of a), ask for b on the next bar.
	var first := lab.live.render_playing(roundi(2.6 * SR))
	var origin := lab.live._seq_origin
	lab.play_scene("b")
	var rest := lab.live.render_playing(roundi(7.4 * SR))
	var got := AKBuffer.new(0, SR)
	first.mix_into(got, 0)
	rest.mix_into(got, first.frames())
	lab.stop()
	lab.queue_free()
	var seq := landed.map(func(x: Array) -> Array: return [x[0], int(x[1]) - origin])
	# The scene's two bars end at 4 s: the bridge for leaving after bar 2 of a
	# plays from there, and b lands a bar later.
	var want := [["a>b@1", 4 * SR], ["b", 6 * SR]]
	var hits := seq.filter(func(x: Array) -> bool: return x[0] != "a")
	if hits.slice(0, 2) != want:
		return "the bridge then b, on the bar lines: %s" % [seq]
	# Against a bake of a (two bars), the bridge, b.
	var s := a.to_song("scenes")
	var ref := _ref(a, [s.sections[0], s.bridges[0].sections[0], s.sections[1], s.sections[1]])
	var snr := _snr(got, ref.render().mix, roundi(10.0 * SR))
	print("        transition a to b with a fill: live vs a bake of (a, bridge, b) SNR %.1f dB" % snr)
	return "" if snr > 90.0 else "live vs bake: SNR %.1f dB" % snr


func test_the_bridge_carries_on_from_the_bar_left() -> String:
	if not AKLive.available():
		return ""
	var p := _loops()
	var a := _arr(p, [{from = "a", to = "b", fill = {"drums": p.fill}}])
	var lab := _lab(a)
	lab.play_scene("a")
	var landed := []
	lab.live.section_started.connect(func(sec: String, frame: int) -> void: landed.append([sec, frame]))
	# 0.4 bars in: leaving after bar 1, so the bass carries on with its bar 2.
	var first := lab.live.render_playing(roundi(0.8 * SR))
	var origin := lab.live._seq_origin
	lab.play_scene("b")
	var rest := lab.live.render_playing(roundi(7.2 * SR))
	var got := AKBuffer.new(0, SR)
	first.mix_into(got, 0)
	rest.mix_into(got, first.frames())
	lab.stop()
	lab.queue_free()
	var hits := landed.map(func(x: Array) -> Array: return [x[0], int(x[1]) - origin]).filter(func(x: Array) -> bool: return x[0] != "a")
	if hits.slice(0, 2) != [["a>b@2", 2 * SR], ["b", 4 * SR]]:
		return "leaving after bar 1: %s" % [hits]
	var s := a.to_song("scenes")
	var ref := _ref(a, [_cut(s.sections[0], 1.0, a, 0), s.bridges[0].sections[1], s.sections[1], s.sections[1]])
	var snr := _snr(got, ref.render().mix, roundi(8.0 * SR))
	# The wrong bar of the bass in the bridge would not match.
	var wrong := _ref(a, [_cut(s.sections[0], 1.0, a, 0), s.bridges[0].sections[0], s.sections[1], s.sections[1]])
	var wrong_snr := _snr(got, wrong.render().mix, roundi(8.0 * SR))
	print("        bridge in phase: live vs bake SNR %.1f dB (the other bar: %.1f dB)" % [snr, wrong_snr])
	if snr < 90.0 or wrong_snr > 40.0:
		return "the bass carries on in phase: SNR %.1f dB, against the other bar %.1f dB" % [snr, wrong_snr]
	return ""


func test_leave_overrides_and_the_stinger_plays() -> String:
	if not AKLive.available():
		return ""
	var p := _loops()
	var crash := AKLibrary.path_of("cymbals", "crash")
	if crash == "" or not ResourceLoader.exists(crash):
		return "no library crash to use as a stinger"
	var a := _arr(p, [{from = "a", to = "b", leave = "section", stinger = crash, stinger_gain_db = -6.0}])
	var s := a.to_song("scenes")
	if s.stingers.size() != 1 or String(s.stingers[0].from) != "a" or String(s.stingers[0].to) != "b":
		return "the rule's stinger is in the song: %s" % [s.stingers]
	var lab := _lab(a)
	lab.play_scene("a")
	var landed := []
	lab.live.section_started.connect(func(sec: String, frame: int) -> void: landed.append([sec, frame]))
	var first := lab.live.render_playing(roundi(0.6 * SR))
	var origin := lab.live._seq_origin
	lab.live.song_queue("b", &"beat")   # asked for the next beat: the rule says the scene's end
	var rest := lab.live.render_playing(roundi(7.4 * SR))
	var got := AKBuffer.new(0, SR)
	first.mix_into(got, 0)
	rest.mix_into(got, first.frames())
	lab.stop()
	lab.queue_free()
	var hits := landed.map(func(x: Array) -> Array: return [x[0], int(x[1]) - origin]).filter(func(x: Array) -> bool: return x[0] != "a")
	if hits.is_empty() or hits[0] != ["b", 4 * SR]:
		return "leave = section waits for the end of a (4 s): %s" % [hits]
	# With the stinger: a bake of a then b has it on b's first beat.
	var ref := _ref(a, [s.sections[0], s.sections[1], s.sections[1]])
	var snr := _snr(got, ref.render().mix, roundi(8.0 * SR))
	var bare := _ref(a, [s.sections[0], s.sections[1], s.sections[1]])
	bare.stingers = []
	var bare_snr := _snr(got, bare.render().mix, roundi(8.0 * SR))
	print("        leave at the scene's end with a stinger: live vs bake SNR %.1f dB (without the stinger: %.1f dB)" % [snr, bare_snr])
	if snr < 90.0 or bare_snr > 60.0:
		return "the stinger on arrival: SNR %.1f dB, without it %.1f dB" % [snr, bare_snr]
	return ""


func test_a_switch_during_a_bridge_and_without_a_rule() -> String:
	if not AKLive.available():
		return ""
	var p := _loops()
	var a := _arr(p, [{from = "a", to = "b", fill = {"drums": p.fill}}])
	var lab := _lab(a)
	lab.play_scene("a")
	var landed := []
	lab.live.section_started.connect(func(sec: String, frame: int) -> void: landed.append([sec, frame]))
	lab.live.render_playing(roundi(0.8 * SR))
	var origin := lab.live._seq_origin
	lab.play_scene("b")
	lab.live.render_playing(roundi(2.0 * SR))   # now 2.8 s: on the bridge (2 s to 4 s)
	lab.live.song_queue("c", &"bar")
	lab.live.render_playing(roundi(2.0 * SR))   # 4.8 s: on c
	# From c to a there's no rule: a plain switch on the next bar.
	lab.live.song_queue("a", &"bar")
	lab.live.render_playing(roundi(2.0 * SR))
	lab.stop()
	lab.queue_free()
	var hits := landed.map(func(x: Array) -> Array: return [x[0], int(x[1]) - origin]).filter(func(x: Array) -> bool: return int(x[1]) > 0)
	if hits != [["a>b@2", 2 * SR], ["c", 4 * SR], ["a", 6 * SR]]:
		return "the bridge arrives at c, then a plain switch to a: %s" % [hits]
	return ""


func test_the_live_player_follows_the_rules() -> String:
	if not AKLive.available():
		return ""
	var p := _loops()
	var a := _arr(p, [{from = "*", to = "b", fill = {"drums": p.fill}}])
	var pl := AKLivePlayer.new()
	pl.audio_output = false
	_tree().root.add_child(pl)
	pl.arrangement = a
	pl.play_scene("c")
	var landed := []
	pl.live.section_started.connect(func(sec: String, frame: int) -> void: landed.append(sec))
	pl.live.render_playing(roundi(0.5 * SR))
	pl.play_scene("b")
	pl.live.render_playing(roundi(5.0 * SR))
	pl.queue_free()
	# c is two bars long; half a second in, the switch leaves after its first bar.
	if not landed.has("c>b@2") or landed.find("b") != landed.find("c>b@2") + 1:
		return "a game's play_scene goes through the bridge: %s" % [landed]
	return ""


func test_painting_a_transition_onto_the_timeline() -> String:
	var p := _loops()
	var a := _arr(p, [{from = "a", to = "b", fill = {"drums": p.fill}}])
	a.timeline = [{track = "drums", loop = p.beat_a, bar = 0.0, bars = 4.0, offset_bars = 0.0},
		{track = "bass", loop = p.bass, bar = 0.0, bars = 4.0, offset_bars = 0.0},
		{track = "drums", loop = p.beat_b, bar = 4.0, bars = 4.0, offset_bars = 0.0}]
	var tl := a.painted_transition(0, 4.0)
	var fills := tl.filter(func(c: Dictionary) -> bool: return String(c.loop) == p.fill)
	if fills.size() != 1 or float(fills[0].bar) != 3.0 or float(fills[0].bars) != 1.0 or String(fills[0].track) != "drums":
		return "the fill over the bar before the change: %s" % [fills]
	var beat := tl.filter(func(c: Dictionary) -> bool: return String(c.loop) == p.beat_a)
	if beat.size() != 1 or float(beat[0].bars) != 3.0:
		return "the beat is trimmed to make room: %s" % [beat]
	var bass := tl.filter(func(c: Dictionary) -> bool: return String(c.track) == "bass")
	if bass.size() != 1 or float(bass[0].bars) != 4.0:
		return "other tracks are untouched"
	if a.timeline.size() != 3:
		return "painting gives a new timeline and leaves the arrangement's alone"
	return ""


func test_the_sequencer_page_edits_and_plays_transitions() -> String:
	var p := _loops()
	var a := _arr(p, [])
	a.timeline = [{track = "drums", loop = p.beat_a, bar = 0.0, bars = 4.0, offset_bars = 0.0}]
	var lab := _lab(a)
	var err := ""
	# + Transition, then its controls, as a person would.
	var ri := lab.add_transition()
	var row := lab._trans_box.find_child("rule_0", true, false)
	if ri != 0 or row == null:
		err = "a row for the new rule"
	if err == "":
		var from := lab._trans_box.find_child("rule_0", true, false).find_child("from", true, false) as OptionButton
		from.select(1)
		from.item_selected.emit(1)
		var to := lab._trans_box.find_child("rule_0", true, false).find_child("to", true, false) as OptionButton
		to.select(2)
		to.item_selected.emit(2)
		if String(lab.arrangement.transitions[0].from) != "a" or String(lab.arrangement.transitions[0].to) != "b":
			err = "from and to menus: %s" % [lab.arrangement.transitions[0]]
	if err == "":
		# Nothing picked: the fill button asks for a pick.
		(lab._trans_box.find_child("rule_0", true, false).find_child("fill_drums", true, false) as Button).pressed.emit()
		if not (lab.arrangement.transitions[0].get("fill", {}) as Dictionary).is_empty():
			err = "no fill without a pick"
		lab.pick_loop(p.fill)
		(lab._trans_box.find_child("rule_0", true, false).find_child("fill_drums", true, false) as Button).pressed.emit()
		if String(lab.arrangement.transitions[0].fill.get("drums", "")) != p.fill:
			err = "the picked loop becomes the drums' fill: %s" % [lab.arrangement.transitions[0]]
		elif not (lab._trans_box.find_child("rule_0", true, false).find_child("fill_drums", true, false) as Button).text.ends_with("fill"):
			err = "the button names the fill"
	if err == "":
		# A stinger must be a sound.
		(lab._trans_box.find_child("rule_0", true, false).find_child("stinger", true, false) as Button).pressed.emit()
		if lab.arrangement.transitions[0].has("stinger"):
			err = "a loop isn't a stinger"
		lab.pick_sound(AKLibrary.path_of("cymbals", "crash"))
		(lab._trans_box.find_child("rule_0", true, false).find_child("stinger", true, false) as Button).pressed.emit()
		if String(lab.arrangement.transitions[0].get("stinger", "")) == "":
			err = "the picked sound becomes the stinger"
	if err == "":
		lab._trans_paint.value = 5
		lab.paint_transition(0, lab._trans_paint.value)
		var fills := lab.arrangement.timeline.filter(func(c: Dictionary) -> bool: return String(c.loop) == p.fill)
		if fills.size() != 1 or float(fills[0].bar) != 3.0:
			err = "To timeline writes the fill before bar 5: %s" % [lab.arrangement.timeline]
		lab.undo_last()
		if lab.arrangement.timeline.size() != 1:
			err = "undo takes the painted fill back"
	if err == "" and AKLive.available():
		# The page's scene buttons play the rule.
		lab.play_scene("a")
		var landed := []
		lab.live.section_started.connect(func(sec: String, _f: int) -> void: landed.append(sec))
		lab.live.render_playing(roundi(0.5 * SR))
		lab.play_scene("b")
		lab.live.render_playing(roundi(4.0 * SR))
		if not landed.has("a>b@2") or not landed.has("b"):
			err = "launching b from a plays the bridge: %s" % [landed]
	if err == "":
		# Saved and loaded, the rule is still there.
		lab.arrangement.resource_name = "transition_test"
		var path := lab.save_arrangement()
		var back := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AKArrangement
		if back == null or back.transitions.size() != 1 or String(back.transitions[0].fill.get("drums", "")) != p.fill:
			err = "saved and loaded: %s" % [back.transitions if back else null]
	if err == "":
		lab.delete_transition(0)
		if not lab.arrangement.transitions.is_empty() or lab._trans_box.find_child("rule_0", true, false) != null:
			err = "x deletes the rule and its row"
	lab.stop()
	lab.queue_free()
	return err
