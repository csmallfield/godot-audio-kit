# SPDX-License-Identifier: Apache-2.0
## The Sound Lab's Sequencer tab: arrange loops on tracks, as scenes a game
## switches between and as a timeline for a fixed piece, both compiled to
## the same kind of AKSong, so either plays live or bakes.
##
##   Left       the project's loops: pick one, then click a scene cell or an
##              empty stretch of a track to place it
##   Transport  name, New, open, Save; Play, Stop, a loop range; tempo and
##              meter; where the music is; when a scene switch lands (bar,
##              beat, or the end of the scene)
##   Scenes     a column per scene, a cell per track; click a scene to launch
##              it; Paint writes a scene's clips across a bar range of the
##              timeline
##   Timeline   clips on tracks, markers naming the sections; drag to move,
##              lengthen, trim; Alt-drag copies
##   Mixer      a strip per track (meter, level, pan, send, mute, solo,
##              intensity range, insert effects) and the master (meter,
##              intensity, the shared reverb, the master chain)
##   Tracks     add, rename, reorder, delete
##   Export     Bake (the timeline or the selected scene), Stems (a WAV per
##              track), Save as song, Cue sheet
##
## Every edit is undoable and joins the editor's history. Double-click a
## clip or cell to edit its loop in the Loops tab with the rest playing
## around it. Arrangements save to res://audio/arrangements/<name>.tres.
@tool
class_name AKSequencerLab
extends HSplitContainer

## Edit this loop in the Loops tab, with `context` (other loops) around it at `bpm`.
signal open_loop(path: String, context: Array, bpm: float)
## The arrangement's tempo (the Loops tab follows it).
signal tempo_changed(bpm: float)

const SAVE_DIR := "res://audio/"
const QUANTIZE := ["bar", "beat", "section"]
const QUANTIZE_LABELS := ["next bar", "next beat", "end of scene"]

var arrangement: AKArrangement
var arrangement_path := ""
var save_dir := SAVE_DIR
var undo: Object
var loops: AKLoopBrowser
## The project's and the kit's sounds, beside the loops: what an audio clip plays.
var sounds: AKSoundBrowser
var audition_player: AudioStreamPlayer
var scenes_view: AKSceneGrid
var timeline_view: AKTimelineView
var live: AKLive
var player: AudioStreamPlayer
## "scenes" or "timeline": what's playing (or "" when stopped).
var playing := ""
## The song playing (a copy the sequencer updates in place on edits).
var song: AKSong
var quantize := "bar"
var loop_range := false
var range_from := 0.0
var range_to := 4.0
var last_saved := ""

var _own_undo: UndoRedo
var _status: Label
var _name: LineEdit
var _arr_list: OptionButton
var _arr_paths: Array = []
var _tempo: SpinBox
var _meter: SpinBox
var _pos: Label
var _views: TabContainer
var _scene_name: LineEdit
var _scene_bars: SpinBox
var _paint_from: SpinBox
var _paint_to: SpinBox
var _marker_name: LineEdit
var _tracks_box: VBoxContainer
var _pending: Label
var _quiet := false
var _play_origin_bar := 0.0
var _last_props: Array = []
var mixer: AKMixerView

# Recording (docs/plans/recording.md): play along on a MIDI keyboard into a
# take on the armed track.
## The track a take goes on ("" = none armed).
var armed_track := ""
## What the take plays (an AKPatch, AKKit or AKSample); null = the armed
## track's own instrument (the loop of its clip at the playhead).
var record_with: Resource
## Bars of clicks before the music starts.
var count_in_bars := 1
## With Loop bars on, recording goes round the range: "overdub" layers each
## pass onto the take, "replace" keeps the last pass played.
var cycle_mode := "overdub"
var recording := false
## The keyboard, the monitoring, the metronome and the recorder.
var along: AKPlayAlong
## A metronome while recording.
var click: bool:
	get: return along.click
	set(v): along.click = v
## Notes are placed this much earlier than heard (ms).
var latency_ms: float:
	get: return along.latency_ms
	set(v): along.latency_ms = v
## The mixer frame a note was heard at; tests replace it.
var clock: Callable:
	get: return along.clock
	set(v): along.clock = v
## Off: arming doesn't open the OS's MIDI inputs (tests, headless).
var open_midi: bool:
	get: return along.open_midi
	set(v): along.open_midi = v
var recorder: AKRecorder:
	get: return along.recorder
## The file of the last take recorded.
var last_take := ""
var _rec_with: OptionButton
var _rec_with_items: Array = []
var _rec_btn: Button
var _rec_devices: Label
var _take_menu: OptionButton
var _audio_row: HBoxContainer
var _block_row: HBoxContainer
var _block_label: Label
var _trans_box: VBoxContainer
var _trans_paint: SpinBox
var _game_box: VBoxContainer
const LEAVE := ["", "bar", "section", "beat", "now"]
const LEAVE_LABELS := ["as asked", "next bar", "end of scene", "next beat", "now"]
var _lane_menu: OptionButton
var _lane_targets: Array = []
var _audio_ctl := {}
var _take_paths: Array = []
var _cycle: Dictionary = {}       # while cycle recording: {from, bars}
var _preview_at := -1.0
var _preview_pass := -1


func _init() -> void:
	name = "Sequencer"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_own_undo = UndoRedo.new()
	undo = _own_undo
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		undo = Engine.get_singleton(&"EditorInterface").call(&"get_editor_undo_redo")
	player = AudioStreamPlayer.new()
	add_child(player)
	if AKLive.available():
		live = AKLive.new()
		live.lookahead_s = 0.3
		player.stream = live.stream
		live.section_started.connect(_on_section_started)
	along = AKPlayAlong.new()
	along.live = live
	along.note_taken.connect(func() -> void:
		if not _cycle.is_empty():
			_preview_at = 0.15)
	along.view = self
	add_child(along)
	_build()
	new_arrangement()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _own_undo:
		_own_undo.free()


## Off: nothing is sent to the speakers (tests pull the live stream
## themselves with render_playing).
var audio_output := true


func _ready() -> void:
	_start_output()


## The live stream plays through `player` from the first Play on.
func _start_output() -> void:
	if live and audio_output and is_inside_tree() and not player.playing:
		player.play()


func _process(delta: float) -> void:
	if live:
		live.update()
		if recording and not _cycle.is_empty():
			_cycle_tick(delta)
	if playing != "" and is_visible_in_tree():
		_show_position()
		if live and mixer.is_visible_in_tree():
			mixer.set_levels(live.levels())


func set_save_dir(dir: String) -> void:
	save_dir = dir if dir.ends_with("/") else dir + "/"
	loops.folders = [save_dir + "loops/"]
	loops.refresh()
	if sounds:
		sounds.project_dir = save_dir
		sounds.refresh()
	_fill_arrangements()


# ------------------------------------------------------------------ documents

## Start a new arrangement: three tracks (drums, bass, chords), one scene, 120 bpm.
func new_arrangement() -> AKArrangement:
	var a := AKArrangement.new()
	a.resource_name = "new_arrangement"
	a.tempo = AKTempoMap.make(120.0)
	a.tracks = [{name = "drums"}, {name = "bass"}, {name = "chords"}]
	a.scenes = [{name = "scene 1", bars = 0.0, clips = {}}]
	arrangement_path = ""
	_set_arrangement(a)
	_say("New arrangement: pick a loop on the left, then click a scene cell or a track in the timeline.")
	return a


func open_arrangement(v: Variant) -> AKArrangement:
	var a: AKArrangement = v if v is AKArrangement else (ResourceLoader.load(String(v), "", ResourceLoader.CACHE_MODE_REUSE) as AKArrangement if ResourceLoader.exists(String(v)) else null)
	if a == null:
		_say("Not an arrangement: %s" % v)
		return null
	arrangement_path = a.resource_path
	_set_arrangement(a)
	_say("Arrangement: %s" % arrangement_path)
	return a


## Import an Auxy project ("Export for Bitwig Studio", .axbw): its loops,
## drum kits, stems and an arrangement go under save_dir, then it opens.
## See AKAuxy.
func import_auxy(path: String, options := {}) -> AKArrangement:
	var res := AKAuxy.import_file(path, save_dir, options)
	if not res.ok:
		_say("Auxy import failed: %s" % res.error)
		return null
	loops.refresh()
	_fill_arrangements()
	open_arrangement(res.arrangement)
	var msg := "Imported %s: %d tracks, %d loops, %d scenes, %d bars, %d stems" % [path.get_file(), res.arrangement.tracks.size(),
		res.loops.size(), res.arrangement.scenes.size(), int(res.arrangement.length_bars), res.stems.size()]
	if not res.warnings.is_empty():
		msg += " (%d warnings: %s)" % [res.warnings.size(), "; ".join(res.warnings)]
	_say(msg)
	return res.arrangement


## Cut an Auxy drum kit's own sounds from a pad test (.axbw: one hit per
## pad, in order) into samples and a kit (save_dir/kits/auxy_<kit>.tres),
## which later Auxy imports on that kit play. See AKAuxy.kit_from_pads.
func make_auxy_kit(path: String, options := {}) -> AKKit:
	var res := AKAuxy.kit_from_pads(path, save_dir, options)
	if not res.ok:
		_say("Auxy pad kit failed: %s" % res.error)
		return null
	var msg := "Made %s from %s: %d pads (%s); Auxy imports on this kit now play it" % [res.path, path.get_file(), res.pads.size(),
		", ".join(res.pads.map(func(p: Dictionary) -> String: return "%s %.2fs" % [p.name, p.length_s]))]
	if not res.warnings.is_empty():
		msg += " (%d warnings: %s)" % [res.warnings.size(), "; ".join(res.warnings)]
	_say(msg)
	return res.kit


