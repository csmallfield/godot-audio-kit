# SPDX-License-Identifier: Apache-2.0
## The Sequencer's timeline: bars across, tracks down, clips of loops, and a
## strip of named markers above the bars. Drawn in one `_draw`.
##
##   Click an empty track    place the loop picked in the browser there
##                           (snapped), as long as the loop
##   Drag a clip's body      move it (Alt: copy it); snap to the bar, beat or off
##   Drag its right edge     lengthen or shorten it (more or fewer repeats)
##   Drag its left edge      start part-way into the loop
##   Right-click a clip      delete it; Delete removes the selected one
##   Double-click a clip     edit its loop (the Loops tab)
##   Drop audio files        from the FileSystem dock onto a track: an audio clip
##
## A linked scene block ({scene, bar, bars}) is drawn as one clip per track
## the scene plays, with a pale stripe and the scene's name; they select, move
## and resize together, and the Sequencer unlinks them.
##
## A clip whose `loop` is a sound (AKArrangement.is_audio) is an audio clip:
## drawn with its waveform, as long as the sound when placed; its left edge
## skips into the sound.
##   Automation lane         under the tracks, the lane picked in the Sequencer
##                           (`lane_target`): click to add a point, drag one
##                           (bars snap; the value follows the mouse),
##                           right-click one to remove it
##   Marker strip            click to add a marker, drag one to move it,
##                           right-click to remove it
##   Ruler                   click to move the playhead
##
## Edits go out as `edit(property, value, label)` for the Sequencer to
## commit as one undoable action each; a drag is one edit.
@tool
class_name AKTimelineView
extends Control

signal edit(property: String, value: Variant, label: String)
signal open_loop(path: String, clip: int)
signal seek(bar: float)
signal selection_changed()
## Audio files dropped on `track` at `bar`: the Sequencer makes clips of them.
signal files_dropped(paths: PackedStringArray, track: String, bar: float)

const NAME_W := 96.0
const MARK_H := 18.0
const RULER_H := 16.0
const TRACK_H := 30.0
const EDGE_PX := 6.0
const LANE_H := 84.0
const LANE_GAP := 8.0

var arrangement: AKArrangement
var bar_px := 40.0
## "bar", "beat" or "off".
var snap := "bar"
## The loop placed by a click on an empty track ("" = none).
var pending_loop := ""
var selected_clip := -1
var selected_marker := -1
var playhead_bar := -1.0:
	set(v):
		if v != playhead_bar:
			playhead_bar = v
			queue_redraw()

## The automation lane shown under the tracks: a target as in
## AKArrangement.automation ("bass.gain_db"), or "" for none.
var lane_target := "":
	set(v):
		if v != lane_target:
			lane_target = v
			selected_point = -1
			refresh()
var selected_point := -1

var _drag := {}
var _work: Array = []   # the timeline (or markers, or the lane's points) while dragging
var _peaks := {}         # sound path -> [peaks, seconds], for audio clips


## Pixels per layout unit: the editor's scale (2 on a Retina Mac, 1 on a
## plain display), read once, so the drawing keeps up with the rest of the
## editor. Every size above is in layout units; drawing and mouse input go
## through this factor.
var ui_scale := 1.0


static func _editor_scale() -> float:
	return AKUiScale.factor()


func _init() -> void:
	ui_scale = _editor_scale()
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func set_arrangement(a: AKArrangement) -> void:
	arrangement = a
	selected_clip = -1
	selected_marker = -1
	_drag = {}
	refresh()


func refresh() -> void:
	if arrangement:
		custom_minimum_size = Vector2(bar_to_x(maxf(arrangement.timeline_bars() + 8.0, 32.0)),
			tracks_top() + arrangement.tracks.size() * TRACK_H + 8.0 + (LANE_GAP + LANE_H if lane_target != "" else 0.0)) * ui_scale
	queue_redraw()


func tracks_top() -> float:
	return MARK_H + RULER_H


func bar_to_x(bar: float) -> float:
	return NAME_W + bar * bar_px


