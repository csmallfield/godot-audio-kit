# SPDX-License-Identifier: Apache-2.0
# The Flavor page (docs/plans/flavor-tab.md): its knobs and switches drive one
# patch, with undo, randomise, save and reopen, and MIDI learn with pickup.
extends RefCounted

const OUT := "user://test_flavor_lab/"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _lab() -> AKFlavorLab:
	var lab := AKFlavorLab.new()
	_tree().root.add_child(lab)
	lab.set_save_dir(OUT)
	lab.auto_level = false   # levelling renders; test_flavor.gd covers it
	return lab


func _done(lab: AKFlavorLab) -> void:
	lab.router.all_notes_off()
	lab.queue_free()


func _near(a: float, b: float, tol := 1e-6) -> bool:
	return absf(a - b) <= tol


func test_knob_control() -> String:
	var k := AKKnob.new()
	k.two_way = true
	var got := []
	k.changed.connect(func(v: float) -> void: got.append(v))
	if not _near(k.turn_to(0.5), 0.5) or got != [0.5]:
		return "turn_to(0.5) gave %s, signals %s" % [k.value, str(got)]
	if not _near(k.turn_to(0.02), 0.0):
		return "a two-way knob should snap to rest near the middle (%s)" % k.value
	if not _near(k.turn_to(-3.0), -1.0) or not _near(k.turn_to(3.0), 1.0):
		return "a two-way knob should clamp to -1 .. 1"
	if not _near(k.angle_of(0.0), 0.0) or not _near(k.angle_of(1.0), AKKnob.SWEEP * 0.5) or not _near(k.angle_of(-1.0), -AKKnob.SWEEP * 0.5):
		return "a two-way knob should point straight up at rest"
	k.two_way = false
	if not _near(k.value, 1.0) or not _near(k.turn_to(-0.5), 0.0):
		return "an add-only knob should clamp to 0 .. 1 (%s)" % k.value
	if not _near(k.angle_of(0.0), -AKKnob.SWEEP * 0.5):
		return "an add-only knob should rest fully left"
	k.free()
	return ""


func test_page_has_every_control() -> String:
	var lab := _lab()
	var err := ""
	for k: Dictionary in AKFlavor.KNOBS:
		var kn := lab.knobs.get(k.id) as AKKnob
		if kn == null or kn.two_way != k.two_way or kn.high_text != k.high or kn.low_text != k.low:
			err = "no proper knob for %s" % k.id
	for sw: Dictionary in AKFlavor.SWITCHES:
		if not (lab.switches.get(sw.id) is CheckBox):
			err = "no switch for %s" % sw.id
	if err == "" and AKFlavor.fingerprint(lab.patch) != AKFlavor.fingerprint(AKFlavor.build()):
		err = "the page should start on the base sound"
	if err == "" and lab.router.patch != lab.patch:
		err = "the keyboard does not play the page's patch"
	# The Body drop-down: one entry per body, beside the name, on the default.
	if err == "" and (lab._body == null or lab._body.item_count != AKFlavor.BODIES.size() or lab._body.selected != 0
			or lab._body.get_parent() != lab._name.get_parent() or lab._body.get_index() != lab._name.get_index() + 2):
		err = "the Body drop-down should sit beside the name with every body"
	if err == "" and lab.settings.body != AKFlavor.DEFAULT_BODY:
		err = "the page should start on the default body"
	_done(lab)
	return err


func test_controls_rebuild_the_same_patch() -> String:
	var lab := _lab()
	var p := lab.patch
	var edits := [0]
	p.changed.connect(func() -> void: edits[0] += 1)
	lab.set_knob("lean_beefy", 1.0)
	lab.set_switch("pump", true)
	var err := ""
	if lab.patch != p:
		err = "a move replaced the patch object (a playing synth would not hear it as an edit)"
	elif edits[0] < 2:
		err = "the patch did not signal its edits"
	elif AKFlavor.fingerprint(p) != AKFlavor.fingerprint(AKFlavor.build({lean_beefy = 1.0, pump = true})):
		err = "the patch is not what the controls say"
	elif not _near(AKFlavor.settings_of(p).lean_beefy, 1.0) or AKFlavor.is_stale(p):
		err = "the patch should carry the control positions"
	# A drag on the knob itself.
	if err == "":
		(lab.knobs["shut_quack"] as AKKnob).turn_to(-0.5)
		if not _near(lab.settings.shut_quack, -0.5) or not _near(p.filter.resonance, 0.4):
			err = "turning the knob control did not reach the patch (resonance %s)" % p.filter.resonance
	# A click on a switch.
	if err == "":
		(lab.switches["wide"] as CheckBox).button_pressed = true
		if not lab.settings.wide or not _near(p.spread, 1.0):
			err = "ticking a switch did not reach the patch"
	_done(lab)
	return err