func _pick_auxy(pad_test := false) -> void:
	var d := FileDialog.new()
	d.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.filters = PackedStringArray(["*.axbw ; Auxy \"Export for Bitwig Studio\""])
	d.title = "Pick an Auxy pad test (one hit per pad)" if pad_test else "Import an Auxy project"
	d.file_selected.connect(func(p: String) -> void:
		if pad_test:
			make_auxy_kit(p)
		else:
			import_auxy(p)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered_ratio(0.6)


func save_arrangement() -> String:
	var base := _name.text.strip_edges().validate_filename()
	if base == "":
		base = "arrangement"
	var path := save_dir + "arrangements/" + base + ".tres"
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	arrangement.resource_name = base
	if ResourceSaver.save(arrangement, path) != OK:
		_say("Couldn't save %s" % path)
		return ""
	if arrangement.resource_path != path:
		arrangement.take_over_path(path)
	arrangement_path = path
	last_saved = path
	AK.refresh_editor_files()
	_fill_arrangements()
	_say("Saved %s" % path)
	return path


# ------------------------------------------------------------------ editing (undoable)

## One undoable edit of the arrangement's properties; `merge` joins a
## slider drag's steps into one.
func commit(props: Dictionary, label: String, merge := false) -> void:
	var a := arrangement
	var action := "Sequencer: " + label
	var mode := UndoRedo.MERGE_ENDS if merge else UndoRedo.MERGE_DISABLE
	_last_props = props.keys()
	if undo == null:
		for k in props:
			a.set(k, props[k])
		_after_edit()
	elif undo is UndoRedo:
		undo.create_action(action, mode)
		for k in props:
			undo.add_do_property(a, k, props[k])
			undo.add_undo_property(a, k, _copy(a.get(k)))
		undo.add_do_method(_after_edit)
		undo.add_undo_method(_after_edit)
		undo.commit_action()
	else:
		undo.call(&"create_action", action, mode, a)
		for k in props:
			undo.call(&"add_do_property", a, k, props[k])
			undo.call(&"add_undo_property", a, k, _copy(a.get(k)))
		undo.call(&"add_do_method", self, &"_after_edit")
		undo.call(&"add_undo_method", self, &"_after_edit")
		undo.call(&"commit_action")


func undo_last() -> void:
	if undo is UndoRedo:
		undo.undo()


func redo_last() -> void:
	if undo is UndoRedo:
		undo.redo()


func add_track(track_name := "") -> void:
	var t := _typed(arrangement.tracks)
	var n := track_name if track_name != "" else "track %d" % (t.size() + 1)
	while arrangement.track_index(n) >= 0:
		n += "+"
	t.append({name = n})
	commit({tracks = t}, "Add track")


## Rename a track; its clips and scene cells follow.
func rename_track(ti: int, new_name: String) -> void:
	new_name = new_name.strip_edges()
	var old := String(arrangement.tracks[ti].get("name", ""))
	if new_name == "" or new_name == old or arrangement.track_index(new_name) >= 0:
		return
	var t := _typed(arrangement.tracks)
	t[ti]["name"] = new_name
	if armed_track == old:
		armed_track = new_name
	var tl := _typed(arrangement.timeline)
	for c in tl:
		if String(c.get("track", "")) == old:
			c["track"] = new_name
	var sc := _typed(arrangement.scenes)
	for s in sc:
		var clips: Dictionary = s.get("clips", {})
		for k in clips.keys():
			if String(k) == old:
				clips[new_name] = clips[k]
				clips.erase(k)
	# Lanes and parameter links that name the track follow it.
	var au := _typed(arrangement.automation)
	for a in au:
		if String(a.get("target", "")).begins_with(old + "."):
			a["target"] = new_name + String(a.target).substr(old.length())
	var ps := _params_copy()
	for p in ps:
		for l: Dictionary in p.get("links", []):
			if String(l.get("target", "")).begins_with(old + "."):
				l["target"] = new_name + String(l.target).substr(old.length())
	if timeline_view.lane_target.begins_with(old + "."):
		timeline_view.lane_target = new_name + timeline_view.lane_target.substr(old.length())
	commit({tracks = t, timeline = tl, scenes = sc, automation = au, parameters = ps}, "Rename track")


func move_track(ti: int, by: int) -> void:
	var j := ti + by
	if j < 0 or j >= arrangement.tracks.size():
		return
	var t := _typed(arrangement.tracks)
	var x: Dictionary = t[ti]
	t[ti] = t[j]
	t[j] = x
	commit({tracks = t}, "Move track")


## Delete a track with its clips.
func delete_track(ti: int) -> void:
	var n := String(arrangement.tracks[ti].get("name", ""))
	var t := _typed(arrangement.tracks)
	t.remove_at(ti)
	var tl := _typed(arrangement.timeline).filter(func(c: Dictionary) -> bool: return String(c.get("track", "")) != n)
	var tl2: Array[Dictionary] = []
	tl2.assign(tl)
	var sc := _typed(arrangement.scenes)
	for s in sc:
		var clips: Dictionary = s.get("clips", {})
		clips.erase(n)
		clips.erase(StringName(n))
	var au: Array[Dictionary] = []
	au.assign(_typed(arrangement.automation).filter(func(a: Dictionary) -> bool: return not String(a.get("target", "")).begins_with(n + ".")))
	if timeline_view.lane_target.begins_with(n + "."):
		timeline_view.lane_target = ""
	commit({tracks = t, timeline = tl2, scenes = sc, automation = au}, "Delete track")


## Give a track an instrument of its own (a kit, a patch or a sample: its
## path), played by every loop of that kind on the track in place of the
## loop's; "" takes it away.
func set_track_instrument(ti: int, path: String) -> void:
	var t := _typed(arrangement.tracks)
	if path == "":
		t[ti].erase("instrument")
	else:
		t[ti]["instrument"] = path
	commit({tracks = t}, "Track instrument")


# ------------------------------------------------------------------ automation

## Show an automation lane under the timeline's tracks ("" hides it): a
## target from AKArrangement.automation_targets, e.g. "bass.gain_db".
func show_lane(target: String) -> void:
	timeline_view.lane_target = target
	_sync_lanes()


## Put a point on a lane: `value` at `bar` (a point already there moves).
func set_lane_point(target: String, bar: float, value: float) -> void:
	var au := _typed(arrangement.automation)
	var i := arrangement.automation_index(target)
	if i < 0:
		au.append({target = target, points = []})
		i = au.size() - 1
	var pts: Array = (au[i].get("points", []) as Array).duplicate(true)
	var at := -1
	for k in pts.size():
		if absf(float(pts[k][0]) - bar) < 1e-4:
			at = k
	if at >= 0:
		pts[at][1] = value
	else:
		pts.append([maxf(0.0, bar), value])
	pts.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	au[i]["points"] = pts
	commit({automation = au}, "Automation point")


## Take a lane away: the track's own setting plays again.
func clear_lane(target: String) -> void:
	var au: Array[Dictionary] = []
	au.assign(_typed(arrangement.automation).filter(func(a: Dictionary) -> bool: return String(a.get("target", "")) != target))
	if au.size() != arrangement.automation.size():
		commit({automation = au}, "Clear automation lane")


## The lane menu: none, then everything a lane can move (a dot on those that
## have one).
func _sync_lanes() -> void:
	if _lane_menu == null or arrangement == null:
		return
	_lane_menu.clear()
	_lane_targets = [""]
	_lane_menu.add_item("automation: none")
	for t: Dictionary in arrangement.automation_targets():
		_lane_menu.add_item("%s%s" % ["● " if arrangement.automation_index(String(t.target)) >= 0 else "", t.label])
		_lane_targets.append(String(t.target))
	_lane_menu.select(maxi(0, _lane_targets.find(timeline_view.lane_target)))


func add_scene(scene_name := "") -> void:
	var sc := _typed(arrangement.scenes)
	var n := scene_name if scene_name != "" else "scene %d" % (sc.size() + 1)
	while arrangement.scene_index(n) >= 0:
		n += "+"
	sc.append({name = n, bars = 0.0, clips = {}})
	scenes_view.selected_scene = sc.size() - 1
	commit({scenes = sc}, "Add scene")


func set_scene(si: int, key: String, value: Variant) -> void:
	if si < 0 or si >= arrangement.scenes.size():
		return
	var sc := _typed(arrangement.scenes)
	var props := {}
	if key == "name":
		# The scene's linked blocks, transitions and parameter rules follow its name.
		var old := String(sc[si].get("name", ""))
		var tl := _typed(arrangement.timeline)
		for c in tl:
			if AKArrangement.is_block(c) and String(c.scene) == old:
				c["scene"] = value
		props["timeline"] = tl
		var tr := _typed(arrangement.transitions)
		for r in tr:
			for end: String in ["from", "to"]:
				if String(r.get(end, "")) == old:
					r[end] = value
		props["transitions"] = tr
		var ps := _typed(arrangement.parameters)
		for p in ps:
			var rules: Array = (p.get("scenes", []) as Array).duplicate(true)
			for rule: Dictionary in rules:
				if String(rule.get("scene", "")) == old:
					rule["scene"] = value
			p["scenes"] = rules
		props["parameters"] = ps
	sc[si][key] = value
	props["scenes"] = sc
	commit(props, "Scene " + key)


func delete_scene(si: int) -> void:
	var sc := _typed(arrangement.scenes)
	var gone := String(sc[si].get("name", ""))
	sc.remove_at(si)
	scenes_view.selected_scene = -1
	# Its linked blocks go with it (unlink one first to keep its clips).
	var tl := _typed(arrangement.timeline).filter(func(c: Dictionary) -> bool: return not (AKArrangement.is_block(c) and String(c.scene) == gone))
	commit({scenes = sc, timeline = tl}, "Delete scene")


## Link scene `si` across bars [from_bar, to_bar) of the timeline: a block
## that plays the scene there and follows every later change to it.
func link_scene(si: int, from_bar: float, to_bar: float) -> void:
	if si < 0 or si >= arrangement.scenes.size() or to_bar <= from_bar:
		return
	var tl := arrangement.linked(si, from_bar, to_bar)
	timeline_view.selected_clip = tl.size() - 1
	commit({timeline = tl}, "Link scene")
	_say("Linked scene %s into bars %d to %d: edit the scene and the timeline follows" % [arrangement.scenes[si].get("name", ""), int(from_bar) + 1, int(to_bar)])


## Turn the linked block at timeline index `ci` into ordinary clips.
func unlink_clip(ci: int) -> void:
	if ci < 0 or ci >= arrangement.timeline.size() or not AKArrangement.is_block(arrangement.timeline[ci]):
		return
	timeline_view.selected_clip = -1
	commit({timeline = arrangement.unlinked(ci)}, "Unlink scene")
	_say("Unlinked: these are ordinary clips now, and no longer follow the scene")


## Write scene `si`'s clips across bars [from_bar, to_bar) of the timeline.
func paint_scene(si: int, from_bar: float, to_bar: float) -> void:
	if si < 0 or to_bar <= from_bar:
		return
	commit({timeline = arrangement.painted(si, from_bar, to_bar)}, "Paint scene")


func add_marker(marker_name: String, bar: float) -> void:
	var ms := _typed(arrangement.markers)
	ms.append({name = marker_name, bar = bar})
	commit({markers = ms}, "Add marker")


func rename_marker(mi: int, marker_name: String) -> void:
	if mi < 0 or mi >= arrangement.markers.size() or marker_name.strip_edges() == "":
		return
	var ms := _typed(arrangement.markers)
	ms[mi]["name"] = marker_name.strip_edges()
	commit({markers = ms}, "Rename marker")


func set_tempo(bpm: float, beats_per_bar := -1) -> void:
	var t: AKTempoMap = arrangement.tempo.duplicate()
	t.bpm = clampf(bpm, 20.0, 400.0)
	if beats_per_bar > 0:
		t.beats_per_bar = beats_per_bar
	commit({tempo = t}, "Tempo")


## The loop picked in the browser, placed by the next click on a cell or track.
func pick_loop(path: String) -> void:
	scenes_view.pending_loop = path
	timeline_view.pending_loop = path
	if _pending:
		_pending.text = "placing: " + path.get_file().get_basename().trim_suffix(".sample") if path != "" else ""


## The sound picked in the Sounds list, placed by the next click as an audio clip.
func pick_sound(path: String) -> void:
	var src := audio_source(path)
	if src == "":
		_say("Can't read %s as a sound" % path.get_file())
		return
	pick_loop(src)


## What an audio clip of the sound at `path` holds. For a .wav/.aif/.ogg that is
## the AKSample saved beside it (made now if it isn't there: kick.wav ->
## kick.sample.tres), which holds the decoded sound, so a game plays the clip
## without the file. An AKSample or a kit-made sound is its own path. "" when
## `path` isn't a sound.
func audio_source(path: String) -> String:
	if AKAudioFile.is_audio_ext(path.get_extension()):
		var beside := path.get_basename() + ".sample.tres"
		if ResourceLoader.exists(beside):
			return beside
		var s := AKSoundBrowser.sample_for(path)
		if s == null:
			return ""
		var det := AKLoopLab.detect_root(s)   # for when it's also played as an instrument
		if det >= 0 and s.root_note == 60.0:
			s.root_note = det
		if not path.begins_with("res://") or ResourceSaver.save(s, beside) != OK:
			return path   # outside the project: read from the file each time
		s.take_over_path(beside)
		AK.refresh_editor_files()
		sounds.rescan()
		return beside
	return path if AKArrangement.sample_of(path) != null else ""


## Put a sound on a track of the timeline at `bar` (as long as the sound, in
## whole bars), as dropping its file there does. Returns the clip's index, or -1.
func place_audio(path: String, track: String, bar: float) -> int:
	var src := audio_source(path)
	if src == "" or arrangement.track_index(track) < 0:
		_say("Can't place %s" % path.get_file())
		return -1
	var ci := timeline_view.place_clip(track, src, maxf(0.0, bar))
	_say("Audio clip %s on %s at bar %s" % [path.get_file(), track, str(snappedf(bar + 1.0, 0.01))])
	return ci


## Set (or with null, clear) a key of a timeline clip: an audio clip's gain_db,
## fade_in_s, fade_out_s, start_s or repeat.
func set_clip(ci: int, key: String, value: Variant) -> void:
	if ci < 0 or ci >= arrangement.timeline.size():
		return
	var tl := _typed(arrangement.timeline)
	if value == null:
		tl[ci].erase(key)
	else:
		tl[ci][key] = value
	commit({timeline = tl}, "Clip " + key)


# ------------------------------------------------------------------ game parameters

func _params_copy() -> Array[Dictionary]:
	return _typed(arrangement.parameters)


## Add a parameter a game can set (0 to 1 until changed). Returns its index.
func add_parameter(parameter_name := "") -> int:
	var ps := _params_copy()
	var n := parameter_name.strip_edges() if parameter_name.strip_edges() != "" else "param %d" % (ps.size() + 1)
	while arrangement.parameter_index(n) >= 0:
		n += "+"
	ps.append({name = n, min = 0.0, max = 1.0, default = 0.0, links = [], scenes = []})
	commit({parameters = ps}, "Add parameter")
	return ps.size() - 1


func delete_parameter(pi: int) -> void:
	if pi < 0 or pi >= arrangement.parameters.size():
		return
	var ps := _params_copy()
	var vals := arrangement.parameter_values.duplicate()
	vals.erase(String(ps[pi].get("name", "")))
	ps.remove_at(pi)
	commit({parameters = ps, parameter_values = vals}, "Delete parameter")


## Set a parameter's name, min, max or default.
func set_parameter_key(pi: int, key: String, value: Variant) -> void:
	if pi < 0 or pi >= arrangement.parameters.size():
		return
	var ps := _params_copy()
	var props := {}
	if key == "name":
		var n := String(value).strip_edges()
		if n == "" or (arrangement.parameter_index(n) >= 0 and arrangement.parameter_index(n) != pi):
			_say("A parameter needs a name of its own")
			return
		var vals := arrangement.parameter_values.duplicate()
		var old := String(ps[pi].get("name", ""))
		if vals.has(old):
			vals[n] = vals[old]
			vals.erase(old)
		props["parameter_values"] = vals
		value = n
	ps[pi][key] = value
	props["parameters"] = ps
	commit(props, "Parameter " + key)


## Link a parameter to a track's level or an effect setting (AKArrangement.link_targets).
func add_link(pi: int, target := "", at_min := -18.0, at_max := 0.0) -> int:
	if pi < 0 or pi >= arrangement.parameters.size():
		return -1
	var ps := _params_copy()
	var links: Array = (ps[pi].get("links", []) as Array).duplicate(true)
	var t := target
	if t == "":
		var all := arrangement.link_targets()
		t = String(all[0].target) if not all.is_empty() else ""
	links.append({target = t, at_min = at_min, at_max = at_max})
	ps[pi]["links"] = links
	commit({parameters = ps}, "Add link")
	return links.size() - 1


## Set a link's target, at_min or at_max (null deletes the link).
func set_link(pi: int, li: int, key: String, value: Variant) -> void:
	if pi < 0 or pi >= arrangement.parameters.size():
		return
	var ps := _params_copy()
	var links: Array = (ps[pi].get("links", []) as Array).duplicate(true)
	if li < 0 or li >= links.size():
		return
	if value == null:
		links.remove_at(li)
	else:
		links[li][key] = value
	ps[pi]["links"] = links
	commit({parameters = ps}, "Link " + key)


## Have a parameter play `scene` while it is at or above `above`.
func add_scene_rule(pi: int, above := 0.0, scene := "") -> int:
	if pi < 0 or pi >= arrangement.parameters.size() or arrangement.scenes.is_empty():
		return -1
	var ps := _params_copy()
	var rules: Array = (ps[pi].get("scenes", []) as Array).duplicate(true)
	rules.append({above = above, scene = scene if scene != "" else String(arrangement.scenes[0].get("name", ""))})
	ps[pi]["scenes"] = rules
	commit({parameters = ps}, "Add scene rule")
	return rules.size() - 1


## Set a scene rule's above or scene (null deletes it).
func set_scene_rule(pi: int, si: int, key: String, value: Variant) -> void:
	if pi < 0 or pi >= arrangement.parameters.size():
		return
	var ps := _params_copy()
	var rules: Array = (ps[pi].get("scenes", []) as Array).duplicate(true)
	if si < 0 or si >= rules.size():
		return
	if value == null:
		rules.remove_at(si)
	else:
		rules[si][key] = value
	ps[pi]["scenes"] = rules
	commit({parameters = ps}, "Scene rule " + key)


## Rehearse a parameter: set its value as a game would. The music playing
## follows at once; the value is also what a bake is made at.
func set_parameter(parameter_name: String, value: float) -> void:
	if arrangement.parameter_index(parameter_name) < 0:
		return
	var vals := arrangement.parameter_values.duplicate()
	vals[parameter_name] = value
	commit({parameter_values = vals}, "Parameter value", true)


func _build_game() -> void:
	if _game_box == null or arrangement == null:
		return
	for c in _game_box.get_children():
		_game_box.remove_child(c)
		c.queue_free()
	if arrangement.parameters.is_empty():
		var hint := Label.new()
		hint.text = "No parameters. A parameter is a number your game sets while the music plays (speed, danger, health): link it to a track's level or an effect's setting, or have it choose the scene."
		hint.modulate = Color(0.7, 0.7, 0.7)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_game_box.add_child(hint)
	var targets := arrangement.link_targets()
	for pi in arrangement.parameters.size():
		var p: Dictionary = arrangement.parameters[pi]
		var pname := String(p.get("name", ""))
		var box := VBoxContainer.new()
		box.name = "param_%d" % pi
		_game_box.add_child(box)
		var row := HFlowContainer.new()
		box.add_child(row)
		var ne := LineEdit.new()
		ne.name = "name"
		ne.text = pname
		ne.custom_minimum_size = AKUiScale.px(110, 0)
		ne.tooltip_text = "The name a game uses: $Music.set_parameter(\"%s\", value)" % pname
		ne.text_submitted.connect(func(t: String) -> void: set_parameter_key(pi, "name", t))
		row.add_child(ne)
		for spec: Array in [["min", "from"], ["max", "to"], ["default", "starts at"]]:
			var key: String = spec[0]
			var sp := _spin(row, spec[1], float(p.get(key, 0.0)), -100000, 100000, 0.01, func(v: float) -> void: set_parameter_key(pi, key, v))
			sp.name = key
			sp.custom_minimum_size = AKUiScale.px(76, 0)
		var lo := float(p.get("min", 0.0))
		var hi := float(p.get("max", 1.0))
		var vl := Label.new()
		vl.text = "  Try it:"
		row.add_child(vl)
		var sl := HSlider.new()
		sl.name = "value"
		sl.min_value = minf(lo, hi)
		sl.max_value = maxf(lo, hi)
		sl.step = absf(hi - lo) / 200.0 if hi != lo else 0.01
		sl.value = arrangement.parameter_value(pname)
		sl.custom_minimum_size = AKUiScale.px(220, 0)
		sl.tooltip_text = "Move it as the game would: the music playing follows. Where you leave it is what a bake uses."
		row.add_child(sl)
		var vt := Label.new()
		vt.name = "value_text"
		vt.text = "%.2f" % sl.value
		vt.custom_minimum_size = AKUiScale.px(44, 0)
		row.add_child(vt)
		sl.value_changed.connect(func(v: float) -> void:
			vt.text = "%.2f" % v
			set_parameter(pname, v))
		_button(row, "x", func() -> void: delete_parameter(pi)).tooltip_text = "Delete this parameter"
		var links: Array = p.get("links", [])
		for li in links.size():
			var l: Dictionary = links[li]
			var lrow := HFlowContainer.new()
			lrow.name = "link_%d" % li
			box.add_child(lrow)
			var ml := Label.new()
			ml.text = "      moves"
			lrow.add_child(ml)
			var ob := OptionButton.new()
			ob.name = "target"
			var sel := -1
			for ti in targets.size():
				ob.add_item(String(targets[ti].label))
				if String(targets[ti].target) == String(l.get("target", "")):
					sel = ti
			if sel < 0:
				ob.add_item("(missing) " + String(l.get("target", "")))
				sel = ob.item_count - 1
			ob.select(sel)
			ob.item_selected.connect(func(i: int) -> void:
				if i < targets.size():
					set_link(pi, li, "target", String(targets[i].target)))
			lrow.add_child(ob)
			var a := _spin(lrow, "from", float(l.get("at_min", 0.0)), -100000, 100000, 0.01, func(v: float) -> void: set_link(pi, li, "at_min", v))
			a.name = "at_min"
			a.tooltip_text = "Its value when the parameter is at its lowest"
			a.custom_minimum_size = AKUiScale.px(90, 0)
			var b := _spin(lrow, "to", float(l.get("at_max", 0.0)), -100000, 100000, 0.01, func(v: float) -> void: set_link(pi, li, "at_max", v))
			b.name = "at_max"
			b.tooltip_text = "Its value when the parameter is at its highest"
			b.custom_minimum_size = AKUiScale.px(90, 0)
			_button(lrow, "x", func() -> void: set_link(pi, li, "target", null)).tooltip_text = "Remove this link"
		var rules: Array = p.get("scenes", [])
		var snames := arrangement.scene_names()
		for si in rules.size():
			var r: Dictionary = rules[si]
			var srow := HFlowContainer.new()
			srow.name = "scene_%d" % si
			box.add_child(srow)
			var ab := _spin(srow, "      at or above", float(r.get("above", 0.0)), -100000, 100000, 0.01, func(v: float) -> void: set_scene_rule(pi, si, "above", v))
			ab.name = "above"
			ab.custom_minimum_size = AKUiScale.px(76, 0)
			var pl := Label.new()
			pl.text = "plays"
			srow.add_child(pl)
			var so := OptionButton.new()
			so.name = "scene"
			for sn in snames:
				so.add_item(String(sn))
			so.select(maxi(0, snames.find(String(r.get("scene", "")))))
			so.item_selected.connect(func(i: int) -> void: set_scene_rule(pi, si, "scene", String(snames[i])))
			srow.add_child(so)
			_button(srow, "x", func() -> void: set_scene_rule(pi, si, "scene", null)).tooltip_text = "Remove this rule"
		var arow := HFlowContainer.new()
		box.add_child(arow)
		var pad := Label.new()
		pad.text = "     "
		arow.add_child(pad)
		_button(arow, "+ Link", func() -> void: add_link(pi)).tooltip_text = "Have this parameter move a track's level or a setting of one of its effects"
		_button(arow, "+ Scene", func() -> void: add_scene_rule(pi)).tooltip_text = "Have this parameter choose the scene: each rule plays its scene while the value is at or above its number"
		box.add_child(HSeparator.new())


# ------------------------------------------------------------------ transitions

## Add a rule for moving between scenes (from any to any until set).
func add_transition(from := "*", to := "*") -> int:
	var tr := _typed(arrangement.transitions)
	tr.append({from = from, to = to, leave = "", bars = 0.0, fill = {}, keep = true})
	commit({transitions = tr}, "Add transition")
	return tr.size() - 1


func delete_transition(ri: int) -> void:
	if ri < 0 or ri >= arrangement.transitions.size():
		return
	var tr := _typed(arrangement.transitions)
	tr.remove_at(ri)
	commit({transitions = tr}, "Delete transition")


## Set a rule's from, to, leave, bars, keep, stinger or stinger_gain_db (null clears it).
func set_transition(ri: int, key: String, value: Variant) -> void:
	if ri < 0 or ri >= arrangement.transitions.size():
		return
	var tr := _typed(arrangement.transitions)
	if value == null:
		tr[ri].erase(key)
	else:
		tr[ri][key] = value
	commit({transitions = tr}, "Transition " + key)


## What a rule's bridge plays on `track`: a loop or a sound ("" clears it).
func set_transition_fill(ri: int, track: String, path: String) -> void:
	if ri < 0 or ri >= arrangement.transitions.size() or arrangement.track_index(track) < 0:
		return
	var tr := _typed(arrangement.transitions)
	var fill: Dictionary = (tr[ri].get("fill", {}) as Dictionary).duplicate()
	fill.erase(StringName(track))
	if path == "":
		fill.erase(track)
	else:
		fill[track] = path
	tr[ri]["fill"] = fill
	commit({transitions = tr}, "Transition fill")


## Write a rule's fill onto the timeline over the bars before `before_bar`
## (1 = the first bar, as the bar numbers read).
func paint_transition(ri: int, before_bar: float) -> void:
	if ri < 0 or ri >= arrangement.transitions.size():
		return
	if arrangement.transition_bars(ri) <= 0.0:
		_say("This transition has no fill to paint")
		return
	commit({timeline = arrangement.painted_transition(ri, maxf(0.0, before_bar - 1.0))}, "Paint transition")
	_say("Painted the fill into the %s before bar %d" % ["bar" if arrangement.transition_bars(ri) == 1.0 else "bars", int(before_bar)])


## The picked loop or sound, for a fill or a stinger ("" with a message when nothing is picked).
func _picked(what: String) -> String:
	var p := scenes_view.pending_loop
	if p == "":
		_say("Pick a loop or a sound on the left first, then click the %s" % what)
	return p


func _build_transitions() -> void:
	if _trans_box == null or arrangement == null:
		return
	for c in _trans_box.get_children():
		_trans_box.remove_child(c)
		c.queue_free()
	var names := ["*"]
	for sn in arrangement.scene_names():
		names.append(String(sn))
	if arrangement.transitions.is_empty():
		var hint := Label.new()
		hint.text = "No transitions: a scene switch lands on the next bar (or as the menu at the top right says). Add one to play a fill on the way."
		hint.modulate = Color(0.7, 0.7, 0.7)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_trans_box.add_child(hint)
	for ri in arrangement.transitions.size():
		var r: Dictionary = arrangement.transitions[ri]
		var row := HFlowContainer.new()
		row.name = "rule_%d" % ri
		_trans_box.add_child(row)
		for end: String in ["from", "to"]:
			var lab := Label.new()
			lab.text = "From" if end == "from" else "to"
			row.add_child(lab)
			var ob := OptionButton.new()
			ob.name = end
			ob.tooltip_text = "The scene the switch leaves" if end == "from" else "The scene it goes to"
			for n: String in names:
				ob.add_item("any scene" if n == "*" else n)
			var cur := String(r.get(end, "*"))
			ob.select(maxi(0, names.find(cur if cur != "" else "*")))
			ob.item_selected.connect(func(i: int) -> void: set_transition(ri, end, names[i]))
			row.add_child(ob)
		var ll := Label.new()
		ll.text = "leave"
		row.add_child(ll)
		var lv := OptionButton.new()
		lv.name = "leave"
		lv.tooltip_text = "When the switch leaves the scene. With a fill it is always a bar line."
		for l: String in LEAVE_LABELS:
			lv.add_item(l)
		lv.select(maxi(0, LEAVE.find(String(r.get("leave", "")))))
		lv.item_selected.connect(func(i: int) -> void: set_transition(ri, "leave", LEAVE[i]))
		row.add_child(lv)
		var fl := Label.new()
		fl.text = "  Fill:"
		row.add_child(fl)
		var fill: Dictionary = r.get("fill", {})
		for t in arrangement.tracks:
			var tn := String(t.get("name", ""))
			var fv: Variant = fill.get(tn, fill.get(StringName(tn), ""))
			var fp := (fv as Resource).resource_path if fv is Resource else String(fv)
			var fb := Button.new()
			fb.name = "fill_" + tn.validate_node_name()
			fb.text = "%s: %s" % [tn, fp.get_file().get_basename().trim_suffix(".sample") if fp != "" else "-"]
			fb.tooltip_text = "What plays on this track during the transition. Pick a loop or a sound on the left, then click here; right-click clears it. Tracks without one carry on with the scene's loop while Keep is ticked."
			fb.pressed.connect(func() -> void:
				var p := _picked("track")
				if p != "":
					set_transition_fill(ri, tn, p))
			fb.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
					set_transition_fill(ri, tn, ""))
			row.add_child(fb)
		var bs := _spin(row, "bars", float(r.get("bars", 0.0)), 0, 16, 1, func(v: float) -> void: set_transition(ri, "bars", v))
		bs.name = "bars"
		bs.tooltip_text = "How long the fill plays between the scenes. 0 = as long as the longest fill."
		var kp := CheckBox.new()
		kp.name = "keep"
		kp.text = "Keep"
		kp.tooltip_text = "During the fill, tracks without one carry on with the scene's own loops, in time"
		kp.button_pressed = bool(r.get("keep", true))
		kp.toggled.connect(func(on: bool) -> void: set_transition(ri, "keep", on))
		row.add_child(kp)
		var sv: Variant = r.get("stinger", "")
		var sp := (sv as Resource).resource_path if sv is Resource else String(sv)
		var sb := Button.new()
		sb.name = "stinger"
		sb.text = "Stinger: %s" % (sp.get_file().get_basename().trim_suffix(".sample") if sp != "" else "-")
		sb.tooltip_text = "A sound played as the new scene starts (a crash, a hit). Pick a sound on the left, then click here; right-click clears it."
		sb.pressed.connect(func() -> void:
			var p := _picked("stinger")
			if p == "":
				return
			if not AKArrangement.is_audio(p):
				_say("A stinger is a sound, not a loop: pick one in the Sounds tab")
				return
			set_transition(ri, "stinger", p))
		sb.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				set_transition(ri, "stinger", null))
		row.add_child(sb)
		if sp != "":
			var sg := _spin(row, "", float(r.get("stinger_gain_db", 0.0)), -36, 12, 1, func(v: float) -> void: set_transition(ri, "stinger_gain_db", v))
			sg.name = "stinger_gain"
			sg.suffix = "dB"
			sg.tooltip_text = "The stinger's level"
		_button(row, "To timeline", func() -> void: paint_transition(ri, _trans_paint.value)).tooltip_text = "Write this transition's fill onto the timeline, over the bars before the bar number set above"
		_button(row, "x", func() -> void: delete_transition(ri)).tooltip_text = "Delete this transition"


