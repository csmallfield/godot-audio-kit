# SPDX-License-Identifier: Apache-2.0
# Sequencer v2, phase 4: linked scenes. A timeline entry that names a scene
# plays that scene's loops over its bars, exactly as painting the scene there
# would, and goes on following the scene when it is edited; unlinking turns it
# into ordinary clips that don't; a clip placed over a block plays there and
# the block resumes; and the Sequencer page links, shows, renames, deletes and
# unlinks blocks through its own controls.
extends RefCounted

const OUT := "user://test_linked_scenes/"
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
		fill.notes.append([t, 24, 1, 0.8])
	var bass := AKLoop.new()
	bass.kind = "synth"
	bass.instrument = load("res://addons/audio_kit/patches/wavetable_bass.tres")
	bass.bars = 2
	bass.notes = [[0, 84, 45, 0.9], [192, 84, 45, 0.8], [384, 84, 52, 0.9], [576, 84, 48, 0.8]]
	for pair in [["beat_a", beat_a], ["beat_b", beat_b], ["fill", fill], ["bass", bass]]:
		var l: AKLoop = pair[1]
		l.resource_name = pair[0]
		var path := OUT + "loops/%s.tres" % pair[0]
		ResourceSaver.save(l, path)
		out[pair[0]] = path
	return out


func _arr(p: Dictionary) -> AKArrangement:
	var a := AKArrangement.new()
	a.tempo = AKTempoMap.make(120.0)
	a.tracks = [{name = "drums"}, {name = "bass", gain_db = -3.0}]
	a.scenes = [{name = "verse", bars = 0.0, clips = {"drums": p.beat_a, "bass": p.bass}}, {name = "break", bars = 0.0, clips = {"drums": p.beat_b}}]
	a.master_fx = [{type = &"dcblock"}, {type = &"limit", ceiling_db = -1.0}]
	return a


func _mix(a: AKArrangement) -> AKBuffer:
	AKArrangement.clear_cache()
	return a.to_song("timeline").render().mix


func _worst(x: AKBuffer, y: AKBuffer) -> float:
	var w := absf(float(x.frames() - y.frames()))
	for i in mini(x.frames(), y.frames()):
		w = maxf(w, absf(x.l[i] - y.l[i]))
	return w


func test_a_block_plays_what_painting_the_scene_would() -> String:
	var p := _loops()
	var a := _arr(p)
	var painted := a.duplicate(true) as AKArrangement
	painted.timeline = painted.painted(0, 0.0, 4.0)
	a.timeline = [{scene = "verse", bar = 0.0, bars = 4.0}]
	if not AKArrangement.is_block(a.timeline[0]) or AKArrangement.is_block(painted.timeline[0]):
		return "which entries are blocks"
	var parts := a.clip_parts(a.timeline[0])
	if parts.size() != 2 or String(parts[0].track) != "drums" or String(parts[1].track) != "bass" or float(parts[1].bars) != 4.0:
		return "a block's parts, one per track the scene plays: %s" % [parts]
	if a.timeline_bars() != 4.0:
		return "the timeline is as long as its block"
	var w := _worst(_mix(a), _mix(painted))
	if w > 1e-6:
		return "a linked block sounds as the painted scene does: differs by %f" % w
	# A scene that isn't there plays nothing, and breaks nothing.
	a.timeline = [{scene = "nowhere", bar = 0.0, bars = 2.0}]
	if not a.clip_parts(a.timeline[0]).is_empty() or _mix(a).peak() > 1e-6:
		return "a block of a missing scene is silent"
	return ""