func x_to_bar(x: float) -> float:
	return (x - NAME_W) / bar_px


func track_y(ti: int) -> float:
	return tracks_top() + ti * TRACK_H


func y_to_track(y: float) -> int:
	var i := floori((y - tracks_top()) / TRACK_H)
	return i if i >= 0 and i < arrangement.tracks.size() else -1


# ------------------------------------------------------------------ the automation lane

## The lane's place: {} when none is shown.
func lane_rect() -> Rect2:
	if lane_target == "" or arrangement == null:
		return Rect2()
	return Rect2(NAME_W, tracks_top() + arrangement.tracks.size() * TRACK_H + LANE_GAP, maxf(1.0, size.x / ui_scale - NAME_W), LANE_H)


## What the lane moves: its entry in AKArrangement.automation_targets ({} if
## the target is gone).
func lane_info() -> Dictionary:
	for t: Dictionary in arrangement.automation_targets():
		if String(t.target) == lane_target:
			return t
	return {}


## The lane's points ([bar, value], in bar order).
func lane_points() -> Array:
	if _drag.get("what", "") == "point":
		return _work
	var i := arrangement.automation_index(lane_target)
	var pts: Array = (arrangement.automation[i].get("points", []) as Array).duplicate(true) if i >= 0 else []
	pts.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	return pts


func value_to_y(v: float) -> float:
	var info := lane_info()
	var r := lane_rect()
	var lo := float(info.get("min", 0.0))
	var hi := float(info.get("max", 1.0))
	var u := 0.0
	if bool(info.get("ratio", false)) and lo > 0.0 and hi > lo:
		u = log(clampf(v, lo, hi) / lo) / log(hi / lo)
	elif hi != lo:
		u = (clampf(v, minf(lo, hi), maxf(lo, hi)) - lo) / (hi - lo)
	return r.end.y - 4.0 - u * (r.size.y - 8.0)


func y_to_value(y: float) -> float:
	var info := lane_info()
	var r := lane_rect()
	var lo := float(info.get("min", 0.0))
	var hi := float(info.get("max", 1.0))
	var u := clampf((r.end.y - 4.0 - y) / maxf(1.0, r.size.y - 8.0), 0.0, 1.0)
	if bool(info.get("ratio", false)) and lo > 0.0 and hi > lo:
		return lo * pow(hi / lo, u)
	return snappedf(lerpf(lo, hi, u), 0.01)


func point_at(pos: Vector2) -> int:
	var pts := lane_points()
	for i in pts.size():
		if Vector2(bar_to_x(float(pts[i][0])), value_to_y(float(pts[i][1]))).distance_to(pos) <= EDGE_PX + 1.0:
			return i
	return -1


## Put a point on the lane (a point already at that bar takes the value).
func set_point(bar: float, value: float) -> void:
	var pts := lane_points().duplicate(true)
	var at := -1
	for i in pts.size():
		if absf(float(pts[i][0]) - bar) < 1e-4:
			at = i
	if at >= 0:
		pts[at][1] = value
	else:
		pts.append([bar, value])
	_emit_lane(pts, "Automation point")


func remove_point(index: int) -> void:
	var pts := lane_points().duplicate(true)
	if index < 0 or index >= pts.size():
		return
	pts.remove_at(index)
	selected_point = -1
	_emit_lane(pts, "Remove automation point")


## The arrangement's lanes with this lane's points replaced (a lane left with
## no points goes).
func _emit_lane(pts: Array, label: String) -> void:
	pts.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: Array[Dictionary] = []
	var done := false
	for a in arrangement.automation:
		if String(a.get("target", "")) != lane_target:
			out.append(a.duplicate(true))
		elif not pts.is_empty() and not done:
			out.append({target = lane_target, points = pts})
			done = true
	if not done and not pts.is_empty():
		out.append({target = lane_target, points = pts})
	edit.emit("automation", out, label)