func test_body_choice() -> String:
	var lab := _lab()
	var err := ""
	lab.set_knob("lean_beefy", 0.6)
	lab.set_body("kazoo")
	if lab.settings.body != AKFlavor.DEFAULT_BODY:
		err = "an unknown body should be ignored"
	for i in AKFlavor.BODIES.size():
		var id: String = AKFlavor.BODIES[i].id
		lab.reset()
		lab.set_knob("lean_beefy", 0.6)
		lab.set_body(id)
		if err == "" and (lab.settings.body != id or lab._body.selected != i or not _near(lab.settings.lean_beefy, 0.6)
				or AKFlavor.fingerprint(lab.patch) != AKFlavor.fingerprint(AKFlavor.build({body = id, lean_beefy = 0.6}))):
			err = "choosing %s should rebuild the sound on it and keep the knobs" % id
		lab.reset()
		if err == "" and (lab.settings.body != id or not _near(lab.settings.lean_beefy, 0.0)):
			err = "reset should put the knobs at rest and keep the body"
		lab.set_knob("lean_beefy", 0.6)
		lab.mutate()
		if err == "" and lab.settings.body != id:
			err = "mutate should keep the body"
	_done(lab)
	return err


func test_minor_and_slinky_notes() -> String:
	var lab := _lab()
	var minor := lab.switches["minor"] as CheckBox
	var err := ""
	if not minor.disabled:
		err = "Minor should be greyed out until Note/Chord's third is in"
	lab.set_knob("note_chord", 0.8)
	if err == "" and minor.disabled:
		err = "Minor should be available once Note/Chord is past 0.6"
	if err == "" and lab._mono_note.visible:
		err = "the one-note-at-a-time note should be hidden while Slinky is at rest"
	lab.set_knob("stiff_slinky", 0.3)
	if err == "" and (not lab._mono_note.visible or lab.patch.mode != "mono"):
		err = "Slinky should show its note and play one note at a time"
	_done(lab)
	return err


func test_undo_reset_randomise_mutate() -> String:
	var lab := _lab()
	var err := ""
	lab.set_knob("murky_sparkly", 0.7)
	lab.settle()
	lab.set_knob("clean_filthy", 1.0)
	lab.settle()
	if lab.history.size() != 3:
		err = "three settled sounds expected, got %d" % lab.history.size()
	if err == "" and (not lab.undo() or not _near(lab.settings.clean_filthy, 0.0) or not _near(lab.settings.murky_sparkly, 0.7)):
		err = "undo should step back one change: %s" % str(lab.settings)
	if err == "" and not _near((lab.knobs["clean_filthy"] as AKKnob).value, 0.0):
		err = "undo did not move the knob on screen"
	if err == "":
		lab.undo()
		if lab.undo() or AKFlavor.fingerprint(lab.patch) != AKFlavor.fingerprint(AKFlavor.build()):
			err = "undo should stop at the first sound"
	if err == "":
		# Randomise picks a body as well (over a few presses, more than one turns up).
		var seen := {}
		for i in 12:
			lab.randomise()
			seen[lab.settings.body] = true
			if err == "" and AKFlavor.BODIES[lab._body.selected].id != lab.settings.body:
				err = "the Body drop-down should show the body Randomise picked"
		if err == "" and seen.size() < 2:
			err = "randomise should pick a body at random, got only %s" % str(seen.keys())
		var a := lab.settings.duplicate()
		if err == "" and a == AKFlavor.defaults():
			err = "randomise left the base sound"
		lab.mutate()
		if err == "" and lab.settings == a:
			err = "mutate changed nothing"
		if err == "" and lab.settings.body != a.body:
			err = "mutate should keep the body"
		lab.undo()
		if err == "" and lab.settings != a:
			err = "undo after mutate should return the randomised sound"
		lab.reset()
		var rest := AKFlavor.defaults()
		rest.body = a.body
		if err == "" and lab.settings != rest:
			err = "reset should put every control at rest and keep the body"
		if err == "":
			lab.set_settings({body = AKFlavor.DEFAULT_BODY, bounce = true})
			if lab._body.selected != 0:
				err = "set_settings should show the body in the drop-down"
	_done(lab)
	return err


