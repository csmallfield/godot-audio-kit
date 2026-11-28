# SPDX-License-Identifier: Apache-2.0
## A strip to draw a custom LFO's points on (-1 at the bottom, 1 at the top, one cycle across).
## Drag to draw; each stroke ends in one `edited` signal with the new points, so a stroke is one
## undoable edit. `step` draws the shape held (as `interp = "step"` plays it) instead of joined.
@tool
class_name AKPointsStrip
extends Control

## At the end of a stroke: the points, rounded to 0.001, as an Array of floats.
signal edited(points: Array)

var points := PackedFloat32Array([0.0, 0.0])
var step := false

var _drawing := false
var _last := -1


func _init() -> void:
	custom_minimum_size = Vector2(0, 72)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Drag to draw the shape: one cycle, left to right"


## The point under x (0..1 across the strip).
func index_at(x: float) -> int:
	return clampi(floori(x * points.size()), 0, points.size() - 1)


## Set the point under `x` (0..1 across) to `v` (-1..1), joining from the last point drawn in this
## stroke so a fast drag leaves no gaps.
func paint(x: float, v: float) -> void:
	var i := index_at(x)
	v = clampf(v, -1.0, 1.0)
	if _last >= 0 and _last != i:
		var from := points[_last]
		var n := absi(i - _last)
		var dir := signi(i - _last)
		for k in range(1, n):
			points[_last + dir * k] = lerpf(from, v, float(k) / n)
	points[i] = v
	_last = i
	queue_redraw()


## End a stroke: emit the points.
func finish() -> void:
	_last = -1
	var out := []
	for v in points:
		out.append(snappedf(v, 0.001))
	edited.emit(out)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := ev as InputEventMouseButton
		if mb.pressed:
			_drawing = true
			_last = -1
			_paint_at(mb.position)
		elif _drawing:
			_drawing = false
			finish()
		accept_event()
	elif ev is InputEventMouseMotion and _drawing:
		_paint_at((ev as InputEventMouseMotion).position)
		accept_event()


func _paint_at(pos: Vector2) -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	paint(pos.x / size.x, 1.0 - 2.0 * pos.y / size.y)


## `pts` stretched or squeezed to `n` points (linear between them).
static func resample(pts: PackedFloat32Array, n: int) -> Array:
	var out := []
	if pts.is_empty():
		pts = PackedFloat32Array([0.0, 0.0])
	for k in n:
		var t := float(k) * (pts.size() - 1) / maxf(1.0, n - 1)
		var a := floori(t)
		var b := mini(a + 1, pts.size() - 1)
		out.append(snappedf(lerpf(pts[a], pts[b], t - a), 0.001))
	return out


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.09, 0.11))
	draw_line(Vector2(0, h * 0.5), Vector2(w, h * 0.5), Color(1, 1, 1, 0.15))
	var n := points.size()
	if n == 0:
		return
	var col := Color(0.45, 0.8, 1.0)
	var y := func(v: float) -> float: return (1.0 - v) * 0.5 * h
	if step:
		for k in n:
			var x0 := w * k / n
			var x1 := w * (k + 1) / n
			draw_line(Vector2(x0, y.call(points[k])), Vector2(x1, y.call(points[k])), col, 2.0)
			if k + 1 < n:
				draw_line(Vector2(x1, y.call(points[k])), Vector2(x1, y.call(points[k + 1])), col, 1.0)
	else:
		var line := PackedVector2Array()
		for k in n:
			line.append(Vector2(w * (k + 0.5) / n, y.call(points[k])))
		draw_polyline(line, col, 2.0)
		for v in line:
			draw_circle(v, 2.5, col)