## Where clip `ci` is drawn (a linked block: its first track's part).
func clip_rect(ci: int) -> Rect2:
	var rs := clip_rects(ci)
	return rs[0] if not rs.is_empty() else Rect2()


## Where each part of timeline entry `ci` is drawn: one rectangle for a clip,
## one per track for a linked scene block (on the first track, when its scene
## is gone or empty, so it can still be selected and deleted).
func clip_rects(ci: int) -> Array[Rect2]:
	var c: Dictionary = _clips()[ci]
	var out: Array[Rect2] = []
	for part in arrangement.clip_parts(c):
		var ti := arrangement.track_index(String(part.get("track", "")))
		if ti >= 0:
			out.append(Rect2(bar_to_x(float(c.bar)), track_y(ti) + 2.0, float(c.bars) * bar_px, TRACK_H - 4.0))
	if out.is_empty() and AKArrangement.is_block(c) and not arrangement.tracks.is_empty():
		out.append(Rect2(bar_to_x(float(c.bar)), track_y(0) + 2.0, float(c.bars) * bar_px, TRACK_H - 4.0))
	return out


## Bars a snap step takes ("off": none).
func snap_bars() -> float:
	match snap:
		"bar":
			return 1.0
		"beat":
			return 1.0 / maxf(1.0, float(arrangement.tempo.beats_per_bar))
	return 0.0


func snap_bar(bar: float) -> float:
	var s := snap_bars()
	return roundf(bar / s) * s if s > 0.0 else snappedf(bar, 1e-4)


func clip_at(pos: Vector2) -> int:
	var cs := _clips()
	for i in range(cs.size() - 1, -1, -1):
		for r in clip_rects(i):
			if r.has_point(pos):
				return i
	return -1


func marker_at(x: float) -> int:
	for i in arrangement.markers.size():
		if absf(bar_to_x(float(arrangement.markers[i].bar)) - x) <= EDGE_PX:
			return i
	return -1


func _clips() -> Array:
	return _work if _drag.get("what", "") == "clip" else arrangement.timeline


func _marks() -> Array:
	return _work if _drag.get("what", "") == "marker" else arrangement.markers


# ------------------------------------------------------------------ input