func test_save_open_and_stale_notice() -> String:
	var lab := _lab()
	lab.set_settings({woody_glassy = 1.0, dry_drenched = 0.4, lofi = true})
	lab._name.text = "glass test"
	var path := lab.save_patch()
	var err := ""
	if path != OUT + "patches/glass test.tres" or not FileAccess.file_exists(path):
		err = "saved to %s" % path
	if err == "" and AKPatch.library_info(ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)).get("source", "") != "flavor":
		err = "a saved sound should carry library metadata with source flavor"
	var saved: AKPatch = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if err == "" and (AKPatch.macro_names(saved)[0] != "Less Glassy" or lab.last_macros.size() != 2 or not lab._status.text.contains("Macros: 1 Less Glassy")
			or AKFlavor.is_stale(saved)):
		err = "a saved sound should carry its macros, named: %s; %s" % [str(AKPatch.macro_names(saved)), lab._status.text]
	lab.reset()
	if err == "" and not lab.open_flavor(path):
		err = "could not reopen the saved sound"
	if err == "" and (not _near(lab.settings.woody_glassy, 1.0) or not _near(lab.settings.dry_drenched, 0.4) or not lab.settings.lofi
			or lab.settings.body != AKFlavor.DEFAULT_BODY
			or not _near((lab.knobs["woody_glassy"] as AKKnob).value, 1.0) or lab._notice.visible):
		err = "the controls did not return to the saved positions"
	if err == "" and not lab._saved_paths.has(path):
		err = "the saved sound is not in the page's list"
	# Edited elsewhere, then reopened: it opens, with a notice.
	if err == "":
		var q: AKPatch = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		q.unison = 5
		ResourceSaver.save(q, path)
		if not lab.open_flavor(path) or not lab._notice.visible:
			err = "an edited patch should open with the 'edited since' notice"
	# A patch that never came from this page has no knob positions.
	if err == "" and lab.open_flavor(AKPatch.new()):
		err = "a plain patch should not open on the Flavor page"
	# Open in Synth hands over a copy that still carries the positions.
	if err == "":
		var got := []
		lab.open_patch.connect(func(p: AKPatch) -> void: got.append(p))
		var copy := lab.open_in_synth()
		if got != [copy] or copy == lab.patch or AKFlavor.settings_of(copy).is_empty():
			err = "Open in Synth should emit a copy that keeps its settings"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_done(lab)
	return err