func audition_sound(path: String) -> void:
	var s := AKSoundBrowser.sample_for(path)
	if s == null or audition_player == null or not audition_player.is_inside_tree() or not audio_output:
		return
	audition_player.stream = AK.render(s.to_recipe()).to_stream()
	audition_player.play()


static func _copy(v: Variant) -> Variant:
	if v is Array or v is Dictionary:
		return v.duplicate(true)
	if v is Resource:
		return v
	return v


static func _typed(a: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in a:
		out.append((d as Dictionary).duplicate(true))
	return out


func _after_edit() -> void:
	if _last_props.size() == 1 and String(_last_props[0]) == "parameter_values":
		# A parameter moved, as a game would move it: the music follows, and
		# nothing is rebuilt (the slider being dragged stays).
		if live and playing != "":
			for p: Dictionary in arrangement.parameters:
				live.set_parameter(String(p.name), arrangement.parameter_value(String(p.name)), 0.05)
		return
	_sync_takes()
	_sync_audio()
	if armed_track != "" and arrangement.track_index(armed_track) < 0:
		armed_track = ""
		set_process_input(false)
	scenes_view.refresh()
	timeline_view.refresh()
	mixer.refresh()
	_sync_toolbar()
	if _last_props.is_empty() or _last_props.has("tracks") or _last_props.has("automation"):
		_sync_lanes()
	_build_tracks()
	if _trans_box and (_trans_box.get_child_count() == 0 or _last_props.is_empty() or _last_props.has("transitions") or _last_props.has("scenes") or _last_props.has("tracks")):
		_build_transitions()
	if _game_box and (_game_box.get_child_count() == 0 or _last_props.is_empty() or _last_props.has("parameters") or _last_props.has("scenes") or _last_props.has("tracks")):
		_build_game()
	if playing == "":
		return
	if _last_props.has("master_fx"):
		# The live master chain is built when playing starts: start again.
		if playing == "scenes":
			play_scene(maxi(0, scenes_view.playing_scene))
		else:
			play_timeline(_play_origin_bar)
		return
	if _last_props.has("reverb") and live:
		live.set_reverb_space(arrangement.reverb, 0.2)
	_recompile()


# ------------------------------------------------------------------ playing

## Launch a scene: start the scenes playing there, or switch on the next
## bar (or beat, or the scene's end: `quantize`) if they're playing.
func play_scene(scene: Variant, q := "") -> void:
	var si := scene if scene is int else arrangement.scene_index(String(scene))
	if si < 0 or si >= arrangement.scenes.size():
		return
	var name := String(arrangement.scenes[si].name)
	if playing == "scenes" and live:
		live.song_queue(name, StringName(q if q != "" else quantize))
		scenes_view.queued_scene = si
		_say("Scene %s on the %s" % [name, QUANTIZE_LABELS[QUANTIZE.find(q if q != "" else quantize)]])
		return
	stop()
	song = _song_copy(arrangement.to_song("scenes"))
	playing = "scenes"
	if live:
		_prepare()
		live.song_play(song, &"loop", name)
	else:
		_play_baked(_section_song(song, si))
	scenes_view.playing_scene = si
	_say("Playing scene %s%s" % [name, "" if live else " (baked)"])


## Play the timeline from the start of the section holding `from_bar` (or
## loop the bar range, when `loop_range` is on).
func play_timeline(from_bar := -1.0, delay_s := 0.0) -> void:
	stop()
	var src := arrangement
	if loop_range and range_to > range_from:
		src = arrangement.duplicate(true)
		src.markers = [{name = "loop", bar = range_from}]
		src.length_bars = range_to
	var s := src.to_song("timeline")
	song = _song_copy(s)
	playing = "timeline"
	var start := ""
	var fb := from_bar if from_bar >= 0.0 else maxf(0.0, timeline_view.playhead_bar)
	if loop_range:
		start = "loop"
		fb = range_from
	else:
		for L in song.layout():
			if float(L.start_bar) <= fb + 1e-6:
				start = String(L.name)
				fb = float(L.start_bar)
	_play_origin_bar = fb
	if live:
		_prepare()
		live.song_play(song, &"loop" if loop_range else &"song", start, delay_s)
	else:
		_play_baked(song, song.tempo.bar_to_seconds(fb))
	_say("Playing the timeline%s" % (" (bars %s-%s, looped)" % [range_from + 1, range_to] if loop_range else ""))


func stop() -> void:
	if recording:
		_finish_take()
	if along:
		along.router.all_notes_off()
		along.ids.clear()
	if live:
		live.song_stop(&"now")
		live.stream.clear()
	elif player.playing:
		player.stop()
	playing = ""
	scenes_view.playing_scene = -1
	scenes_view.queued_scene = -1
	timeline_view.playhead_bar = -1.0


## Start live playback from the arrangement's own parameter values.
func _reset_parameters() -> void:
	if live:
		for p: Dictionary in arrangement.parameters:
			live.set_parameter(String(p.get("name", "")), arrangement.parameter_value(String(p.get("name", ""))))


func _prepare() -> void:
	_reset_parameters()
	_start_output()
	along.ids.clear()
	var m := AKCueMap.new()
	m.master_fx = song.master_fx
	m.reverb = song.reverb
	live.prepare([], m, 30.0, 0.0, song, true)


## Re-compile after an edit and let the live sequencer re-derive the notes
## not yet sounding.
func _recompile() -> void:
	if playing == "" or song == null:
		return
	if not live:
		if playing == "scenes":
			play_scene(maxi(0, scenes_view.playing_scene))
		else:
			play_timeline(_play_origin_bar)
		return
	var src := arrangement
	if playing == "timeline" and loop_range and range_to > range_from:
		src = arrangement.duplicate(true)
		src.markers = [{name = "loop", bar = range_from}]
		src.length_bars = range_to
	var s := src.to_song(playing)
	song.sections = s.sections
	song.mix = s.mix
	song.intensity_lanes = s.intensity_lanes
	song.lane_groups = s.lane_groups
	song.group_fx = s.group_fx
	song.group_mix = s.group_mix
	song.group_automation = s.group_automation
	song.tempo = s.tempo
	live.song_changed()


func _song_copy(s: AKSong) -> AKSong:
	var c := AKSong.new()
	c.tempo = s.tempo
	c.sections = s.sections.duplicate()
	c.mix = s.mix.duplicate(true)
	c.reverb = s.reverb.duplicate(true)
	c.master_fx = s.master_fx.duplicate(true)
	c.stingers = s.stingers.duplicate(true)
	c.bridges = s.bridges.duplicate(true)
	c.parameters = s.parameters.duplicate(true)
	c.base_group_fx = s.base_group_fx.duplicate(true)
	c.intensity_lanes = s.intensity_lanes.duplicate(true)
	c.lane_groups = s.lane_groups.duplicate(true)
	c.group_fx = s.group_fx.duplicate(true)
	c.group_mix = s.group_mix.duplicate(true)
	c.group_automation = s.group_automation.duplicate(true)
	c.intensity = s.intensity
	c.gain_db = s.gain_db
	return c


## A song of one section of `s` (a scene alone).
func _section_song(s: AKSong, si: int) -> AKSong:
	var c := _song_copy(s)
	c.sections = [s.sections[si]]
	return c


func _play_baked(s: AKSong, from_s := 0.0) -> void:
	var buf: AKBuffer = s.render().mix
	var st := buf.to_stream()
	if playing == "scenes" or loop_range:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = mini(buf.frames(), roundi(s.length_s() * AK.sample_rate))
	player.stream = st
	if player.is_inside_tree():
		player.play(from_s)


func _on_section_started(section: String, _frame: int) -> void:
	if playing == "scenes":
		var si := arrangement.scene_index(section)
		scenes_view.playing_scene = si
		if scenes_view.queued_scene == si:
			scenes_view.queued_scene = -1


func _show_position() -> void:
	if not live or song == null:
		return
	var p := live.song_position()
	if p.is_empty():
		return
	var bar := float(p.bar) + float(p.beat) / maxf(1.0, float(song.tempo.beats_per_bar))
	if playing == "timeline":
		for L in song.layout():
			if String(L.name) == String(p.section):
				bar += float(L.start_bar)
				break
		timeline_view.playhead_bar = bar
	if _pos:
		_pos.text = "%s  bar %d.%d" % [p.section, int(bar) + 1, int(p.beat) + 1]


# ------------------------------------------------------------------ recording

## Arm `track` for recording (or disarm with ""): its instrument plays from
## the MIDI keyboard, and Record puts a take on it.
func arm_track(track: String) -> void:
	armed_track = track if arrangement and arrangement.track_index(track) >= 0 else ""
	along.instrument = record_instrument() if armed_track != "" else null
	along.listen(armed_track != "")
	if armed_track != "":
		_start_output()
	if _rec_devices:
		_rec_devices.text = along.devices_text()
	_build_tracks()
	_fill_record_with()


## What a take on the armed track plays: `record_with`, or the instrument of
## the track's clip at the playhead (else its first clip or scene cell),
## else the pluck preset (or the punch kit on a track named like drums).
func record_instrument() -> Resource:
	if record_with:
		return record_with
	return track_instrument(armed_track)


func track_instrument(track: String) -> Resource:
	if arrangement == null or track == "":
		return null
	var own := arrangement.track_instrument(track)
	if own:
		return own
	var at := maxf(0.0, timeline_view.playhead_bar)
	var best: Resource = null
	for c in arrangement.timeline:
		if String(c.get("track", "")) != track:
			continue
		var l := AKArrangement.loop_of(c.get("loop"))
		if l == null or l.instrument == null:
			continue
		var b0 := float(c.get("bar", 0.0))
		if b0 <= at and at < b0 + float(c.get("bars", 1.0)):
			return l.instrument
		if best == null:
			best = l.instrument
	if best:
		return best
	for sc in arrangement.scenes:
		var clips: Dictionary = sc.get("clips", {})
		for k in clips:
			if String(k) == track:
				var l := AKArrangement.loop_of(clips[k])
				if l and l.instrument:
					return l.instrument
	var t := track.to_lower()
	if "drum" in t or "beat" in t or "perc" in t or "kit" in t:
		return load("res://addons/audio_kit/library/kits/punch.tres")
	return load("res://addons/audio_kit/patches/pluck.tres")


## Count in, then play the timeline from the playhead's section (or round
## the Loop bars range) and record what's played on the armed track until
## Stop.
func record() -> bool:
	if armed_track == "":
		_say("Arm a track first (the ● beside its name).")
		return false
	if live == null:
		_say("Recording needs the native core (native/README.md).")
		return false
	_views.current_tab = 1
	var tempo := arrangement.tempo
	var cyc := loop_range and range_to > range_from
	var fb := range_from if cyc else maxf(0.0, timeline_view.playhead_bar)
	var bpb := float(tempo.beats_per_bar_at(fb))
	var beat_s := tempo.seconds_per_beat_at(fb)
	var count_beats := roundi(clampf(float(count_in_bars), 0.0, 4.0) * bpb)
	play_timeline(fb, count_beats * beat_s)
	fb = range_from if cyc else _play_origin_bar
	along.instrument = record_instrument()
	along.start_take(tempo, live._seq_origin, tempo.bar_to_seconds(fb), fb,
		range_from if cyc else 0.0, (range_to - range_from) if cyc else 0.0, cycle_mode == "replace")
	along.count_in(count_beats, beat_s, int(bpb))
	recording = true
	_cycle = {from = range_from, bars = range_to - range_from} if cyc else {}
	_preview_pass = 0
	_preview_at = -1.0
	if _rec_btn:
		_rec_btn.modulate = Color(1.0, 0.45, 0.45)
	_say("Recording on %s with %s%s%s" % [armed_track, _inst_label(along.instrument),
		" round bars %d to %d (%s)" % [int(range_from) + 1, int(range_to), cycle_mode] if cyc else "",
		" after %d bar%s of count-in" % [count_in_bars, "" if count_in_bars == 1 else "s"] if count_beats > 0 else ""])
	return true


## A note played on the keyboard (or by code): heard on the armed track's
## instrument and, while recording, taken down.
func note_pressed(note: int, velocity: float) -> void:
	if armed_track != "":
		along.note_pressed(note, velocity)


func note_released(note: int) -> void:
	if armed_track != "":
		along.note_released(note)


func pedal(down: bool) -> void:
	if armed_track != "":
		along.pedal(down)


## A MIDI message from a keyboard (what the armed track hears and records).
func handle_midi(e: InputEventMIDI) -> void:
	if armed_track != "":
		along.handle_midi(e)


## Going round a cycle: what's been played joins the music for the next
## pass (overdub), a moment after each note and at each new pass.
func _cycle_tick(delta: float) -> void:
	var p := recorder.pass_at(float(clock.call()))
	if p != _preview_pass:
		_preview_pass = p
		refresh_take_preview()
		return
	if _preview_at >= 0.0:
		_preview_at -= delta
		if _preview_at < 0.0:
			refresh_take_preview()


## Put the take so far into the playing music (cycle recording), so earlier
## passes are heard while overdubbing.
func refresh_take_preview() -> void:
	_preview_at = -1.0
	if _cycle.is_empty() or song == null or live == null or recorder == null:
		return
	var src: AKArrangement = arrangement.duplicate(true)
	src.markers = [{name = "loop", bar = float(_cycle.from)}]
	src.length_bars = float(_cycle.from) + float(_cycle.bars)
	var t := recorder.take("preview")
	if not t.is_empty():
		src.timeline = src.with_clip({track = armed_track, loop = t.loop, bar = float(t.bar), bars = float(t.bars)})
	var s := src.to_song("timeline")
	song.sections = s.sections
	song.mix = s.mix
	song.intensity_lanes = s.intensity_lanes
	song.lane_groups = s.lane_groups
	song.group_fx = s.group_fx
	song.group_mix = s.group_mix
	song.group_automation = s.group_automation
	live.song_changed()


## Stop recording: save the take under loops/takes/ and place it on the
## armed track (one undoable edit). A take over exactly the span of an
## earlier one becomes another take of that clip (see set_take).
func _finish_take() -> String:
	recording = false
	_cycle = {}
	if _rec_btn:
		_rec_btn.modulate = Color.WHITE
	var rec := along.stop_take()
	if rec == null:
		return ""
	var n := 1
	var dir := save_dir + "loops/takes/"
	var base := "%s_%s_take" % [_base(), armed_track.validate_filename()]
	while ResourceLoader.exists(dir + base + "%d.tres" % n):
		n += 1
	var t := rec.take(base + str(n))
	if t.is_empty():
		_say("Nothing was played, so there's no take.")
		return ""
	var path := dir + base + "%d.tres" % n
	DirAccess.make_dir_recursive_absolute(dir)
	var l: AKLoop = t.loop
	if ResourceSaver.save(l, path) != OK:
		_say("Couldn't save the take to %s" % path)
		return ""
	l.take_over_path(path)
	last_take = path
	var takes := []
	for c in arrangement.timeline:
		if String(c.get("track", "")) == armed_track and is_equal_approx(float(c.get("bar", 0.0)), float(t.bar)) and is_equal_approx(float(c.get("bars", 1.0)), float(t.bars)):
			for p in c.get("takes", [c.loop]):
				if not takes.has(String(p)):
					takes.append(String(p))
	takes.append(path)
	var clip := {track = armed_track, loop = path, bar = float(t.bar), bars = float(t.bars)}
	if takes.size() > 1:
		clip["takes"] = takes
	commit({timeline = arrangement.with_clip(clip)}, "Record take")
	timeline_view.selected_clip = arrangement.timeline.size() - 1
	_sync_takes()
	AK.refresh_editor_files()
	loops.refresh()
	_say("Recorded %d notes on %s, bars %d to %d%s: %s" % [l.notes.size(), armed_track, int(t.bar) + 1, int(t.bar + t.bars),
		" (take %d of %d)" % [takes.size(), takes.size()] if takes.size() > 1 else "", path])
	return path


## Play take `path` in clip `ci` (one of its `takes`).
func set_take(ci: int, path: String) -> void:
	if ci >= 0 and ci < arrangement.timeline.size() and AKArrangement.is_block(arrangement.timeline[ci]):
		return   # a linked scene block has no takes
	if ci < 0 or ci >= arrangement.timeline.size():
		return
	var tl := _typed(arrangement.timeline)
	if not tl[ci].get("takes", []).has(path):
		return
	tl[ci]["loop"] = path
	commit({timeline = tl}, "Choose take")


## Drop the take clip `ci` plays from its takes (the clip goes when it was
## the last); the file stays in loops/takes/.
func delete_take(ci: int) -> void:
	if ci >= 0 and ci < arrangement.timeline.size() and AKArrangement.is_block(arrangement.timeline[ci]):
		return   # a linked scene block has no takes
	if ci < 0 or ci >= arrangement.timeline.size():
		return
	var tl := _typed(arrangement.timeline)
	var takes: Array = tl[ci].get("takes", [tl[ci].loop]).duplicate()
	takes.erase(String(tl[ci].loop))
	if takes.is_empty():
		tl.remove_at(ci)
		timeline_view.selected_clip = -1
	else:
		tl[ci]["loop"] = takes[-1]
		if takes.size() > 1:
			tl[ci]["takes"] = takes
		else:
			tl[ci].erase("takes")
	commit({timeline = tl}, "Delete take")


## The audio clip controls follow the selected clip, and show only for one.
func _sync_audio() -> void:
	if _audio_row == null or arrangement == null:
		return
	var ci := timeline_view.selected_clip
	var blk := ci >= 0 and ci < arrangement.timeline.size() and AKArrangement.is_block(arrangement.timeline[ci])
	if _block_row:
		_block_row.visible = blk
		if blk:
			_block_label.text = "Linked scene: %s" % arrangement.timeline[ci].scene
	var on := ci >= 0 and ci < arrangement.timeline.size() and not blk and AKArrangement.is_audio(arrangement.timeline[ci].get("loop"))
	_audio_row.visible = on
	if not on:
		return
	var c: Dictionary = arrangement.timeline[ci]
	_quiet = true
	for k in ["gain_db", "fade_in_s", "fade_out_s", "start_s"]:
		(_audio_ctl[k] as SpinBox).set_value_no_signal(float(c.get(k, 0.0)))
	(_audio_ctl["repeat"] as CheckBox).set_pressed_no_signal(bool(c.get("repeat", false)))
	_quiet = false


func _sync_takes() -> void:
	if _take_menu == null or arrangement == null:
		return
	_take_menu.clear()
	_take_paths.clear()
	var ci := timeline_view.selected_clip
	var takes: Array = arrangement.timeline[ci].get("takes", []) if ci >= 0 and ci < arrangement.timeline.size() else []
	for i in takes.size():
		_take_menu.add_item("take %d · %s" % [i + 1, String(takes[i]).get_file().get_basename()])
		_take_paths.append(String(takes[i]))
		if String(takes[i]) == String(arrangement.timeline[ci].get("loop", "")):
			_take_menu.select(i)
	_take_menu.disabled = takes.size() < 2
	if takes.size() < 2:
		_take_menu.clear()
		_take_menu.add_item("one take")


func _inst_label(r: Resource) -> String:
	if r == null:
		return "nothing"
	var n := String(r.resource_name)
	if n == "" and r.resource_path != "":
		n = r.resource_path.get_file().get_basename()
	return n if n != "" else r.get_class()


## Kits and patches to choose from: [[label, path], ...] (the kit's own, the
## project's, the creative library, the bank).
func _instrument_choices() -> Array:
	var out := []
	for dir in ["res://addons/audio_kit/library/kits/", save_dir + "kits/", "res://addons/audio_kit/patches/", AKPatchLibrary.CREATIVE_DIR,
			save_dir + "patches/", "res://addons/audio_kit/bank/programs/"]:
		if dir == AKPatchLibrary.CREATIVE_DIR:
			for p: String in AKPatchLibrary.creative_paths(save_dir + "patches/creative/"):
				out.append(["%s · patch · creative" % p.get_file().get_basename(), p])
			continue
		if not DirAccess.dir_exists_absolute(dir):
			continue
		var fs := Array(DirAccess.get_files_at(dir))
		fs.sort()
		var tag := ("drum kit" if "kits" in dir else "patch") + (" · yours" if dir.begins_with(save_dir) else (" · bank" if "bank" in dir else ""))
		for f: String in fs:
			f = f.trim_suffix(".remap")
			if f.ends_with(".tres"):
				out.append(["%s · %s" % [f.get_basename(), tag], dir + f])
	return out


## The "with" menu: the track's own instrument, then kits and patches.
func _fill_record_with() -> void:
	if _rec_with == null:
		return
	_rec_with.clear()
	_rec_with_items = [null]
	var own := track_instrument(armed_track) if armed_track != "" else null
	_rec_with.add_item("track's own (%s)" % _inst_label(own) if own else "track's own")
	for dir in ["res://addons/audio_kit/library/kits/", save_dir + "kits/", "res://addons/audio_kit/patches/", AKPatchLibrary.CREATIVE_DIR,
			save_dir + "patches/", "res://addons/audio_kit/bank/programs/"]:
		if dir == AKPatchLibrary.CREATIVE_DIR:
			# The creative library: the project's sounds and the kit's seeds (the project's win).
			for p: String in AKPatchLibrary.creative_paths(save_dir + "patches/creative/"):
				_rec_with.add_item("%s · patch · creative" % p.get_file().get_basename())
				_rec_with_items.append(p)
			continue
		if not DirAccess.dir_exists_absolute(dir):
			continue
		var fs := Array(DirAccess.get_files_at(dir))
		fs.sort()
		var tag := ("drum kit" if "kits" in dir else "patch") + (" · yours" if dir.begins_with(save_dir) else (" · bank" if "bank" in dir else ""))
		for f: String in fs:
			f = f.trim_suffix(".remap")
			if f.ends_with(".tres"):
				_rec_with.add_item("%s · %s" % [f.get_basename(), tag])
				_rec_with_items.append(dir + f)
	var sel := 0
	if record_with:
		sel = maxi(0, _rec_with_items.find(record_with.resource_path))
	_rec_with.select(sel)


# ------------------------------------------------------------------ export

## Bake the timeline ("" scene) or one scene to save_dir/renders/<name>[_scene].wav.
func bake(scene := "") -> String:
	var s := _export_song(scene)
	var path := save_dir + "renders/%s%s.wav" % [_base(), "_" + scene.validate_filename() if scene != "" else ""]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := AK.save_wav(s.render().mix, path)
	_say("Baked %s" % path if err == OK else "Couldn't bake %s" % path)
	return path if err == OK else ""


## A WAV per track (the shared reverb as its own), beside the bake.
func stems(scene := "") -> Array:
	var s := _export_song(scene)
	var out: Dictionary = s.render(true)
	var by_track := {}
	for k: String in out.stems:
		var lane := k.trim_prefix("music.")
		var track := "reverb" if lane == "reverb" else lane
		for t in arrangement.track_names():
			if lane == t or lane.begins_with(t + "."):
				track = t
		if not by_track.has(track):
			by_track[track] = AKBuffer.new(0, AK.sample_rate)
		(out.stems[k] as AKBuffer).mix_into(by_track[track], 0)
	var paths := []
	for t in by_track:
		var path := save_dir + "renders/%s_stems/%s.wav" % [_base(), String(t).validate_filename()]
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		if AK.save_wav(by_track[t], path) == OK:
			paths.append(path)
	_say("Wrote %d stems to %srenders/%s_stems/" % [paths.size(), save_dir, _base()])
	return paths


## Save the compiled timeline as an AKSong (save_dir/songs/<name>.tres).
func save_as_song(mode := "timeline") -> String:
	var s := _song_copy(arrangement.to_song(mode))
	var path := save_dir + "songs/%s.tres" % _base()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := ResourceSaver.save(s, path)
	AK.refresh_editor_files()
	_say("Saved the song %s" % path if err == OK else "Couldn't save %s" % path)
	return path if err == OK else ""


## The timeline's notes and sections as a cue sheet (save_dir/cues/<name>.json).
func save_cue_sheet(fps := 30.0) -> String:
	var s := arrangement.to_song("timeline")
	var path := save_dir + "cues/%s.json" % _base()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify({fps = fps, duration = s.length_s(), cues = s.to_cues(fps)}, "\t"))
	f.close()
	AK.refresh_editor_files()
	_say("Wrote the cue sheet %s" % path)
	return path