func _gui_input(event: InputEvent) -> void:
	if arrangement == null:
		return
	event = event.xformed_by(Transform2D().scaled(Vector2.ONE / ui_scale))
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and is_inside_tree():
			grab_focus()
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mb.double_click:
				var ci := clip_at(mb.position)
				if ci >= 0:
					_drag = {}
					open_loop.emit(_loop_path(arrangement.timeline[ci].get("loop", "")), ci)
			elif mb.pressed:
				_press(mb.position, mb.alt_pressed)
			else:
				_release(mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_right(mb.position)
			accept_event()
	elif event is InputEventMouseMotion and not _drag.is_empty():
		_motion((event as InputEventMouseMotion).position)
		accept_event()
	elif event is InputEventKey and event.pressed and (event as InputEventKey).keycode in [KEY_DELETE, KEY_BACKSPACE]:
		if selected_clip >= 0:
			delete_clip(selected_clip)
			accept_event()


func _press(pos: Vector2, alt: bool) -> void:
	if pos.y < MARK_H:
		var mi := marker_at(pos.x)
		if mi < 0 and pos.x >= NAME_W:
			var ms := _markers_copy()
			ms.append({name = "section %d" % (ms.size() + 1), bar = maxf(0.0, snap_bar(x_to_bar(pos.x)))})
			selected_marker = ms.size() - 1
			edit.emit("markers", ms, "Add marker")
			selection_changed.emit()
			return
		selected_marker = mi
		selection_changed.emit()
		_work = _markers_copy()
		_drag = {what = "marker", index = mi, from = pos, moved = false}
		return
	if pos.y < tracks_top():
		if pos.x >= NAME_W:
			seek.emit(maxf(0.0, snap_bar(x_to_bar(pos.x))))
		return
	if lane_target != "" and lane_rect().grow(EDGE_PX).has_point(pos) and not lane_info().is_empty():
		var pi := point_at(pos)
		_work = lane_points().duplicate(true)
		if pi < 0:
			# A lane's first point clicked on the dashed line takes the track's
			# own setting exactly, so a fade starts from where the fader is.
			var own := float(lane_info().value)
			var v := own if _work.is_empty() and absf(value_to_y(own) - pos.y) <= EDGE_PX else y_to_value(pos.y)
			_work.append([maxf(0.0, snap_bar(x_to_bar(pos.x))), v])
			pi = _work.size() - 1
		selected_point = pi
		_drag = {what = "point", index = pi, from = pos, moved = true, orig = lane_points().duplicate(true)}
		queue_redraw()
		return
	var ti := y_to_track(pos.y)
	if ti < 0 or pos.x < NAME_W:
		return
	var ci := clip_at(pos)
	if ci < 0:
		if pending_loop != "":
			place_clip(String(arrangement.tracks[ti].name), pending_loop, place_bar(pos.x))
		return
	selected_clip = ci
	selection_changed.emit()
	var r := clip_rect(ci)
	for part_r in clip_rects(ci):
		if part_r.has_point(pos):
			r = part_r
	var mode := "move"
	if r.end.x - pos.x <= EDGE_PX:
		mode = "end"
	elif pos.x - r.position.x <= EDGE_PX:
		mode = "start"
	_work = _timeline_copy()
	if alt and mode == "move":
		_work.append(_work[ci].duplicate())
		ci = _work.size() - 1
	_drag = {what = "clip", mode = mode, index = ci, from = pos, moved = false, orig = _work[ci].duplicate(), copy = alt and mode == "move"}


func _motion(pos: Vector2) -> void:
	if _drag.what == "marker":
		_drag.moved = true
		_work[_drag.index]["bar"] = maxf(0.0, snap_bar(x_to_bar(pos.x)))
		queue_redraw()
		return
	if _drag.what == "point":
		_work[_drag.index] = [maxf(0.0, snap_bar(x_to_bar(pos.x))), y_to_value(pos.y)]
		queue_redraw()
		return
	if pos.distance_to(_drag.from) < 3.0 and not _drag.moved:
		return
	_drag.moved = true
	var o: Dictionary = _drag.orig
	var c: Dictionary = _work[_drag.index]
	var d := x_to_bar(pos.x) - x_to_bar(_drag.from.x)
	match String(_drag.mode):
		"move":
			c["bar"] = maxf(0.0, snap_bar(float(o.bar) + d))
			var ti := y_to_track(clampf(pos.y, tracks_top(), tracks_top() + arrangement.tracks.size() * TRACK_H - 1.0))
			if ti >= 0 and not AKArrangement.is_block(c):
				c["track"] = String(arrangement.tracks[ti].name)
		"end":
			var step := maxf(snap_bars(), 1.0 / maxf(1.0, float(arrangement.tempo.beats_per_bar)))
			c["bars"] = maxf(step, snap_bar(float(o.bar) + float(o.bars) + d) - float(o.bar))
		"start":
			var end := float(o.bar) + float(o.bars)
			var nb := clampf(snap_bar(float(o.bar) + d), 0.0, end - 0.25)
			c["bar"] = nb
			c["bars"] = end - nb
			if not AKArrangement.is_block(c):   # a linked scene always plays from its start
				c["offset_bars"] = maxf(0.0, float(o.get("offset_bars", 0.0)) + nb - float(o.bar))
	queue_redraw()


func _release(pos: Vector2) -> void:
	if _drag.is_empty():
		return
	if _drag.what == "marker":
		var ms := _work
		_drag = {}
		_work = []
		edit.emit("markers", ms, "Move marker")
		return
	if _drag.what == "point":
		var pts := _work
		var moved_to: Array = pts[_drag.index]
		var same: bool = pts == _drag.orig
		_drag = {}
		_work = []
		if same:
			queue_redraw()
			return
		# Two points can't share a bar: the one dragged there wins.
		pts = pts.filter(func(p: Array) -> bool: return is_same(p, moved_to) or absf(float(p[0]) - float(moved_to[0])) > 1e-4)
		_emit_lane(pts, "Automation point")
		selected_point = -1
		for i in lane_points().size():
			if absf(float(lane_points()[i][0]) - float(moved_to[0])) < 1e-4:
				selected_point = i
		queue_redraw()
		return
	if _drag.moved:
		_motion(pos)
	var moved: bool = _drag.moved
	var label: String = "Copy clip" if _drag.copy else {"move": "Move clip", "end": "Clip length", "start": "Clip start"}[_drag.mode]
	var tl := _work
	var idx: int = _drag.index
	_drag = {}
	_work = []
	if moved:
		selected_clip = idx
		edit.emit("timeline", tl, label)
	queue_redraw()


func _right(pos: Vector2) -> void:
	if pos.y < MARK_H:
		var mi := marker_at(pos.x)
		if mi >= 0:
			var ms := _markers_copy()
			ms.remove_at(mi)
			selected_marker = -1
			edit.emit("markers", ms, "Remove marker")
		return
	if lane_target != "" and lane_rect().grow(EDGE_PX).has_point(pos):
		var pi := point_at(pos)
		if pi >= 0:
			remove_point(pi)
		return
	var ci := clip_at(pos)
	if ci >= 0:
		delete_clip(ci)


# ------------------------------------------------------------------ edits

## Put `loop` on `track_name` at `bar` (default length: the loop's bars).
func place_clip(track_name: String, loop: String, bar: float, bars := 0.0, offset := 0.0) -> int:
	var tl := _timeline_copy()
	tl.append({track = track_name, loop = loop, bar = bar, bars = bars if bars > 0.0 else arrangement.source_bars(loop, bar), offset_bars = offset})
	selected_clip = tl.size() - 1
	edit.emit("timeline", tl, "Add clip")
	return selected_clip


func delete_clip(ci: int) -> void:
	var tl := _timeline_copy()
	tl.remove_at(ci)
	selected_clip = -1
	edit.emit("timeline", tl, "Delete clip")


func _timeline_copy() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in arrangement.timeline:
		out.append(c.duplicate(true))
	return out


func _markers_copy() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in arrangement.markers:
		out.append(m.duplicate(true))
	return out


## Where a click or a drop at `x` puts a new clip: the start of the snap step it's in.
func place_bar(x: float) -> float:
	var s := snap_bars()
	return maxf(0.0, floorf(x_to_bar(x) / s) * s if s > 0.0 else x_to_bar(x))


func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if arrangement == null or not data is Dictionary or String((data as Dictionary).get("type", "")) != "files":
		return false
	var pos := at_position / ui_scale
	if y_to_track(pos.y) < 0 or pos.x < NAME_W:
		return false
	for f in (data as Dictionary).get("files", []):
		if AKArrangement.is_audio(String(f)):
			return true
	return false


func _drop_data(at_position: Vector2, data: Variant) -> void:
	var pos := at_position / ui_scale
	var paths := PackedStringArray()
	for f in (data as Dictionary).get("files", []):
		if AKArrangement.is_audio(String(f)):
			paths.append(String(f))
	var ti := y_to_track(pos.y)
	if ti >= 0 and not paths.is_empty():
		files_dropped.emit(paths, String(arrangement.tracks[ti].name), place_bar(pos.x))


## A sound's outline for drawing: [peaks (0..1), its length in seconds].
func _sound_peaks(v: Variant) -> Array:
	var key := _loop_path(v) if not v is Resource or (v as Resource).resource_path != "" else str((v as Resource).get_instance_id())
	if _peaks.has(key):
		return _peaks[key]
	var out := [PackedFloat32Array(), 0.0]
	var s := AKArrangement.sample_of(v)
	if s:
		var sm: Array = s.samples()
		var d: PackedFloat32Array = sm[0]
		var fr := s.frames_at(int(sm[1]), d.size())
		var a := int(fr.start)
		var n := int(fr.end) - a
		var pk := PackedFloat32Array()
		var cols := clampi(n / 64, 1, 600)
		pk.resize(cols)
		for i in cols:
			var m := 0.0
			var i0 := a + i * n / cols
			var i1 := a + (i + 1) * n / cols
			var step := maxi(1, (i1 - i0) / 48)
			for j in range(i0, i1, step):
				m = maxf(m, absf(d[j]))
			pk[i] = m
		out = [pk, float(n) / float(maxi(1, int(sm[1])))]
	if _peaks.size() > 128:
		_peaks.clear()
	_peaks[key] = out
	return out


## Forget the sounds' outlines (after a sound's file or trim changed).
func forget_peaks() -> void:
	_peaks.clear()
	queue_redraw()


static func _loop_path(v: Variant) -> String:
	if v is Resource:
		return (v as Resource).resource_path
	return String(v) if v != null else ""


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(ui_scale, ui_scale))
	draw_rect(Rect2(Vector2.ZERO, size / ui_scale), Color(0.12, 0.13, 0.15))
	if arrangement == null:
		return
	var font := get_theme_default_font()
	var fs := 11
	var w := size.x / ui_scale
	var nt := arrangement.tracks.size()
	var bottom := tracks_top() + nt * TRACK_H
	var bpb := maxi(1, int(arrangement.tempo.beats_per_bar))
	# Bars and beats.
	var bars := ceili(x_to_bar(w))
	for b in bars + 1:
		var x := bar_to_x(b)
		draw_line(Vector2(x, MARK_H), Vector2(x, bottom), Color(1, 1, 1, 0.3 if b % 4 == 0 else 0.14), 1.0)
		if bar_px >= 24.0:
			for k in range(1, bpb):
				var xb := x + k * bar_px / bpb
				draw_line(Vector2(xb, tracks_top()), Vector2(xb, bottom), Color(1, 1, 1, 0.05), 1.0)
		if b % (1 if bar_px >= 30.0 else 4) == 0:
			draw_string(font, Vector2(x + 2, MARK_H + RULER_H - 4), str(b + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 1, Color(0.75, 0.75, 0.75))
	# Sections and markers.
	var secs := arrangement.timeline_sections()
	for si in secs.size():
		var s: Dictionary = secs[si]
		var x0 := bar_to_x(float(s.bar))
		draw_rect(Rect2(x0, 0, float(s.bars) * bar_px, MARK_H), Color(0.2, 0.25, 0.32) if si % 2 == 0 else Color(0.17, 0.21, 0.27))
	var marks := _marks()
	for mi in marks.size():
		var m: Dictionary = marks[mi]
		var x := bar_to_x(float(m.bar))
		var c := Color(1, 0.85, 0.3) if mi == selected_marker else Color(0.9, 0.9, 0.9)
		draw_line(Vector2(x, 0), Vector2(x, bottom), Color(c, 0.6), 1.0)
		draw_string(font, Vector2(x + 3, MARK_H - 5), String(m.name), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
	# Track rows.
	for ti in nt:
		var y := track_y(ti)
		draw_rect(Rect2(0, y, NAME_W - 2.0, TRACK_H - 1.0), Color(0.2, 0.21, 0.25))
		draw_string(font, Vector2(6, y + TRACK_H * 0.5 + 4), String(arrangement.tracks[ti].get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, NAME_W - 10, fs, Color(0.92, 0.92, 0.92))
		draw_line(Vector2(NAME_W, y + TRACK_H), Vector2(w, y + TRACK_H), Color(1, 1, 1, 0.06), 1.0)
	# Clips.
	var cs := _clips()
	for ci in cs.size():
		var entry: Dictionary = cs[ci]
		var block := AKArrangement.is_block(entry)
		var parts := arrangement.clip_parts(entry)
		if parts.is_empty() and block and nt > 0:
			var gone := Rect2(bar_to_x(float(entry.bar)), track_y(0) + 2.0, float(entry.bars) * bar_px, TRACK_H - 4.0)
			draw_rect(gone, Color(0.35, 0.35, 0.38))
			draw_string(font, gone.position + Vector2(4, 15), "%s (no such scene)" % entry.scene, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, gone.size.x - 6.0), fs, Color(0.85, 0.85, 0.85))
			if ci == selected_clip:
				draw_rect(gone.grow(1.0), Color.WHITE, false, 2.0)
		for c: Dictionary in parts:
			var ti := arrangement.track_index(String(c.get("track", "")))
			if ti < 0:
				continue
			var r := Rect2(bar_to_x(float(entry.bar)), track_y(ti) + 2.0, float(entry.bars) * bar_px, TRACK_H - 4.0)
			var col := Color.from_hsv(fposmod(ti * 0.13 + 0.55, 1.0), 0.45, 0.75)
			draw_rect(r, col)
			# Loop repeats inside the clip.
			var l := AKArrangement.loop_of(c.get("loop"))
			if l:
				var lb := float(l.bars)
				var k := ceilf(float(c.get("offset_bars", 0.0)) / lb) * lb - float(c.get("offset_bars", 0.0))
				while k < float(c.bars) - 1e-6:
					if k > 1e-6:
						var xr := r.position.x + k * bar_px
						draw_line(Vector2(xr, r.position.y), Vector2(xr, r.end.y), Color(0, 0, 0, 0.35), 1.0)
					k += lb
			elif AKArrangement.is_audio(c.get("loop")):
				_draw_sound(c, r)
			var name := _loop_path(c.get("loop")).get_file().get_basename().trim_suffix(".sample")
			if name == "" and c.get("loop") is Resource:
				name = String((c.loop as Resource).resource_name)
			if block:
				# A linked scene: a pale stripe along the top, and whose it is.
				draw_rect(Rect2(r.position, Vector2(r.size.x, 3.0)), Color(1, 1, 1, 0.85))
				name = "%s: %s" % [entry.scene, name]
			draw_string(font, r.position + Vector2(4, 16 if block else 15), name, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, r.size.x - 6.0), fs, Color(0.08, 0.08, 0.1))
			if ci == selected_clip:
				draw_rect(r.grow(1.0), Color.WHITE, false, 2.0)
	if lane_target != "":
		_draw_lane(font, fs)
	if playhead_bar >= 0.0:
		var px := bar_to_x(playhead_bar)
		draw_line(Vector2(px, MARK_H), Vector2(px, lane_rect().end.y if lane_target != "" else bottom), Color(1, 0.9, 0.3), 2.0)


## The automation lane: what it moves and its range at the left, the curve
## (held before its first point and after its last), a square per point. A
## lane with no points shows the track's own setting as a dim line.
func _draw_lane(font: Font, fs: int) -> void:
	var r := lane_rect()
	var info := lane_info()
	draw_rect(Rect2(0, r.position.y, NAME_W - 2.0, r.size.y), Color(0.2, 0.21, 0.25))
	draw_rect(r, Color(0.09, 0.1, 0.12))
	if info.is_empty():
		draw_string(font, r.position + Vector2(6, 16), "%s: nothing by that name now" % lane_target, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.8, 0.6, 0.5))
		return
	var label := String(info.label)
	var track := lane_target.get_slice(".", 0)
	draw_string(font, Vector2(6, r.position.y + 14), track, HORIZONTAL_ALIGNMENT_LEFT, NAME_W - 10, fs, Color(0.92, 0.92, 0.92))
	draw_string(font, Vector2(6, r.position.y + 28), label.trim_prefix(track + " "), HORIZONTAL_ALIGNMENT_LEFT, NAME_W - 10, fs - 1, Color(0.75, 0.78, 0.85))
	draw_string(font, Vector2(6, r.position.y + 44), _lane_number(float(info.max)), HORIZONTAL_ALIGNMENT_LEFT, NAME_W - 10, fs - 2, Color(0.6, 0.6, 0.6))
	draw_string(font, Vector2(6, r.end.y - 5), _lane_number(float(info.min)), HORIZONTAL_ALIGNMENT_LEFT, NAME_W - 10, fs - 2, Color(0.6, 0.6, 0.6))
	var bars := ceili(x_to_bar(size.x / ui_scale))
	for b in bars + 1:
		draw_line(Vector2(bar_to_x(b), r.position.y), Vector2(bar_to_x(b), r.end.y), Color(1, 1, 1, 0.12 if b % 4 == 0 else 0.05), 1.0)
	var pts := lane_points()
	var col := Color(0.45, 0.85, 1.0)
	if pts.is_empty():
		var y := value_to_y(float(info.value))
		draw_dashed_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(col, 0.4), 1.0, 6.0)
		draw_string(font, Vector2(r.position.x + 6, r.position.y + 14), "click to add a point", HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 1, Color(0.6, 0.62, 0.68))
		return
	var line := PackedVector2Array()
	line.append(Vector2(r.position.x, value_to_y(float(pts[0][1]))))
	for p: Array in pts:
		line.append(Vector2(bar_to_x(float(p[0])), value_to_y(float(p[1]))))
	line.append(Vector2(r.end.x, value_to_y(float(pts[pts.size() - 1][1]))))
	draw_polyline(line, col, 1.5, true)
	for i in pts.size():
		var c := Vector2(bar_to_x(float(pts[i][0])), value_to_y(float(pts[i][1])))
		draw_rect(Rect2(c - Vector2(3.5, 3.5), Vector2(7, 7)), Color.WHITE if i == selected_point else col)
		if i == selected_point:
			draw_string(font, c + Vector2(7, -5 if c.y > r.position.y + 16.0 else 14), _lane_number(float(pts[i][1])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 1, Color.WHITE)


static func _lane_number(v: float) -> String:
	if absf(v) >= 1000.0:
		return "%.0f" % v
	return ("%.2f" % v).trim_suffix("0").trim_suffix("0").trim_suffix(".")


## An audio clip's waveform: the sound from where the clip starts in it, at
## the timeline's scale, again at each repeat.
func _draw_sound(c: Dictionary, r: Rect2) -> void:
	var pk: Array = _sound_peaks(c.get("loop"))
	var peaks: PackedFloat32Array = pk[0]
	var secs: float = pk[1]
	if peaks.is_empty() or secs <= 0.0:
		return
	var b0 := float(c.get("bar", 0.0))
	var t0 := arrangement.tempo.bar_to_seconds(b0)
	var skip := float(c.get("start_s", 0.0))
	# What dragging the left edge in hid: that much of the sound (or of its pass).
	var lead := t0 - arrangement.tempo.bar_to_seconds(b0 - float(c.get("offset_bars", 0.0)))
	var period := 0.0
	if bool(c.get("repeat", false)):
		var al := arrangement.audio_loop(c.get("loop"), c, 0.0, b0)
		period = arrangement.tempo.bar_to_seconds(b0 + (al.bars if al else 1)) - t0
	var mid := r.position.y + r.size.y * 0.5
	var half := r.size.y * 0.5 - 2.0
	var col := Color(0.05, 0.05, 0.08, 0.55)
	var x := 0.0
	while x < r.size.x:
		var t := arrangement.tempo.bar_to_seconds(b0 + x / bar_px) - t0
		var into := t + lead
		if period > 0.0:
			var pass_now := floori(into / period)
			if x > 0.5 and pass_now != floori((arrangement.tempo.bar_to_seconds(b0 + (x - 1.0) / bar_px) - t0 + lead) / period):
				draw_line(Vector2(r.position.x + x, r.position.y), Vector2(r.position.x + x, r.end.y), Color(0, 0, 0, 0.35), 1.0)
			into = fposmod(into, period)
		into += skip
		if into < secs:
			var h := half * minf(1.0, peaks[clampi(int(into / secs * peaks.size()), 0, peaks.size() - 1)])
			draw_line(Vector2(r.position.x + x, mid - h), Vector2(r.position.x + x, mid + h + 1.0), col, 1.0)
		x += 1.0