func test_midi_learn_and_pickup() -> String:
	var lab := _lab()
	var err := ""
	if not _near(AKFlavorLab.controller_value(true, 64), 0.0) or not _near(AKFlavorLab.controller_value(true, 127), 1.0) \
			or not _near(AKFlavorLab.controller_value(true, 0), -1.0) or not _near(AKFlavorLab.controller_value(true, 66), 0.0) \
			or not _near(AKFlavorLab.controller_value(false, 0), 0.0) or not _near(AKFlavorLab.controller_value(false, 127), 1.0):
		err = "controller values map wrongly onto the knob ranges"
	# Learn: the next controller links to the knob, and moves nothing.
	lab.learn("lean_beefy")
	if err == "" and not (lab.knobs["lean_beefy"] as AKKnob).learning:
		err = "the knob should show it is learning"
	lab.handle_controller(21, 100)
	if err == "" and (lab.midi_links.get("lean_beefy") != 21 or lab.learning != "" or not _near(lab.settings.lean_beefy, 0.0)
			or not (lab.knobs["lean_beefy"] as AKKnob).linked):
		err = "learn should link controller 21 without moving the knob"
	# Pickup: the hardware knob is at 100 (about +0.57), the screen at 0: nothing
	# moves until the hardware passes the on-screen position.
	lab.handle_controller(21, 110)
	if err == "" and not _near(lab.settings.lean_beefy, 0.0):
		err = "the knob jumped to the hardware position"
	lab.handle_controller(21, 80)
	if err == "" and not _near(lab.settings.lean_beefy, 0.0):
		err = "the knob moved before the hardware reached it"
	lab.handle_controller(21, 60)   # crosses rest
	lab.handle_controller(21, 96)
	if err == "" and not _near(lab.settings.lean_beefy, AKFlavorLab.controller_value(true, 96)):
		err = "after pickup the knob should follow the hardware (%s)" % lab.settings.lean_beefy
	if err == "" and not _near((lab.knobs["lean_beefy"] as AKKnob).value, lab.settings.lean_beefy):
		err = "the knob on screen did not follow"
	# Moving it on screen drops the pickup again.
	lab.set_knob("lean_beefy", -1.0)
	lab.handle_controller(21, 100)
	if err == "" and not _near(lab.settings.lean_beefy, -1.0):
		err = "a knob moved on screen should need picking up again"
	# Another controller does nothing; a second learn moves the link.
	lab.handle_controller(22, 127)
	if err == "" and not _near(lab.settings.lean_beefy, -1.0):
		err = "an unlinked controller moved a knob"
	lab.learn("clean_filthy")
	lab.handle_controller(21, 5)
	if err == "" and (lab.midi_links.has("lean_beefy") or lab.midi_links.get("clean_filthy") != 21):
		err = "a controller should link to one knob at a time"
	lab.forget("clean_filthy")
	if err == "" and not lab.midi_links.is_empty():
		err = "forget should drop the link"
	# Through the router, as a real controller message arrives.
	lab.learn("still_swirl")
	lab.router.controller(30, 64)   # links
	lab.router.controller(30, 0)    # at the on-screen position: picked up
	lab.router.controller(30, 127)
	if err == "" and not _near(lab.settings.still_swirl, 1.0):
		err = "a controller message through the router did not reach the knob (%s)" % lab.settings.still_swirl
	_done(lab)
	return err


## Levelling runs on Save only: settling a loud sound leaves it alone (no hitch after a
## move), and saving it sets its fixed gain (full Beefy comes down a few dB).
func test_levels_on_save_only() -> String:
	var lab := _lab()
	lab.auto_level = true
	lab.set_settings({lean_beefy = 1.0})
	lab._name.text = "level test"
	var err := ""
	if lab.settle() != 0.0 or lab.level_gain_db != 0.0:
		err = "settling should not level (gain %.2f dB)" % lab.level_gain_db
	if err == "":
		var path := lab.save_patch()
		if path == "":
			err = "the save failed"
		elif lab.level_gain_db > -1.0 or lab.level_gain_db < -8.0:
			err = "saving full Beefy should bring it down a few dB (%.2f)" % lab.level_gain_db
		else:
			var q: AKPatch = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
			var has_gain := false
			for e: Dictionary in q.effects:
				has_gain = has_gain or e.get("flavor_gain", false)
			if not has_gain:
				err = "the saved patch should carry its level gain"
	_done(lab)
	return err