func _export_song(scene: String) -> AKSong:
	if scene != "":
		var full := arrangement.to_song("scenes")
		return _section_song(full, arrangement.scene_index(scene))
	return arrangement.to_song("timeline")


func _base() -> String:
	var b := String(arrangement.resource_name).validate_filename()
	return b if b != "" else "arrangement"


# ------------------------------------------------------------------ loops tab link

## Open a timeline clip's loop for editing, with the clips sounding around it.
func edit_clip(ci: int) -> void:
	var c: Dictionary = arrangement.timeline[ci]
	if AKArrangement.is_block(c):
		# A linked scene: its loops are edited in the scene, which every block follows.
		var bsi := arrangement.scene_index(String(c.scene))
		if bsi >= 0:
			scenes_view.selected_scene = bsi
			_views.current_tab = 0
			_sync_toolbar()
			scenes_view.queue_redraw()
			_say("Scene %s: change its cells here and every linked block follows" % c.scene)
		return
	if AKArrangement.is_audio(c.get("loop")):
		_say("An audio clip: its gain, fades, start and repeat are in the row above the timeline")
		return
	var ctx := []
	for j in arrangement.timeline.size():
		var d: Dictionary = arrangement.timeline[j]
		if j != ci and float(d.bar) < float(c.bar) + float(c.bars) and float(d.bar) + float(d.bars) > float(c.bar):
			var l := AKArrangement.loop_of(d.get("loop"))
			if l and not ctx.has(l):
				ctx.append(l)
	open_loop.emit(AKTimelineView._loop_path(c.loop), ctx, arrangement.tempo.bpm)