func test_editing_the_scene_reaches_blocks_but_not_painted_clips() -> String:
	var p := _loops()
	var linked := _arr(p)
	linked.timeline = [{scene = "verse", bar = 0.0, bars = 2.0}, {scene = "verse", bar = 4.0, bars = 2.0}]
	var painted := _arr(p)
	painted.timeline = painted.painted(0, 0.0, 2.0)
	var linked_before := _mix(linked)
	var painted_before := _mix(painted)
	var key_before := linked.key()
	# The verse's drums change to another beat.
	for a: AKArrangement in [linked, painted]:
		var sc := a.scenes.duplicate(true)
		sc[0]["clips"]["drums"] = p.beat_b
		a.scenes = sc
	if linked.key() == key_before:
		return "the arrangement's key follows the scene"
	var linked_after := _mix(linked)
	if _worst(linked_before, linked_after) < 0.01:
		return "editing the scene changes the linked timeline"
	if _worst(painted_before, _mix(painted)) > 1e-6:
		return "a painted timeline keeps what it was painted with"
	# Both blocks follow: the two halves still match each other.
	var worst := 0.0
	for i in 2 * 2 * SR:
		worst = maxf(worst, absf(linked_after.l[i] - linked_after.l[i + 8 * SR]))
	if worst > 1e-4:
		return "every block of the scene follows: the two differ by %f" % worst
	return ""


func test_unlinking_and_placing_over_a_block() -> String:
	var p := _loops()
	var a := _arr(p)
	a.timeline = [{scene = "verse", bar = 0.0, bars = 4.0}]
	var as_block := _mix(a)
	var tl := a.unlinked(0)
	if tl.size() != 2 or AKArrangement.is_block(tl[0]) or String(tl[0].loop) != p.beat_a or String(tl[1].loop) != p.bass or float(tl[1].bars) != 4.0:
		return "unlinked: the scene's clips, as paths: %s" % [tl]
	var u := _arr(p)
	u.timeline = tl
	if _worst(as_block, _mix(u)) > 1e-6:
		return "unlinked clips sound as the block did"
	var sc := u.scenes.duplicate(true)
	sc[0]["clips"]["drums"] = p.beat_b
	u.scenes = sc
	if _worst(as_block, _mix(u)) > 1e-6:
		return "unlinked clips no longer follow the scene"
	# A fill placed over bar 4 of the block plays there; the bass carries on.
	var f := _arr(p)
	f.timeline = [{scene = "verse", bar = 0.0, bars = 4.0}]
	f.timeline = f.with_clip({track = "drums", loop = p.fill, bar = 3.0, bars = 1.0})
	if f.timeline.size() != 2 or not AKArrangement.is_block(f.timeline[0]) or float(f.timeline[0].bars) != 4.0:
		return "placing a clip leaves the block whole: %s" % [f.timeline]
	var ref := _arr(p)
	ref.timeline = ref.painted(0, 0.0, 4.0)
	ref.timeline = ref.with_clip({track = "drums", loop = p.fill, bar = 3.0, bars = 1.0})
	if _worst(_mix(f), _mix(ref)) > 1e-6:
		return "a clip over a block plays in its place there"
	# The rule's fill from phase 2 does the same.
	f.transitions = [{from = "*", to = "*", fill = {"drums": p.fill}}]
	f.timeline = [{scene = "verse", bar = 0.0, bars = 4.0}]
	f.timeline = f.painted_transition(0, 4.0)
	if _worst(_mix(f), _mix(ref)) > 1e-6:
		return "a transition painted over a block"
	return ""


func test_linking_clears_what_was_there() -> String:
	var p := _loops()
	var a := _arr(p)
	a.timeline = [{track = "drums", loop = p.beat_b, bar = 0.0, bars = 8.0, offset_bars = 0.0}, {scene = "break", bar = 2.0, bars = 4.0}]
	var tl := a.linked(0, 3.0, 5.0)
	var blocks := tl.filter(func(c: Dictionary) -> bool: return AKArrangement.is_block(c))
	var names := blocks.map(func(c: Dictionary) -> Array: return [c.scene, float(c.bar), float(c.bars)])
	names.sort()
	if names != [["break", 2.0, 1.0], ["break", 5.0, 1.0], ["verse", 3.0, 2.0]]:
		return "the block there is split around the new one: %s" % [names]
	var drums := tl.filter(func(c: Dictionary) -> bool: return not AKArrangement.is_block(c)).map(func(c: Dictionary) -> Array: return [float(c.bar), float(c.bars)])
	drums.sort()
	if drums != [[0.0, 3.0], [5.0, 3.0]]:
		return "the clip on the scene's track is split too: %s" % [drums]
	if a.timeline.size() != 2:
		return "linking gives a new timeline"
	return ""