## Promote copies the sound into the creative library: levelled (when on), with
## its knobs, macros, a category and library metadata; it reopens on the page.
func test_promote_to_the_creative_library() -> String:
	var lab := _lab()
	var err := ""
	if lab.creative_dir != OUT + "patches/creative/":
		err = "Promote should write into the project's creative/ beside saved patches: %s" % lab.creative_dir
	if AKFlavorLab.library_name("cave_dweller") != "Cave Dweller" or AKFlavorLab.library_name("  ghost piano 2 ") != "Ghost Piano 2" \
			or AKFlavorLab.library_name("Lo-Fi hiss") != "Lo-Fi Hiss":
		err = "library names should be Title Case: %s" % AKFlavorLab.library_name("cave_dweller")
	lab.set_settings({body = "voice", hum_sing = -0.8, haunted = 0.7, dry_drenched = 0.6, lofi = true})
	lab._name.text = "cave test"
	var path := lab.promote()
	var p: AKPatch = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) if path != "" else null
	if err == "" and (p == null or path != OUT + "patches/creative/Cave Test.tres"):
		err = "promoted to %s" % path
	if err == "":
		var info := AKPatch.library_info(p)
		if p.category != "voice" or p.resource_name != "Cave Test":
			err = "a voice-body sound should be promoted as voice, named in Title Case: %s %s" % [p.category, p.resource_name]
		elif info.get("source", "") != "creative" or info.get("bank", "") != "creative" or info.get("made_with", "") != "flavor" \
				or info.get("body", "") != "voice" or Array(info.get("tags", [])) != ["voice", "hum", "drenched", "haunted", "lo-fi"]:
			err = "library metadata: %s" % info
		elif AKFlavor.settings_of(p).is_empty() or AKFlavor.is_stale(p) or AKPatch.macro_names(p)[0] == "" or AKPatch.macro_names(p)[1] == "":
			err = "a promoted sound should keep its knob positions and two named macros: %s" % str(AKPatch.macro_names(p))
	# The same name again: refused, unless replacing; another category sticks.
	if err == "" and lab.promote("Cave Test") != "":
		err = "promoting over an existing sound should need overwrite"
	var id_before := AKPatch.library_id(path)
	if err == "" and lab.promote("cave test", "fx", true) != path:
		err = "promote with overwrite should replace the sound"
	if err == "" and AKPatch.library_id(path) != id_before:
		err = "replacing a sound should keep its library ID: %s -> %s" % [id_before, AKPatch.library_id(path)]
	if err == "" and (ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AKPatch).category != "fx":
		err = "the chosen category should be stored"
	# It is listed on the page (after a separator) and reopens with its knobs.
	if err == "" and not lab._saved_paths.has(path):
		err = "the page's list should include the creative library"
	lab.reset()
	if err == "" and (not lab.open_flavor(path) or lab.settings.body != "voice" or not _near(lab.settings.hum_sing, -0.8)):
		err = "a promoted sound should reopen on the Flavor page"
	# A saved sound promoted unchanged records where it came from.
	if err == "":
		lab._name.text = "from saved"
		var saved := lab.save_patch()
		var q := lab.promote("From Saved", "", true)
		var info := AKPatch.library_info(ResourceLoader.load(q, "", ResourceLoader.CACHE_MODE_IGNORE))
		if info.get("derived_from", "") != AKPatch.library_id(saved):
			err = "promoting a saved sound should record it as derived_from: %s" % info
		DirAccess.remove_absolute(ProjectSettings.globalize_path(saved))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(q))
	# The library lists the folder as its own source and bank, with the tags.
	if err == "":
		var lib := AKPatchLibrary.new()
		lib.user_path = OUT + "library_user.json"
		lib.cache_dir = OUT + "cache"
		lib.project_dirs = [[OUT + "patches/creative/", "creative", "created"]]
		lib.load_all()
		var e := lib.entry_for_path(path)
		if e.is_empty() or e.name != "Cave Test" or e.source != "creative" or e.bank != "creative" or e.category != "fx" \
				or not e.tags.has("haunted") or lib.filter({query = "haunted"}).is_empty():
			err = "the library should list a creative sound under source creative: %s" % str(e)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_done(lab)
	return err


## The kit ships a seed creative library: each sound reopens on the page as it
## was promoted (stale means Flavor's recipes changed: run make_creative_seed.gd).
func test_creative_seed_library() -> String:
	var dir := AKPatchLibrary.CREATIVE_DIR
	var names := ["Cave Dweller", "Haunted Choir", "Struck Glass Marimba", "Grainy Wind", "Soft Pipe", "Funk String",
		"Ghost Piano", "Drowned Bell"]
	for n: String in names:
		var p: AKPatch = ResourceLoader.load(dir + n + ".tres", "", ResourceLoader.CACHE_MODE_IGNORE) if ResourceLoader.exists(dir + n + ".tres") else null
		if p == null:
			return "the creative library is missing %s" % n
		if AKFlavor.settings_of(p).is_empty() or AKPatch.library_info(p).get("source", "") != "creative":
			return "%s should be a Flavor sound in the creative library" % n
		if AKFlavor.is_stale(p):
			return "%s no longer matches its knobs: run addons/audio_kit/tools/make_creative_seed.gd" % n
		if AKPatch.macro_names(p)[0] == "" or AKPatch.macro_names(p)[1] == "" or not AKPatch.CATEGORIES.has(p.category):
			return "%s should have two named macros and a category" % n
	# The Synth page's library browser lists them as their own source.
	var b := AKLibraryBrowser.new()
	b.library.user_path = OUT + "library_user.json"
	b.roots = PackedStringArray(["user://no_library_here"])
	b.refresh()
	b.set_facet("source", "creative")
	var shown := b.shown()
	b.select_path(dir + "Cave Dweller.tres")
	var opened := []
	b.flavor_requested.connect(func(p: String) -> void: opened.append(p))
	if not b._flavor_btn.visible:
		b.free()
		return "a Flavor sound in the library should offer Open in Flavor"
	b._flavor_btn.pressed.emit()
	if opened != [dir + "Cave Dweller.tres"]:
		b.free()
		return "Open in Flavor should ask for the selected sound: %s" % str(opened)
	b.free()
	for n: String in names:
		if not shown.has(dir + n + ".tres"):
			return "the library browser's creative source should list %s: %s" % [n, str(shown)]
	return ""