## Open a scene cell's loop, the rest of the scene around it.
func edit_cell(si: int, track: String) -> void:
	var clips: Dictionary = arrangement.scenes[si].get("clips", {})
	var ctx := []
	var path := ""
	for t in clips:
		var l := AKArrangement.loop_of(clips[t])
		if String(t) == track:
			if l == null and AKArrangement.is_audio(clips[t]):
				_say("A sound, not a loop: there are no notes to edit")
				return
			path = l.resource_path if l else ""
		elif l:
			ctx.append(l)
	open_loop.emit(path, ctx, arrangement.tempo.bpm)


# ------------------------------------------------------------------ building

func _set_arrangement(a: AKArrangement) -> void:
	stop()
	arrangement = a
	if armed_track != "" and a.track_index(armed_track) < 0:
		arm_track("")
	scenes_view.set_arrangement(a)
	timeline_view.set_arrangement(a)
	timeline_view.lane_target = ""
	mixer.set_arrangement(a)
	_sync_toolbar()
	_sync_lanes()
	_build_tracks()
	_build_transitions()
	_build_game()
	tempo_changed.emit(a.tempo.bpm)


func _sync_toolbar() -> void:
	if _tempo == null or arrangement == null:
		return
	_quiet = true
	if _name.text.strip_edges() != String(arrangement.resource_name):
		_name.text = String(arrangement.resource_name)
	if not is_equal_approx(_tempo.value, arrangement.tempo.bpm):
		_tempo.set_value_no_signal(arrangement.tempo.bpm)
		tempo_changed.emit(arrangement.tempo.bpm)
	_meter.set_value_no_signal(arrangement.tempo.beats_per_bar)
	var si := scenes_view.selected_scene
	if si >= 0 and si < arrangement.scenes.size():
		if _scene_name.text != String(arrangement.scenes[si].name):
			_scene_name.text = String(arrangement.scenes[si].name)
		_scene_bars.set_value_no_signal(float(arrangement.scenes[si].get("bars", 0.0)))
	var mi := timeline_view.selected_marker
	if mi >= 0 and mi < arrangement.markers.size() and _marker_name.text != String(arrangement.markers[mi].name):
		_marker_name.text = String(arrangement.markers[mi].name)
	_quiet = false


