# SPDX-License-Identifier: Apache-2.0
# Drum patterns: AKDrumPattern (a beat by piece name), the pattern library (AKDrumPatterns),
# the Loops page's Patterns tab, and trying a beat on kit after kit: a swap carries every note
# to the piece of the same name, and pieces a kit lacks come back on one that has them.
extends RefCounted

const SR := 48000
const TMP := "user://test_drum_patterns/"
const T := AKLoop.TICKS_PER_BEAT


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _rm(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_rm(dir.path_join(d))
	DirAccess.remove_absolute(dir)


func _lab(sub: String) -> AKLoopLab:
	_rm(ProjectSettings.globalize_path(TMP + sub))
	var lab := AKLoopLab.new()
	lab.audio_output = false
	_tree().root.add_child(lab)
	lab.set_save_dir(TMP + sub + "/")
	return lab


func _done(lab: AKLoopLab) -> void:
	lab.stop()
	lab.queue_free()


## A kit of the named pieces, each the library's punch kick (the sound doesn't matter here).
func _kit(names: Array, kit_name := "k") -> AKKit:
	var k := AKKit.new()
	k.resource_name = kit_name
	for n: String in names:
		k.pieces.append({name = n, sound = AKLibrary.path_of("kicks", "kick_punch")})
	return k


func _pattern() -> AKDrumPattern:
	return AKDrumPattern.from_dict({name = "Test beat", style = "test", bpm = 96, swing = 0.6, bars = 1, division = 16,
		lanes = {kick = "X.....x.|..x.....", snare = "....X..2....X...", clap = "....x.......x...", closed_hat = "x.o.", cowbell = "..........X....."}})


## The loop's notes as "tick:piece" by the kit's names, sorted.
func _by_name(loop: AKLoop) -> Array:
	var kit := loop.instrument as AKKit
	var out := []
	for n: Array in loop.notes:
		out.append("%d:%s" % [int(n[0]), kit.piece_name(int(n[2]))])
	out.sort()
	return out


# ------------------------------------------------------------------ the pattern

func test_step_strings_become_named_notes() -> String:
	var p := _pattern()
	if not p.problems().is_empty():
		return "a sound pattern has problems: %s" % [p.problems()]
	var notes := p.named_notes()
	var kicks := notes.filter(func(n: Array) -> bool: return n[2] == "kick")
	if kicks.map(func(n: Array) -> int: return n[0]) != [0, 6 * 24, 10 * 24]:
		return "kicks at %s" % [kicks]
	if not is_equal_approx(kicks[0][3], 1.0) or not is_equal_approx(kicks[1][3], 0.75):
		return "X and x should be 1.0 and 0.75: %s" % [kicks]
	var ghost: Array = notes.filter(func(n: Array) -> bool: return n[2] == "snare" and n[0] == 7 * 24)
	if ghost.size() != 1 or not is_equal_approx(ghost[0][3], 2.0 / 9.0):
		return "the ghost note '2' should be 2/9: %s" % [ghost]
	# A four-step lane repeats to fill the bar.
	var hats := notes.filter(func(n: Array) -> bool: return n[2] == "closed_hat")
	if hats.size() != 8 or hats[1][0] != 48 or not is_equal_approx(hats[1][3], 0.5):
		return "a short lane should repeat: %s" % [hats]
	if p.pieces() != PackedStringArray(["kick", "snare", "clap", "closed_hat", "cowbell"]):
		return "pieces in kit order: %s" % [p.pieces()]
	return ""


func test_problems_are_reported() -> String:
	var bad := AKDrumPattern.from_dict({name = "", division = 10, lanes = {kick = "X..", snare = "..Q.............."}, hits = [[9999, "kick", 1.0]]})
	var said := " ".join(bad.problems())
	for want in ["no name", "division 10", "hit"]:
		if not said.contains(want):
			return "missing '%s' in %s" % [want, said]
	var odd := AKDrumPattern.from_dict({name = "odd", lanes = {kick = "X....", snare = "..Q............."}})
	said = " ".join(odd.problems())
	if not said.contains("kick: 5 steps") or not said.contains("'Q'"):
		return "a lane that doesn't fill the bar and a bad step: %s" % said
	var triplets := AKDrumPattern.from_dict({name = "t", division = 12, lanes = {kick = "X..x..X..x.."}})
	if not triplets.problems().is_empty() or triplets.cell_ticks() != 32:
		return "a triplet pattern: %s, cell %d" % [triplets.problems(), triplets.cell_ticks()]
	return ""


func test_a_pattern_plays_on_any_kit() -> String:
	var p := _pattern()
	var full := p.to_loop(AKLibrary.kit("electro"))     # kick, snare, clap, hats ..., cowbell
	if full.kind != "percussive" or full.swing != 0.6 or full.bars != 1 or full.notes.size() != p.named_notes().size():
		return "the loop: %s %s, %d of %d notes" % [full.kind, full.swing, full.notes.size(), p.named_notes().size()]
	if not p.missing(full.instrument).is_empty():
		return "electro has every piece: %s" % [p.missing(full.instrument)]
	# No clap, no cowbell: claps land on the snare (the louder of two at one tick stays),
	# the cowbell on the rim.
	var small := _kit(["rim", "closed_hat", "snare", "kick"])
	var l := p.to_loop(small)
	var names := _by_name(l)
	if names.has("96:clap") or names.count("96:snare") != 1 or not names.has("240:rim"):
		return "fallbacks: %s" % [names]
	var on2: Array = l.notes.filter(func(n: Array) -> bool: return n[0] == 96 and n[2] == 2)
	if not is_equal_approx(on2[0][3], 1.0):
		return "snare (1.0) and clap (0.75) on one row: the louder stays, got %s" % [on2]
	var bare := _kit(["kick", "snare"])
	if p.missing(bare) != PackedStringArray(["closed_hat", "cowbell"]):
		return "a kit of kick and snare lacks the hat and the cowbell: %s" % [p.missing(bare)]
	# Numbered pieces: kick_2 plays the kick; a kit with only snare_2 plays the snare there.
	if AKDrumPattern.row_for(bare, "kick_2") != 0 or AKDrumPattern.row_for(_kit(["kick", "snare_2"]), "snare") != 1:
		return "numbered pieces don't fall back"
	return ""


func test_loops_become_patterns_and_back() -> String:
	var kit := AKLibrary.kit("punch")
	var loop := _pattern().to_loop(kit)
	loop.bars = 2
	loop.add_note(197, 30, kit.find_piece("kick"), 0.61)      # off the grid, an odd velocity
	var p := AKDrumPattern.from_loop(loop, "Round trip")
	if not p.lanes.has("snare") or p.lanes.has("kick") or p.hits.size() != 4:
		return "on-grid pieces as lanes, the kick (one note off the grid) as hits: %s / %s" % [p.lanes.keys(), p.hits]
	if String(p.lanes["snare"]).length() != 33:
		return "two bars of 16 with a bar line: '%s'" % p.lanes["snare"]
	var again := p.to_loop(kit)
	if again.sorted_notes() != loop.sorted_notes() or again.bars != 2 or again.swing != loop.swing:
		return "the loop didn't come back note for note"
	# Through a file.
	var lib := AKDrumPatterns.new()
	lib.project_dir = TMP + "roundtrip/"
	_rm(ProjectSettings.globalize_path(lib.project_dir))
	p.style = "mine"
	p.bpm = 104.0
	p.tags = PackedStringArray(["test"])
	var path := lib.save(p)
	if path != TMP + "roundtrip/patterns/round_trip.json":
		return "saved to %s" % path
	var fresh := AKDrumPatterns.new()
	fresh.project_dir = lib.project_dir
	fresh.load_all()
	var got := fresh.find("Round trip")
	if got == null or got.source != "yours" or got.style != "mine" or got.bpm != 104.0:
		return "the saved pattern didn't load: %s" % [fresh.problems]
	if got.to_loop(kit).sorted_notes() != loop.sorted_notes():
		return "the saved pattern lost notes"
	if not fresh.remove(got) or FileAccess.file_exists(path):
		return "remove() should delete the file"
	return ""


# ------------------------------------------------------------------ the kit's library

func test_the_library_is_sound() -> String:
	var lib := AKDrumPatterns.new()
	lib.project_dir = TMP + "none/"
	lib.load_all()
	if not lib.problems.is_empty():
		return "problems: %s" % "; ".join(lib.problems)
	if lib.patterns.size() < 860:
		return "only %d patterns" % lib.patterns.size()
	var names := {}
	var files := {}
	var punch := AKLibrary.kit("punch")
	for p in lib.patterns:
		if names.has(p.name) or files.has(p.file_name()):
			return "two patterns called %s" % p.name
		names[p.name] = true
		files[p.file_name()] = true
		if p.style == "" or p.bpm <= 0.0:
			return "%s needs a style and a tempo" % p.name
		for piece in p.pieces():
			if not piece in AKDrumPattern.ORDER:
				return "%s: '%s' isn't a piece name the kits use" % [p.name, piece]
		var notes := p.named_notes()
		if notes.size() < 2:
			return "%s has %d notes" % [p.name, notes.size()]
		# The punch kit plays most of every pattern, with fallbacks.
		if p.to_loop(punch).notes.size() * 2 < notes.size():
			return "%s: the punch kit plays under half of it" % p.name
	if lib.filter("four floor").is_empty() or lib.find("House") == null:
		return "search doesn't find House"
	if lib.styles().is_empty() or lib.filter("", String(lib.styles()[0][0])).size() != int(lib.styles()[0][1]):
		return "style counts are off"
	return ""


func test_a_pattern_sounds_where_it_says() -> String:
	var lib := AKDrumPatterns.new()
	lib.load_all()
	var p := lib.find("House")
	var loop := p.to_loop(AKLibrary.kit("punch"))
	var song := AKSong.new()
	song.tempo = AKTempoMap.make(120.0)
	song.sections = [{name = "a", bars = 1, patterns = [loop.to_pattern(4.0)]}]
	var lanes := (song.sections[0].patterns[0] as AKPattern).lanes.map(func(l: Dictionary) -> String: return l.name)
	if lanes != ["drums.kick", "drums.clap", "drums.closed_hat", "drums.open_hat"]:
		return "lanes: %s" % [lanes]
	var d: PackedFloat32Array = (song.render().mix as AKBuffer).l
	# A kick on every beat: each half second starts louder than the 16th before it.
	for beat in range(1, 4):
		var at := beat * SR / 2
		var hit := 0.0
		var before := 0.0
		for i in 480:
			hit = maxf(hit, absf(d[at + i]))
			before = maxf(before, absf(d[at - 2400 + i]))
		if hit < 0.2 or hit < before * 1.5:
			return "no kick on beat %d (%.3f against %.3f before)" % [beat + 1, hit, before]
	return ""


# ------------------------------------------------------------------ the Loops page

func test_patterns_tab_opens_and_saves() -> String:
	var lab := _lab("tab")
	lab.patterns.refresh()
	var p := lab.patterns.library.find("Rock backbeat")
	if p == null:
		_done(lab)
		return "Rock backbeat isn't in the Patterns tab"
	lab.set_instrument(AKLibrary.KITS_DIR + "boom.tres")
	lab.patterns.set_search("rock backbeat")
	var i := lab.patterns.shown().find(p)
	lab.patterns._list.select(i)
	lab.patterns._list.item_selected.emit(i)                # a click
	var loop := lab.loop
	var err := ""
	if loop.kind != "percussive" or loop.resource_name != "rock_backbeat" or lab.loop_path != "":
		err = "a click should open the pattern as a new loop: %s %s" % [loop.kind, loop.resource_name]
	elif (loop.instrument as AKKit).resource_name != "boom":
		err = "the pattern should open on the kit in use, got %s" % (loop.instrument as AKKit).resource_name
	elif not is_equal_approx(lab.bpm, p.bpm):
		err = "the tab should take the pattern's tempo: %.0f" % lab.bpm
	elif _by_name(loop).count("0:kick") != 1 or _by_name(loop).count("96:snare") != 1 or loop.notes.size() != 12:
		err = "the notes: %s" % [_by_name(loop)]
	if err == "":
		# Add a note, save as a pattern of the project, find it listed as yours.
		loop.add_note(14 * 24, 24, (loop.instrument as AKKit).find_piece("open_hat"), 0.75)
		lab._name.text = "My backbeat"
		var path := lab.save_pattern("rock")
		var mine := lab.patterns.library.find("My backbeat")
		if path == "" or mine == null or mine.source != "yours" or mine.style != "rock" or mine.bpm != lab.bpm:
			err = "save_pattern: %s" % path
		elif String(mine.lanes.get("open_hat", "")) != "..............x.":
			err = "the saved pattern's open hat: %s" % [mine.lanes]
		elif lab.patterns.library.filter("", "", "yours").size() != 1:
			err = "yours should list one pattern"
	if err == "":
		lab.patterns.use_tempo = false
		lab.set_tempo(77.0)
		lab.open_pattern(p)
		if not is_equal_approx(lab.bpm, 77.0):
			err = "with Tempo off the tab keeps its tempo"
	_done(lab)
	return err


func test_swapping_kits_keeps_the_beat() -> String:
	var lab := _lab("swap")
	var p := _pattern()
	lab.open_pattern(p, AKLibrary.kit("electro"))
	var want := _by_name(lab.loop)
	var err := ""
	# A kit in another order, without clap or cowbell.
	var small := _kit(["snare", "rim", "kick", "closed_hat"], "small")
	lab.set_instrument(small)
	var names := _by_name(lab.loop)
	if lab.loop.instrument != small or not names.has("0:kick") or not names.has("96:snare") or names.has("96:clap") or not names.has("240:rim"):
		err = "on the small kit: %s" % [names]
	# And back: the clap and the cowbell return, though the small kit had neither.
	if err == "":
		lab.set_instrument(AKLibrary.KITS_DIR + "electro.tres")
		if _by_name(lab.loop) != want:
			err = "back on electro the beat should be whole again: %s" % [_by_name(lab.loop)]
	# Kits that share names keep every note (the shipped kits swap as they always did).
	if err == "":
		var before := lab.loop.sorted_notes()
		lab.set_instrument(AKLibrary.KITS_DIR + "boom.tres")
		if lab.loop.sorted_notes() != before:
			err = "boom and electro have the same rows: nothing should move"
	# After an edit the swap goes by what's on the grid now.
	if err == "":
		lab.set_instrument(small)
		lab.loop.add_note(72, 24, 1, 0.75)                  # a rim on the small kit
		lab.set_instrument(AKLibrary.KITS_DIR + "punch.tres")
		names = _by_name(lab.loop)
		if not names.has("72:rim") or names.has("96:clap"):
			err = "after an edit, what's on the grid carries over: %s" % [names]
	# One undo step puts the kit and the rows back.
	if err == "":
		var u := UndoRedo.new()
		lab.set_undo(u)
		var rows := lab.loop.sorted_notes()
		lab.set_instrument(small)
		u.undo()
		if (lab.loop.instrument as AKKit).resource_name != "punch" or lab.loop.sorted_notes() != rows:
			err = "undo should restore the kit and its rows"
		lab.set_undo(null)
		u.free()
	_done(lab)
	return err


## A drum library: <root>/col/Box/*.wav, two kit files (Box A in another order and without a
## clap, Box B with one) and gak_drums.json.
func _drum_library() -> String:
	var root := ProjectSettings.globalize_path(TMP + "lib")
	_rm(root)
	DirAccess.make_dir_recursive_absolute(root + "/col/Box")
	DirAccess.make_dir_recursive_absolute(root + "/col/kits/Box")
	var data := PackedFloat32Array()
	data.resize(2400)
	for i in data.size():
		data[i] = 0.5 * sin(TAU * 200.0 * i / SR) * (1.0 - float(i) / data.size())
	for n in ["Kick", "Snare", "Hat", "Clap"]:
		AKBuffer.from_mono(data, SR).save_wav(root + "/col/Box/%s.wav" % n)
	var kits := []
	for spec: Array in [["Box A", [["snare", "Snare"], ["closed_hat", "Hat"], ["kick", "Kick"]]],
			["Box B", [["kick", "Kick"], ["snare", "Snare"], ["clap", "Clap"], ["closed_hat", "Hat"]]]]:
		var pieces := []
		for pc: Array in spec[1]:
			pieces.append({name = pc[0], sound = "Box/%s.wav" % pc[1]})
		var f := FileAccess.open(root + "/col/kits/Box/%s.json" % spec[0], FileAccess.WRITE)
		f.store_string(JSON.stringify({name = spec[0], machine = "Box", root = "../..", pieces = pieces}))
		f.close()
		kits.append({id = "kit:col/Box/%s.json" % spec[0], path = "col/kits/Box/%s.json" % spec[0], name = spec[0], machine = "Box",
			collection = "col", from = "assembled", folder = "", pieces = pieces.size(), sure_share = 1.0, layered = 0})
	var f := FileAccess.open(root + "/gak_drums.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({version = 1, collections = [{name = "col"}], sounds = [], kits = kits}))
	f.close()
	return root


func test_trying_drum_library_kits_on_a_loop() -> String:
	var lab := _lab("try")
	lab.drums.roots = PackedStringArray([_drum_library()])
	lab.drums.library.user_path = TMP + "try_user.json"
	lab.drums.library.cache_dir = TMP + "try_cache"
	lab.drums.refresh()
	lab.open_pattern(_pattern(), AKLibrary.kit("electro"))
	var want := _by_name(lab.loop)
	var err := ""
	# The steppers walk the library's kits, each straight from the library folder.
	var a := lab.step_kit(1)
	var kit := lab.loop.instrument as AKKit
	if a.get("name", "") != "Box A" or kit.resource_name != "Box A" or kit.resource_path != "" or lab.tried_kit.get("name", "") != "Box A":
		err = "the first step should put Box A on the loop: %s" % [a.get("name", "?")]
	elif not _by_name(lab.loop).has("0:kick") or _by_name(lab.loop).has("96:clap"):
		err = "Box A's rows: %s" % [_by_name(lab.loop)]
	if err == "":
		var b := lab.step_kit(1)
		if b.get("name", "") != "Box B" or not _by_name(lab.loop).has("96:clap"):
			err = "the next step is Box B, where the clap is back: %s %s" % [b.get("name", "?"), _by_name(lab.loop)]
		elif lab.step_kit(1).get("name", "") != "Box A" or lab.step_kit(-1).get("name", "") != "Box B":
			err = "stepping should go round, and back"
		elif lab.step_kit(0).get("name", "") != "Box A":
			err = "a random step should pick another kit"
	# A click in the Drums tab swaps the kit only while the loop plays.
	if err == "":
		lab.drums.set_type("kit")
		var rows := lab.drums.items()
		var bi := 0
		for i in rows.size():
			if rows[i].name == "Box B":
				bi = i
		lab.drums.select_row(bi)
		if (lab.loop.instrument as AKKit).resource_name != "Box A":
			err = "stopped, a click auditions the kit and leaves the loop alone"
		else:
			lab.play()
			lab.drums.select_row(bi)
			if (lab.loop.instrument as AKKit).resource_name != "Box B":
				err = "playing, a click should put the loop on the kit"
			lab.stop()
	# The library kit sounds.
	if err == "":
		var buf: AKBuffer = lab.compiled_song().render().mix
		if buf == null or buf.peak() < 0.05:
			err = "the loop on a library kit is silent"
	# Save copies the kit into the project; the saved loop plays without the library.
	if err == "":
		var path := lab.save_loop()
		var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AKLoop if path != "" else null
		var skit := saved.instrument as AKKit if saved else null
		if skit == null or not skit.resource_path.begins_with(TMP + "try/kits/"):
			err = "the saved loop's kit should be a copy in the project: %s" % (skit.resource_path if skit else path)
		elif not lab.tried_kit.is_empty() or (lab.loop.instrument as AKKit).resource_path == "":
			err = "after Save the loop is on the copy"
		elif _by_name(saved) != _by_name(lab.loop) or not _by_name(saved).has("96:clap"):
			err = "the saved loop's notes: %s" % [_by_name(saved)]
		else:
			# Still the whole beat: back on electro every piece returns.
			lab.set_instrument(AKLibrary.KITS_DIR + "electro.tres")
			if _by_name(lab.loop) != want:
				err = "after Save, electro should play the whole beat: %s" % [_by_name(lab.loop)]
	_done(lab)
	return err


# ------------------------------------------------------------------ odd meters

func test_loops_have_a_meter_and_a_grid_of_notes() -> String:
	var l := AKLoop.new()
	# 4/4 is as it always was.
	if l.bar_ticks() != 384 or l.cell_ticks() != 24 or l.cell_ticks(12) != 32 or l.cell_ticks(32) != 12 or l.cell_ticks(24) != 16:
		return "4/4: bar %d, cells %d %d %d %d" % [l.bar_ticks(), l.cell_ticks(), l.cell_ticks(12), l.cell_ticks(32), l.cell_ticks(24)]
	if l.groups() != PackedInt32Array([1, 1, 1, 1]) or l.group_ticks() != PackedInt32Array([0, 96, 192, 288]):
		return "4/4 groups: %s at %s" % [l.groups(), l.group_ticks()]
	l.set_meter(7, 8)
	l.bars = 2
	if l.bar_ticks() != 336 or not is_equal_approx(l.bar_beats(), 3.5) or l.length_ticks() != 672 or l.meter_text() != "7/8":
		return "7/8: bar %d ticks, %.2f beats, %d long" % [l.bar_ticks(), l.bar_beats(), l.length_ticks()]
	# The grid's note doesn't change with the meter: a 16th is a 16th.
	if l.cell_ticks() != 24:
		return "a 16th in 7/8 is %d ticks" % l.cell_ticks()
	if l.groups() != PackedInt32Array([2, 2, 3]) or l.group_ticks() != PackedInt32Array([0, 96, 192]):
		return "7/8 groups by default: %s at %s" % [l.groups(), l.group_ticks()]
	l.grouping = PackedInt32Array([3, 2, 2])
	if l.group_ticks() != PackedInt32Array([0, 144, 240]):
		return "7/8 as 3+2+2: %s" % [l.group_ticks()]
	l.grouping = PackedInt32Array([4, 4])     # doesn't add up: the default stands
	if l.groups() != PackedInt32Array([2, 2, 3]):
		return "a grouping that doesn't add up should be ignored: %s" % [l.groups()]
	for spec: Array in [[6, 8, [3, 3]], [9, 8, [3, 3, 3]], [5, 8, [2, 3]], [11, 8, [2, 2, 2, 2, 3]], [5, 4, [1, 1, 1, 1, 1]], [3, 4, [1, 1, 1]]]:
		if AKLoop.meter_groups(spec[0], spec[1], PackedInt32Array()) != PackedInt32Array(spec[2]):
			return "%d/%d groups: %s" % [spec[0], spec[1], AKLoop.meter_groups(spec[0], spec[1], PackedInt32Array())]
	if AKLoop.parse_grouping("2 + 2+3") != PackedInt32Array([2, 2, 3]) or not AKLoop.parse_grouping("2+x").is_empty() or AKLoop.grouping_text(PackedInt32Array([3, 2])) != "3+2":
		return "grouping text"
	l.set_bar_beats(4.5)
	if l.meter_text() != "9/8":
		return "4.5 quarter beats is 9/8, got %s" % l.meter_text()
	# A tempo map of 3.5 beats a bar.
	var tm := AKTempoMap.make(120.0, 3.5)
	if not is_equal_approx(tm.beats_per_bar_at(0.0), 3.5) or not is_equal_approx(tm.bar_to_seconds(2.0), 3.5):
		return "a 7/8 tempo map: %.2f beats a bar, bar 2 at %.3f s" % [tm.beats_per_bar_at(0.0), tm.bar_to_seconds(2.0)]
	if AKTempoMap.make(120.0, 3).changes.size() != 0 or AKTempoMap.make(120.0, 3).beats_per_bar != 3:
		return "a whole meter needs no change"
	return ""


func test_patterns_in_odd_meters() -> String:
	var p := AKDrumPattern.from_dict({name = "Seven", style = "odd meters", meter = "7/8", grouping = "2+2+3", bpm = 140, division = 16,
		lanes = {kick = "X... .... X.....", snare = ".... X... ....X.", closed_hat = "x.x. x.x. x.x.x."}})
	if not p.problems().is_empty() or p.cells() != 14 or p.bar_ticks() != 336 or p.meter_text() != "7/8":
		return "7/8 pattern: %s, %d cells" % [p.problems(), p.cells()]
	var loop := p.to_loop(AKLibrary.kit("punch"))
	if loop.meter_text() != "7/8" or loop.grouping != PackedInt32Array([2, 2, 3]) or loop.length_ticks() != 336:
		return "the loop: %s %s %d" % [loop.meter_text(), loop.grouping, loop.length_ticks()]
	var snares := _by_name(loop).filter(func(s: String) -> bool: return s.ends_with(":snare"))
	if snares != ["288:snare", "96:snare"]:
		return "snares at %s" % [snares]
	# And back: the meter, the grouping and 14 steps a lane.
	var back := AKDrumPattern.from_loop(loop, "Seven back")
	var d := back.to_dict()
	if d.get("meter") != "7/8" or d.get("grouping") != "2+2+3" or String(back.lanes.get("kick", "")) != "X.......X.....":
		return "from_loop: %s" % [d]
	if AKDrumPattern.from_dict(d).to_loop(loop.instrument).sorted_notes() != loop.sorted_notes():
		return "a 7/8 loop didn't survive a round trip"
	# Two bars of 7/8 at 140 are 7 beats: 3 seconds, the second bar's kick at 1.5 s.
	var song := AKSong.new()
	song.tempo = AKTempoMap.make(p.bpm, p.bar_beats())
	song.sections = [{name = "a", bars = 2, patterns = [loop.to_pattern(2.0 * p.bar_beats())]}]
	if not is_equal_approx(song.length_s(), 3.0):
		return "two bars of 7/8 at 140 last %.3f s" % song.length_s()
	var data: PackedFloat32Array = (song.render().mix as AKBuffer).l
	var hit := 0.0
	var before := 0.0
	for i in 480:
		hit = maxf(hit, absf(data[72000 + i]))
		before = maxf(before, absf(data[72000 - 1200 + i]))
	if hit < 0.2 or hit < before * 1.5:
		return "no kick at the start of bar 2 (%.3f against %.3f)" % [hit, before]
	# Problems: a lane of 16 in a bar of 14, a grouping that doesn't add up, triplets that don't fit.
	var bad := AKDrumPattern.from_dict({name = "b", meter = "7/8", grouping = "2+2+2", lanes = {kick = "X..............."}})
	var said := " ".join(bad.problems())
	if not said.contains("16 steps don't fill 14") or not said.contains("grouping"):
		return "problems: %s" % said
	if AKDrumPattern.from_dict({name = "t", meter = "7/8", division = 12, lanes = {kick = "X.."}}).problems().is_empty():
		return "triplet 8ths don't divide a bar of 7/8"
	# Patterns written before meters: beats_per_bar alone still reads as /4.
	var old := AKDrumPattern.from_dict({name = "w", beats_per_bar = 3, lanes = {kick = "X... .... ...."}})
	if old.meter_text() != "3/4" or not old.problems().is_empty():
		return "beats_per_bar = 3 should read as 3/4: %s %s" % [old.meter_text(), old.problems()]
	# The kit's own.
	var lib := AKDrumPatterns.new()
	lib.load_all()
	var odd := lib.filter("", "odd meters")
	var meters := {}
	for q in odd:
		meters[q.meter_text()] = true
	for want in ["5/4", "7/8", "7/4", "9/8", "6/8", "5/8", "11/8", "3/4"]:
		if not meters.has(want):
			return "no %s pattern among the kit's" % want
	return ""


func test_the_loops_page_sets_the_meter() -> String:
	var lab := _lab("meter")
	lab.new_loop("percussive")
	var u := UndoRedo.new()
	lab.set_undo(u)
	lab.set_meter(7, 8, "2+2+3")
	var l := lab.loop
	var err := ""
	if l.meter_text() != "7/8" or l.grouping != PackedInt32Array([2, 2, 3]) or l.length_ticks() != 336:
		err = "set_meter: %s %s" % [l.meter_text(), l.grouping]
	elif int(lab._meter_n.value) != 7 or lab._meter_unit.selected != 1 or lab._grouping.text != "2+2+3":
		err = "the toolbar should show 7 /8 2+2+3: %d %d '%s'" % [int(lab._meter_n.value), lab._meter_unit.selected, lab._grouping.text]
	if err == "":
		# The grid is as wide as the bar: 14 sixteenths.
		var g := lab.grid
		if not is_equal_approx(g.tick_to_x(336) - g.tick_to_x(0), 14.0 * (g.tick_to_x(24) - g.tick_to_x(0))):
			err = "the grid should be 14 cells wide"
	if err == "":
		l.add_note(0, 24, 0, 1.0)
		l.add_note(192, 24, 1, 1.0)
		var song := lab.compiled_song()
		if not is_equal_approx(song.length_s(), 3.5 * 60.0 / lab.bpm):
			err = "a bar of 7/8 at %.0f bpm lasts %.3f s" % [lab.bpm, song.length_s()]
	if err == "":
		lab.set_meter(5, 4, "2+2")       # doesn't add up to 5
		if l.meter_text() != "5/4" or not l.grouping.is_empty() or l.groups().size() != 5:
			err = "a grouping that doesn't add up falls back: %s %s" % [l.meter_text(), l.grouping]
	if err == "":
		u.undo()
		if l.meter_text() != "7/8" or l.grouping != PackedInt32Array([2, 2, 3]):
			err = "undo should bring 7/8 back: %s" % l.meter_text()
	if err == "":
		# An odd-meter pattern opens with its meter, and saves and reloads as a loop.
		lab.patterns.refresh()
		var p := lab.patterns.library.find("Five-four rock")
		lab.open_pattern(p)
		if lab.loop.meter_text() != "5/4" or lab.loop.length_ticks() != 480 or int(lab._meter_n.value) != 5:
			err = "Five-four rock should open in 5/4: %s" % lab.loop.meter_text()
		else:
			var path := lab.save_loop()
			var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AKLoop
			if saved == null or saved.meter_text() != "5/4" or saved.grouping != PackedInt32Array([3, 2]) or saved.sorted_notes() != lab.loop.sorted_notes():
				err = "the saved 5/4 loop didn't reload as written"
	lab.set_undo(null)
	u.free()
	_done(lab)
	return err


# ------------------------------------------------------------------ filters, sorting, favourites

func test_filters_count_and_sort() -> String:
	var lib := AKDrumPatterns.new()
	lib.project_dir = TMP + "none/"
	lib.user_path = TMP + "filters_user.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(lib.user_path))
	lib.load_all()
	var all := lib.query({})
	if all.items.size() != lib.patterns.size():
		return "an empty filter should list everything"
	# Each menu counts what its choices would leave, given the other filters.
	var jazz := lib.query({style = "jazz"})
	if jazz.items.size() != int(all.counts.style.get("jazz", 0)) or jazz.items.any(func(p: AKDrumPattern) -> bool: return p.style != "jazz"):
		return "style jazz: %d listed, the menu said %s" % [jazz.items.size(), all.counts.style.get("jazz")]
	# With jazz chosen, the style menu still counts the other styles, and meter counts jazz only.
	if int(jazz.counts.style.get("rock", 0)) != int(all.counts.style.get("rock", 0)):
		return "the style menu should keep counting other styles"
	var jazz_meters := 0
	for m: String in jazz.counts.meter:
		jazz_meters += int(jazz.counts.meter[m])
	if jazz_meters != jazz.items.size() or not jazz.counts.meter.has("3/4"):
		return "meter counts under jazz: %s" % [jazz.counts.meter]
	var seven := lib.query({meter = "7/8"})
	if seven.items.is_empty() or seven.items.any(func(p: AKDrumPattern) -> bool: return p.meter_text() != "7/8"):
		return "meter 7/8 lists %d" % seven.items.size()
	var two := lib.query({length = "2 bars", style = "breaks"})
	if two.items.is_empty() or two.items.any(func(p: AKDrumPattern) -> bool: return p.bars != 2 or p.style != "breaks"):
		return "two-bar breaks: %d" % two.items.size()
	var ghost := lib.query({tag = "ghost notes", query = "funk"})
	if ghost.items.is_empty() or ghost.items.any(func(p: AKDrumPattern) -> bool: return not p.tags.has("ghost notes")):
		return "tag ghost notes with a search: %d" % ghost.items.size()
	# Sorting.
	var by_tempo: Array = lib.query({style = "house", sort = "tempo"}).items
	for i in range(1, by_tempo.size()):
		if by_tempo[i].bpm < by_tempo[i - 1].bpm:
			return "sort by tempo is out of order at %s" % by_tempo[i].name
	var by_meter: Array = lib.query({style = "odd meters", sort = "meter"}).items
	if by_meter[0].meter_text() != "5/8" or by_meter[by_meter.size() - 1].meter_text() != "7/4":
		return "sort by meter should run from 5/8 to 7/4: %s .. %s" % [by_meter[0].meter_text(), by_meter[by_meter.size() - 1].meter_text()]
	var by_name: Array = lib.query({sort = "name"}).items
	if by_name[0].name.naturalnocasecmp_to(by_name[1].name) > 0:
		return "sort by name"
	# Favourites live in the user file and come back.
	var p := lib.find("Boom bap")
	lib.set_favourite(p, true)
	lib.set_favourite(lib.find("Jazz swing"), true)
	var fresh := AKDrumPatterns.new()
	fresh.project_dir = lib.project_dir
	fresh.user_path = lib.user_path
	fresh.load_all()
	var favs: Array = fresh.query({favourites = true}).items
	if favs.size() != 2 or not fresh.is_favourite(fresh.find("Boom bap")):
		return "favourites didn't come back: %d" % favs.size()
	fresh.set_favourite(fresh.find("Boom bap"), false)
	if fresh.query({favourites = true}).items.size() != 1:
		return "un-favouriting"
	return ""


func test_the_patterns_tab_filters() -> String:
	var lab := _lab("filters")
	var b := lab.patterns
	b.library.user_path = TMP + "tab_user.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(b.library.user_path))
	b.refresh()
	var total := b.shown().size()
	var err := ""
	b.set_facet("style", "odd meters")
	b.set_facet("meter", "7/8")
	if b.shown().is_empty() or b.shown().any(func(p: AKDrumPattern) -> bool: return p.meter_text() != "7/8" or p.style != "odd meters"):
		err = "style and meter together list %d" % b.shown().size()
	# The meter menu, under odd meters, offers the odd meters with their counts.
	if err == "":
		var ob: OptionButton = b._facets["meter"]
		var labels := []
		for i in ob.item_count:
			labels.append(ob.get_item_text(i))
		if not labels.any(func(t: String) -> bool: return t.begins_with("5/4 (")) or not ob.get_item_text(ob.selected).begins_with("7/8 ("):
			err = "the meter menu: %s" % [labels]
	if err == "":
		b.set_sort("tempo")
		var s := b.shown()
		if s[0].bpm > s[s.size() - 1].bpm:
			err = "sorted by tempo, the slowest should come first"
	if err == "":
		# A favourite is marked in the list, and the ♥ box lists only favourites.
		b._list.select(0)
		var p := b.selected()
		b.toggle_favourite()
		if not b.library.is_favourite(p) or not b._list.get_item_text(0).begins_with("♥ ") or not b._fav_btn.text.begins_with("♥"):
			err = "toggle_favourite: '%s'" % b._list.get_item_text(0)
		else:
			b.clear_filters()
			if b.shown().size() != total:
				err = "Clear should list everything again: %d of %d" % [b.shown().size(), total]
			b.set_favourites_only(true)
			if b.shown().size() != 1 or b.shown()[0] != p:
				err = "the favourites box should list the one favourite: %d" % b.shown().size()
	_done(lab)
	return err