## The General MIDI bank's first synth pads and effects, kept in the creative library as ordinary patches.
func test_creative_library_keeps_the_first_pads_and_effects() -> String:
	for n: String in ["Glass Sunrise", "Ember Drift", "Neon Boulevard", "Cloister Fog", "Bowed Moonlight", "Chrome Tide", "Seraph Hall", "Lighthouse Sweep",
			"Monsoon Window", "Iron Horizon", "Harp in the Mist", "Bog Mumblers"]:
		var path := AKPatchLibrary.CREATIVE_DIR + n + ".tres"
		var p: AKPatch = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
		if p == null:
			return "the creative library is missing %s" % n
		if p.resource_name != n or not p.category in ["pad", "fx"] or AKPatch.library_info(p).get("source", "") != "creative":
			return "%s should be a pad or an effect in the creative library" % n
		if AKSynth.render_note(p, 60, 0.8, 1.0).peak() < 0.02:
			return "%s is silent" % n
	return ""


## Promoted sounds land in the project's creative folder and are listed beside the kit's
## seeds as one creative library; a promoted name the kit also has replaces the kit's in lists.
func test_promote_lands_in_the_project_and_the_library() -> String:
	var lab := _lab()
	var err := ""
	var kit := AKPatchLibrary.CREATIVE_DIR
	lab.set_settings({body = "bell", haunted = 0.6})
	var mine := lab.promote("Bell Ghost")
	var twin := lab.promote("Cave Dweller")   # the kit has one too
	if not mine.begins_with(OUT + "patches/creative/") or not twin.begins_with(OUT + "patches/creative/") \
			or FileAccess.get_file_as_string(kit + "Cave Dweller.tres").contains("haunted\": 0.6"):
		err = "Promote should write into the project folder and leave the kit's alone: %s %s" % [mine, twin]
	var paths := AKPatchLibrary.creative_paths(OUT + "patches/creative/")
	if err == "" and (not paths.has(mine) or not paths.has(twin) or paths.has(kit + "Cave Dweller.tres") or not paths.has(kit + "Drowned Bell.tres")):
		err = "creative_paths should list yours and the kit's, yours winning a shared name: %s" % str(paths)
	if err == "" and (not lab._saved_paths.has(twin) or lab._saved_paths.has(kit + "Cave Dweller.tres") or not lab._saved_paths.has(kit + "Soft Pipe.tres")):
		err = "the page's menu should list the project's sounds with the kit's seeds"
	if err == "" and lab._saved_paths.has(kit + "Ember Drift.tres"):
		err = "the page's menu should leave out library patches without Flavor's knobs"
	if err == "":
		var b := AKLibraryBrowser.new()
		b.library.user_path = OUT + "library_user.json"
		b.roots = PackedStringArray(["user://no_library_here"])
		b.sources[4] = [OUT + "patches/creative/", "creative-yours"]
		b.refresh()
		b.set_facet("source", "creative")
		var shown := b.shown()
		if not shown.has(mine) or not shown.has(twin) or shown.has(kit + "Cave Dweller.tres") or not shown.has(kit + "Ghost Piano.tres") \
				or shown.size() != 21:
			err = "the browser's creative source should hold the 7 other seeds, the 12 from the General MIDI bank and your 2: %s" % str(shown)
		elif b.library.entry_for_path(mine).origin != "created" or b.library.entry_for_path(kit + "Ghost Piano.tres").origin != "default":
			err = "yours should be origin created, the kit's default"
		else:
			b.select_path(mine)
			if not b._d_info.text.contains("creative library, in your project"):
				err = "the details should say where a creative sound lives: %s" % b._d_info.text
		b.free()
	for p in [mine, twin]:
		if p != "":
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_done(lab)
	return err