func _fill_arrangements() -> void:
	if _arr_list == null:
		return
	_arr_list.clear()
	_arr_paths.clear()
	_arr_list.add_item("(open)")
	_arr_paths.append("")
	var dir := save_dir + "arrangements/"
	if DirAccess.dir_exists_absolute(dir):
		var fs := Array(DirAccess.get_files_at(dir))
		fs.sort()
		for f: String in fs:
			f = f.trim_suffix(".remap")
			if f.ends_with(".tres"):
				_arr_list.add_item(f.get_basename())
				_arr_paths.append(dir + f)


func _build() -> void:
	var browser := TabContainer.new()
	browser.custom_minimum_size = AKUiScale.px(200, 0)
	add_child(browser)
	loops = AKLoopBrowser.new()
	loops.name = "Loops"
	loops.folders = [save_dir + "loops/"]
	loops.refresh()
	loops.loop_selected.connect(pick_loop)
	browser.add_child(loops)
	sounds = AKSoundBrowser.new()
	sounds.name = "Sounds"
	sounds.project_dir = save_dir
	sounds.refresh()
	sounds.sound_selected.connect(pick_sound)
	sounds.audition.connect(audition_sound)
	browser.add_child(sounds)
	audition_player = AudioStreamPlayer.new()
	add_child(audition_player)
	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(centre)

	var bar := HFlowContainer.new()
	centre.add_child(bar)
	_name = LineEdit.new()
	_name.placeholder_text = "arrangement name"
	_name.custom_minimum_size = AKUiScale.px(140, 0)
	_name.text_changed.connect(func(t: String) -> void:
		if arrangement and not _quiet:
			arrangement.resource_name = t.strip_edges())
	bar.add_child(_name)
	_button(bar, "New", func() -> void: new_arrangement())
	_arr_list = OptionButton.new()
	_arr_list.tooltip_text = "Open an arrangement"
	_arr_list.item_selected.connect(func(i: int) -> void:
		if i > 0:
			open_arrangement(_arr_paths[i]))
	bar.add_child(_arr_list)
	_fill_arrangements()
	_button(bar, "Save", save_arrangement)
	_button(bar, "Import Auxy…", func() -> void: _pick_auxy()).tooltip_text = "An Auxy project exported with \"Export for Bitwig Studio\" (.axbw)"
	_button(bar, "Auxy pad kit…", func() -> void: _pick_auxy(true)).tooltip_text = "Cut an Auxy drum kit's sounds from a pad test (one hit per pad, in order, exported for Bitwig); later imports on that kit play them"
	_button(bar, "Play", func() -> void:
		if _views.current_tab == 0:
			play_scene(maxi(0, scenes_view.selected_scene))
		else:
			play_timeline())
	_button(bar, "Stop", stop)
	var lr := CheckBox.new()
	lr.text = "Loop bars"
	lr.toggled.connect(func(on: bool) -> void: loop_range = on)
	bar.add_child(lr)
	var rf := _spin(bar, "", 1, 1, 999, 1, func(v: float) -> void: range_from = v - 1.0)
	rf.tooltip_text = "Loop from bar"
	var rt := _spin(bar, "to", 4, 1, 999, 1, func(v: float) -> void: range_to = v)
	rt.tooltip_text = "Loop to the end of bar"
	_tempo = _spin(bar, "", 120, 20, 400, 1, func(v: float) -> void:
		if not _quiet:
			set_tempo(v))
	_tempo.suffix = "bpm"
	_tempo.custom_minimum_size = AKUiScale.px(96, 0)
	_meter = _spin(bar, "", 4, 1, 16, 1, func(v: float) -> void:
		if not _quiet:
			set_tempo(arrangement.tempo.bpm, int(v)))
	_meter.suffix = "/4"
	_pos = Label.new()
	_pos.custom_minimum_size = AKUiScale.px(120, 0)
	bar.add_child(_pos)
	var q := OptionButton.new()
	q.tooltip_text = "Scene switches land on"
	for l in QUANTIZE_LABELS:
		q.add_item(l)
	q.item_selected.connect(func(i: int) -> void: quantize = QUANTIZE[i])
	bar.add_child(q)

	var ex := HFlowContainer.new()
	centre.add_child(ex)
	_button(ex, "Bake", func() -> void:
		bake(String(arrangement.scenes[scenes_view.selected_scene].name) if _views.current_tab == 0 and scenes_view.selected_scene >= 0 else ""))
	_button(ex, "Stems", func() -> void:
		stems(String(arrangement.scenes[scenes_view.selected_scene].name) if _views.current_tab == 0 and scenes_view.selected_scene >= 0 else ""))
	_button(ex, "Save as song", func() -> void: save_as_song())
	_button(ex, "Cue sheet", func() -> void: save_cue_sheet())
	_button(ex, "Undo", undo_last)
	_button(ex, "Redo", redo_last)
	_pending = Label.new()
	ex.add_child(_pending)

	# Recording: arm a track (● in Tracks), then Record.
	var rec := HFlowContainer.new()
	centre.add_child(rec)
	_rec_btn = _button(rec, "● Record", func() -> void:
		if recording:
			stop()
		else:
			record())
	_rec_btn.tooltip_text = "Count in, play the timeline from the playhead's section and record the armed track until Stop"
	var ci := _spin(rec, "count-in", 1, 0, 4, 1, func(v: float) -> void: count_in_bars = int(v))
	ci.suffix = "bars"
	ci.custom_minimum_size = AKUiScale.px(90, 0)
	var cm := OptionButton.new()
	cm.tooltip_text = "With Loop bars on, recording goes round the range: overdub layers every pass, replace keeps the last pass you played"
	cm.add_item("overdub")
	cm.add_item("replace")
	cm.item_selected.connect(func(i: int) -> void: cycle_mode = "replace" if i == 1 else "overdub")
	rec.add_child(cm)
	var ck := CheckBox.new()
	ck.text = "Click"
	ck.button_pressed = true
	ck.tooltip_text = "A metronome while recording"
	ck.toggled.connect(func(on: bool) -> void: click = on)
	rec.add_child(ck)
	var lat := _spin(rec, "latency", 0, -100, 300, 1, func(v: float) -> void: latency_ms = v)
	lat.suffix = "ms"
	lat.tooltip_text = "Place notes this much earlier than heard (if your takes come out late)"
	lat.custom_minimum_size = AKUiScale.px(84, 0)
	var rwl := Label.new()
	rwl.text = "with"
	rec.add_child(rwl)
	_rec_with = OptionButton.new()
	_rec_with.tooltip_text = "Record with: the armed track's own instrument, a kit or a patch"
	_rec_with.custom_minimum_size = AKUiScale.px(170, 0)
	_rec_with.fit_to_longest_item = false
	_rec_with.item_selected.connect(func(i: int) -> void:
		var v: Variant = _rec_with_items[i] if i < _rec_with_items.size() else null
		record_with = load(String(v)) if v != null and ResourceLoader.exists(String(v)) else null
		if armed_track != "":
			along.instrument = record_instrument())
	rec.add_child(_rec_with)
	var keys := CheckBox.new()
	keys.text = "Computer keys"
	keys.tooltip_text = "Play from the computer keyboard too: Z S X D C V G B H N J M from C3, Q 2 W 3 E R 5 T 6 Y 7 U from C4, [ and ] an octave (not while typing in a box)"
	keys.toggled.connect(func(on: bool) -> void: along.computer_keys = on)
	rec.add_child(keys)
	_rec_devices = Label.new()
	rec.add_child(_rec_devices)

	_views = TabContainer.new()
	_views.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_child(_views)
	var sv := VBoxContainer.new()
	sv.name = "Scenes"
	_views.add_child(sv)
	var srow := HFlowContainer.new()
	sv.add_child(srow)
	_button(srow, "+ Scene", func() -> void: add_scene())
	_scene_name = LineEdit.new()
	_scene_name.placeholder_text = "scene name"
	_scene_name.custom_minimum_size = AKUiScale.px(110, 0)
	_scene_name.text_submitted.connect(func(t: String) -> void:
		if t.strip_edges() != "" and arrangement.scene_index(t.strip_edges()) < 0:
			set_scene(scenes_view.selected_scene, "name", t.strip_edges()))
	srow.add_child(_scene_name)
	_scene_bars = _spin(srow, "bars (0 = longest loop)", 0, 0, 256, 1, func(v: float) -> void:
		if not _quiet:
			set_scene(scenes_view.selected_scene, "bars", v))
	_button(srow, "Delete scene", func() -> void:
		if scenes_view.selected_scene >= 0:
			delete_scene(scenes_view.selected_scene))
	_paint_from = _spin(srow, "Paint into bars", 1, 1, 999, 1, Callable())
	_paint_to = _spin(srow, "to", 8, 1, 999, 1, Callable())
	_button(srow, "Paint scene", func() -> void:
		paint_scene(scenes_view.selected_scene, _paint_from.value - 1.0, _paint_to.value)).tooltip_text = "Copy the selected scene's loops onto the timeline over these bars, as ordinary clips. Later changes to the scene don't reach them."
	_button(srow, "Link scene", func() -> void:
		link_scene(scenes_view.selected_scene, _paint_from.value - 1.0, _paint_to.value)).tooltip_text = "Put the selected scene on the timeline over these bars as a linked block: change the scene later and every block of it follows. Unlink a block in the Timeline view to edit it alone."
	var sscroll := ScrollContainer.new()
	sscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sv.add_child(sscroll)
	scenes_view = AKSceneGrid.new()
	scenes_view.edit.connect(func(p: String, v: Variant, label: String) -> void: commit({p: v}, label))
	scenes_view.launch.connect(func(si: int) -> void: play_scene(si))
	scenes_view.open_loop.connect(func(_p: String, si: int, t: String) -> void: edit_cell(si, t))
	scenes_view.selection_changed.connect(_sync_toolbar)
	scenes_view.files_dropped.connect(func(paths: PackedStringArray, si: int, ti: int) -> void:
		var src := audio_source(paths[0])
		if src != "":
			scenes_view.set_cell(si, ti, src))
	sscroll.add_child(scenes_view)

	var tv := VBoxContainer.new()
	tv.name = "Timeline"
	_views.add_child(tv)
	var trow := HFlowContainer.new()
	tv.add_child(trow)
	var snap := OptionButton.new()
	snap.tooltip_text = "Snap"
	for s in ["snap: bar", "snap: beat", "snap: off"]:
		snap.add_item(s)
	snap.item_selected.connect(func(i: int) -> void: timeline_view.snap = ["bar", "beat", "off"][i])
	trow.add_child(snap)
	_button(trow, "Zoom -", func() -> void:
		timeline_view.bar_px = maxf(6.0, timeline_view.bar_px / 1.5)
		timeline_view.refresh())
	_button(trow, "Zoom +", func() -> void:
		timeline_view.bar_px = minf(240.0, timeline_view.bar_px * 1.5)
		timeline_view.refresh())
	_lane_menu = OptionButton.new()
	_lane_menu.name = "lane"
	_lane_menu.tooltip_text = "Automation: draw a track's level, pan, send or an effect setting over the timeline, under the tracks"
	_lane_menu.item_selected.connect(func(i: int) -> void: timeline_view.lane_target = _lane_targets[i])
	trow.add_child(_lane_menu)
	_button(trow, "Clear lane", func() -> void: clear_lane(timeline_view.lane_target)).tooltip_text = "Remove every point of the lane shown: the track's own setting plays again"
	_marker_name = LineEdit.new()
	_marker_name.placeholder_text = "marker name"
	_marker_name.custom_minimum_size = AKUiScale.px(110, 0)
	_marker_name.text_submitted.connect(func(t: String) -> void: rename_marker(timeline_view.selected_marker, t))
	trow.add_child(_marker_name)
	_take_menu = OptionButton.new()
	_take_menu.tooltip_text = "Takes of the selected clip: pick the one it plays"
	_take_menu.custom_minimum_size = AKUiScale.px(170, 0)
	_take_menu.fit_to_longest_item = false
	_take_menu.item_selected.connect(func(i: int) -> void:
		if i < _take_paths.size():
			set_take(timeline_view.selected_clip, _take_paths[i]))
	trow.add_child(_take_menu)
	_button(trow, "Delete take", func() -> void: delete_take(timeline_view.selected_clip)).tooltip_text = "Drop the take the selected clip plays (the file stays in loops/takes/)"
	# The selected linked scene block (hidden otherwise).
	_block_row = HBoxContainer.new()
	_block_row.visible = false
	tv.add_child(_block_row)
	_block_label = Label.new()
	_block_row.add_child(_block_label)
	_button(_block_row, "Unlink", func() -> void: unlink_clip(timeline_view.selected_clip)).tooltip_text = "Turn this block into ordinary clips that no longer follow the scene"
	_button(_block_row, "Go to scene", func() -> void: edit_clip(timeline_view.selected_clip)).tooltip_text = "Show the scene this block plays"
	# The selected audio clip's settings (hidden for loops).
	_audio_row = HBoxContainer.new()
	_audio_row.visible = false
	tv.add_child(_audio_row)
	var al := Label.new()
	al.text = "Audio clip"
	_audio_row.add_child(al)
	for spec: Array in [["gain_db", "Gain", -48.0, 24.0, 0.5, "dB", "Louder or quieter than the sound as recorded"],
			["fade_in_s", "Fade in", 0.0, 30.0, 0.01, "s", "Fade in over this long"],
			["fade_out_s", "Fade out", 0.0, 30.0, 0.01, "s", "Fade out over this long, to the clip's end or the sound's"],
			["start_s", "Start", 0.0, 600.0, 0.01, "s", "Skip this much of the sound"]]:
		var key: String = spec[0]
		var sp := _spin(_audio_row, spec[1], 0.0, spec[2], spec[3], spec[4], func(v: float) -> void:
			if not _quiet:
				set_clip(timeline_view.selected_clip, key, v))
		sp.suffix = spec[5]
		sp.tooltip_text = spec[6]
		sp.custom_minimum_size = AKUiScale.px(84, 0)
		_audio_ctl[key] = sp
	var rp := CheckBox.new()
	rp.text = "Repeat"
	rp.tooltip_text = "Play the sound again and again for as long as the clip lasts, a whole number of bars apart. Off: once, cut where the clip ends."
	rp.toggled.connect(func(on: bool) -> void:
		if not _quiet:
			set_clip(timeline_view.selected_clip, "repeat", true if on else null))
	_audio_row.add_child(rp)
	_audio_ctl["repeat"] = rp
	var tscroll := ScrollContainer.new()
	tscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tv.add_child(tscroll)
	timeline_view = AKTimelineView.new()
	timeline_view.edit.connect(func(p: String, v: Variant, label: String) -> void: commit({p: v}, label))
	timeline_view.open_loop.connect(func(_p: String, ci: int) -> void: edit_clip(ci))
	timeline_view.seek.connect(func(b: float) -> void:
		timeline_view.playhead_bar = b
		if playing == "timeline":
			play_timeline(b))
	timeline_view.selection_changed.connect(_sync_toolbar)
	timeline_view.selection_changed.connect(_sync_takes)
	timeline_view.selection_changed.connect(_sync_audio)
	timeline_view.files_dropped.connect(func(paths: PackedStringArray, track: String, bar: float) -> void:
		var at := bar
		for p in paths:
			var placed := place_audio(p, track, at)
			if placed >= 0:
				at += float(arrangement.timeline[placed].bars))
	tscroll.add_child(timeline_view)

	var mx := ScrollContainer.new()
	mx.name = "Mixer"
	mx.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_views.add_child(mx)
	mixer = AKMixerView.new()
	mixer.edit.connect(func(p: String, v: Variant, label: String, merge: bool) -> void: commit({p: v}, label, merge))
	mixer.live_intensity.connect(func(x: float) -> void:
		if live and playing != "":
			live.set_music_intensity(x, 0.1))
	mx.add_child(mixer)

	var trv := VBoxContainer.new()
	trv.name = "Transitions"
	_views.add_child(trv)
	var trow2 := HFlowContainer.new()
	trv.add_child(trow2)
	_button(trow2, "+ Transition", func() -> void: add_transition()).tooltip_text = "A rule for moving from one scene to another: when to leave, and what to play on the way"
	_trans_paint = _spin(trow2, "  \"To timeline\" paints before bar", 5, 2, 999, 1, Callable())
	var trscroll := ScrollContainer.new()
	trscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	trv.add_child(trscroll)
	_trans_box = VBoxContainer.new()
	_trans_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trscroll.add_child(_trans_box)

	var gv := VBoxContainer.new()
	gv.name = "Game"
	_views.add_child(gv)
	var grow := HFlowContainer.new()
	gv.add_child(grow)
	_button(grow, "+ Parameter", func() -> void: add_parameter()).tooltip_text = "A number your game sets while the music plays"
	var gscroll := ScrollContainer.new()
	gscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gv.add_child(gscroll)
	_game_box = VBoxContainer.new()
	_game_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gscroll.add_child(_game_box)

	var tracks_head := HBoxContainer.new()
	centre.add_child(tracks_head)
	var tl := Label.new()
	tl.text = "Tracks"
	tracks_head.add_child(tl)
	_button(tracks_head, "+ Track", func() -> void: add_track())
	_tracks_box = VBoxContainer.new()
	centre.add_child(_tracks_box)
	_status = Label.new()
	centre.add_child(_status)