func test_the_sequencer_page_links_and_unlinks() -> String:
	var p := _loops()
	var a := _arr(p)
	var lab := AKSequencerLab.new()
	lab.audio_output = false
	_tree().root.add_child(lab)
	lab.set_save_dir(OUT)
	lab.open_arrangement(a)
	var err := ""
	lab.scenes_view.selected_scene = 0
	lab._paint_from.value = 1
	lab._paint_to.value = 4
	lab.link_scene(lab.scenes_view.selected_scene, lab._paint_from.value - 1.0, lab._paint_to.value)
	var tv := lab.timeline_view
	if lab.arrangement.timeline.size() != 1 or not AKArrangement.is_block(lab.arrangement.timeline[0]):
		err = "Link scene adds one block: %s" % [lab.arrangement.timeline]
	elif tv.clip_rects(0).size() != 2 or tv.clip_at(tv.clip_rects(0)[1].get_center()) != 0:
		err = "the block is drawn on both its tracks and either selects it"
	if err == "":
		tv.selected_clip = 0
		tv.selection_changed.emit()
		if not lab._block_row.visible or lab._audio_row.visible or not lab._block_label.text.ends_with("verse"):
			err = "the linked scene's row shows for a block"
	if err == "":
		# Renaming the scene takes its block along.
		lab.set_scene(0, "name", "chorus")
		if String(lab.arrangement.timeline[0].scene) != "chorus" or tv.clip_rects(0).size() != 2:
			err = "a renamed scene keeps its block: %s" % [lab.arrangement.timeline]
	if err == "":
		# Emptying a cell of the scene takes that track out of the block at once.
		lab.scenes_view.set_cell(0, 1, "")
		if tv.clip_rects(0).size() != 1:
			err = "the block follows the scene's cells"
		lab.undo_last()
	if err == "":
		# Go to scene, from the block.
		lab._views.current_tab = 1
		lab.edit_clip(0)
		if lab._views.current_tab != 0 or lab.scenes_view.selected_scene != 0:
			err = "double-clicking a block shows its scene"
	if err == "":
		lab.unlink_clip(0)
		if lab.arrangement.timeline.size() != 2 or AKArrangement.is_block(lab.arrangement.timeline[0]):
			err = "Unlink makes ordinary clips: %s" % [lab.arrangement.timeline]
		lab.undo_last()
		if lab.arrangement.timeline.size() != 1 or not AKArrangement.is_block(lab.arrangement.timeline[0]):
			err = "undo links it again"
	if err == "":
		lab.arrangement.resource_name = "linked_test"
		var path := lab.save_arrangement()
		var back := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AKArrangement
		if back == null or back.timeline.size() != 1 or String(back.timeline[0].get("scene", "")) != "chorus":
			err = "saved and loaded: %s" % [back.timeline if back else null]
	if err == "" and AKLive.available():
		lab.play_timeline(0.0)
		var live := lab.live.render_playing(roundi(8.0 * SR))
		lab.stop()
		var baked: AKBuffer = lab.arrangement.to_song("timeline").render().mix
		var se := 0.0
		var ss := 0.0
		for i in mini(live.frames(), baked.frames()):
			se += (live.l[i] - baked.l[i]) * (live.l[i] - baked.l[i])
			ss += baked.l[i] * baked.l[i]
		var snr := 10.0 * log(ss / maxf(se, 1e-30)) / log(10.0)
		print("        linked scenes: timeline live vs baked SNR %.1f dB" % snr)
		if snr < 90.0:
			err = "live vs baked: %.1f dB" % snr
	if err == "":
		# Deleting the scene takes its blocks with it.
		lab.delete_scene(0)
		if not lab.arrangement.timeline.is_empty():
			err = "a deleted scene's blocks go too: %s" % [lab.arrangement.timeline]
	lab.stop()
	lab.queue_free()
	return err