func _build_tracks() -> void:
	if _tracks_box == null:
		return
	for c in _tracks_box.get_children():
		_tracks_box.remove_child(c)
		c.queue_free()
	var row := HFlowContainer.new()
	_tracks_box.add_child(row)
	for ti in arrangement.tracks.size():
		var box := HBoxContainer.new()
		row.add_child(box)
		var tn := String(arrangement.tracks[ti].get("name", ""))
		var arm := _button(box, "●", func() -> void: arm_track("" if armed_track == tn else tn))
		arm.tooltip_text = "Arm for recording: play it from a MIDI keyboard, and Record puts a take here"
		arm.modulate = Color(1.0, 0.3, 0.3) if armed_track == tn else Color(0.6, 0.6, 0.6)
		var e := LineEdit.new()
		e.text = String(arrangement.tracks[ti].get("name", ""))
		e.custom_minimum_size = AKUiScale.px(90, 0)
		e.text_submitted.connect(func(t: String) -> void: rename_track(ti, t))
		box.add_child(e)
		var inst := OptionButton.new()
		inst.name = "instrument_%d" % ti
		inst.tooltip_text = "The track's instrument: a drum kit plays every drum loop on the track, a patch every synth loop, in place of each loop's own"
		inst.custom_minimum_size = AKUiScale.px(120, 0)
		inst.clip_text = true
		inst.add_item("loops' own")
		var choices := _instrument_choices()
		var cur := String(arrangement.tracks[ti].get("instrument", ""))
		if cur != "" and not choices.any(func(c: Array) -> bool: return c[1] == cur):
			choices.push_front([cur.get_file().get_basename(), cur])
		for c: Array in choices:
			inst.add_item(c[0])
			if c[1] == cur:
				inst.select(inst.item_count - 1)
		inst.item_selected.connect(func(i: int) -> void: set_track_instrument(ti, "" if i == 0 else String(choices[i - 1][1])))
		box.add_child(inst)
		_button(box, "↑", func() -> void: move_track(ti, -1))
		_button(box, "↓", func() -> void: move_track(ti, 1))
		_button(box, "x", func() -> void: delete_track(ti))


func _say(text: String) -> void:
	if _status:
		_status.text = text


func _spin(parent: Control, label: String, value: float, lo: float, hi: float, step: float, f: Callable) -> SpinBox:
	if label != "":
		var l := Label.new()
		l.text = label
		parent.add_child(l)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = AKUiScale.px(64, 0)
	if f.is_valid():
		s.value_changed.connect(func(v: float) -> void: f.call(v))
	parent.add_child(s)
	return s


func _button(parent: Control, text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(f)
	parent.add_child(b)
	return b
