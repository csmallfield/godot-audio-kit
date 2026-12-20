# SPDX-License-Identifier: Apache-2.0
@tool
## Automation: a value drawn over a song's time, moving a track's level, pan,
## reverb send or one setting of one of its insert effects while it plays.
##
## A lane in a song (AKSong.group_automation) is
##
##   {group = "bass", kind = "gain", points = [[time_s, value], ...]}
##   {group = "pad", kind = "fx", index = 0, key = "cutoff_hz", points = [...]}
##
## `kind` is "gain" (dB), "pan" (-1..1), "send" (0..1) or "fx" (a setting of the
## group's insert `index`, counted from 0). The value runs in straight lines
## between the points, and holds before the first and after the last. A
## setting named *_hz moves evenly in ratio between two points (an octave
## takes as long wherever it is).
##
## Level, pan and send are worked out for every sample. An effect's setting is
## set at the start of every STEP samples while it moves. Bakes (AKSong.render)
## and the live mixer (ak::LiveCore, through AKLive) use the same points and
## the same sums, so a bake is what plays.
class_name AKAutomation
extends RefCounted

## Samples between two changes of an automated effect setting.
const STEP := 256
const KINDS := ["gain", "pan", "send", "fx"]


## A lane's points as sample positions: [frames (PackedInt64Array, rising),
## values (PackedFloat64Array)], `offset` samples later.
static func curve(points: Array, sr: int, offset := 0) -> Array:
	var pts := points.duplicate()
	pts.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var frames := PackedInt64Array()
	var values := PackedFloat64Array()
	for p: Array in pts:
		var f := offset + roundi(float(p[0]) * sr)
		if not frames.is_empty() and f <= frames[frames.size() - 1]:
			f = frames[frames.size() - 1] + 1
		frames.append(f)
		values.append(float(p[1]))
	return [frames, values]


## The value of a curve at a sample (ak::Curve::eval).
static func value_at(frames: PackedInt64Array, values: PackedFloat64Array, frame: int) -> float:
	var n := frames.size()
	if n == 0:
		return 0.0
	if frame <= frames[0]:
		return values[0]
	if frame >= frames[n - 1]:
		return values[n - 1]
	var at := frames.bsearch(frame + 1) - 1   # the last point at or before `frame`
	var a := values[at]
	var b := values[at + 1]
	if a == b:
		return a
	return a + (b - a) * (float(frame - frames[at]) / float(frames[at + 1] - frames[at]))


## The part of a curve that plays over samples [from, to): its points there,
## with one at each end holding the value the whole curve has there, so curves
## for stretches played one after another (a looped section) can be joined.
static func window(frames: PackedInt64Array, values: PackedFloat64Array, from: int, to: int) -> Array:
	var of := PackedInt64Array()
	var ov := PackedFloat64Array()
	if frames.is_empty() or to <= from:
		return [of, ov]
	of.append(from)
	ov.append(value_at(frames, values, from))
	for i in frames.size():
		if frames[i] > from and frames[i] < to - 1:
			of.append(frames[i])
			ov.append(values[i])
	if to - 1 > from:
		of.append(to - 1)
		ov.append(value_at(frames, values, to - 1))
	return [of, ov]


## Scale a buffer by a level curve in dB, sample by sample.
static func apply_gain(buf: AKBuffer, frames: PackedInt64Array, values: PackedFloat64Array) -> void:
	_apply(buf, frames, values, 0)


## Balance a buffer by a pan curve (-1..1): the left or the right turned down.
static func apply_pan(buf: AKBuffer, frames: PackedInt64Array, values: PackedFloat64Array) -> void:
	_apply(buf, frames, values, 1)


## Scale a buffer by a curve of plain gains (a send level).
static func apply_scale(buf: AKBuffer, frames: PackedInt64Array, values: PackedFloat64Array) -> void:
	_apply(buf, frames, values, 2)


static func _apply(buf: AKBuffer, frames: PackedInt64Array, values: PackedFloat64Array, mode: int) -> void:
	var n := buf.frames()
	var np := frames.size()
	if n == 0 or np == 0:
		return
	var l := buf.l
	var r := buf.r
	# Stretch by stretch: held before the first point, a line between each
	# pair (from a point up to the sample before the next), held after the last.
	var first := clampi(int(frames[0]), 0, n)
	_run(l, r, 0, first, mode, values[0], values[0], 0, 1.0)
	for k in np - 1:
		var s := clampi(int(frames[k]), 0, n)
		var e := clampi(int(frames[k + 1]), 0, n)
		_run(l, r, s, e, mode, values[k], values[k + 1], int(frames[k]), float(frames[k + 1] - frames[k]))
	_run(l, r, clampi(int(frames[np - 1]), 0, n), n, mode, values[np - 1], values[np - 1], 0, 1.0)
	buf.l = l
	buf.r = r


static func _run(l: PackedFloat32Array, r: PackedFloat32Array, from: int, to: int, mode: int, a: float, b: float, f0: int, span: float) -> void:
	if to <= from:
		return
	if a == b:
		match mode:
			0:
				var g := pow(10.0, a / 20.0)
				for j in range(from, to):
					l[j] = l[j] * g
					r[j] = r[j] * g
			1:
				if a > 0.0:
					for j in range(from, to):
						l[j] = l[j] * (1.0 - a)
				elif a < 0.0:
					for j in range(from, to):
						r[j] = r[j] * (1.0 + a)
			_:
				for j in range(from, to):
					l[j] = l[j] * a
					r[j] = r[j] * a
		return
	for j in range(from, to):
		var v := a + (b - a) * (float(j - f0) / span)
		match mode:
			0:
				var g := pow(10.0, v / 20.0)
				l[j] = l[j] * g
				r[j] = r[j] * g
			1:
				if v > 0.0:
					l[j] = l[j] * (1.0 - v)
				elif v < 0.0:
					r[j] = r[j] * (1.0 + v)
			_:
				l[j] = l[j] * v
				r[j] = r[j] * v


## True when a lane's value moves evenly in ratio (settings named *_hz).
static func is_ratio(lane: Dictionary) -> bool:
	return String(lane.get("kind", "")) == "fx" and String(lane.get("key", "")).ends_with("_hz")


## A lane's value at `t_s` seconds of the song.
static func lane_value(lane: Dictionary, t_s: float) -> float:
	var pts: Array = lane.get("points", [])
	if pts.is_empty():
		return 0.0
	var sorted := pts.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	if t_s <= float(sorted[0][0]):
		return float(sorted[0][1])
	for i in range(1, sorted.size()):
		var a: Array = sorted[i - 1]
		var b: Array = sorted[i]
		if t_s <= float(b[0]):
			var u := (t_s - float(a[0])) / maxf(1e-9, float(b[0]) - float(a[0]))
			if is_ratio(lane) and float(a[1]) > 0.0 and float(b[1]) > 0.0:
				return float(a[1]) * pow(float(b[1]) / float(a[1]), u)
			return lerpf(float(a[1]), float(b[1]), u)
	return float(sorted[sorted.size() - 1][1])


## The changes automation makes to a chain of insert effects over song time
## [from_s, to_s): {frames (PackedInt64Array, samples from song time 0), indices
## (PackedInt32Array: which effect of the running chain, effects of no type
## left out), compiled (the effect's settings then, AKStreamFx.compile)}.
## `specs` are the chain's effect specs and `lanes` the "fx" lanes on it. Each
## automated effect is set at `from_s`, then at every STEP samples (counted
## from song time 0) while one of its settings moves, and at each point.
static func fx_events(specs: Array, lanes: Array, sr: int, from_s := 0.0, to_s := INF) -> Dictionary:
	var frames := PackedInt64Array()
	var indices := PackedInt32Array()
	var compiled := []
	var by_index := {}
	for lane: Dictionary in lanes:
		var i := int(lane.get("index", -1))
		if i < 0 or i >= specs.size() or (lane.get("points", []) as Array).is_empty():
			continue
		if not by_index.has(i):
			by_index[i] = []
		by_index[i].append(lane)
	var from_f := roundi(from_s * sr)
	var to_f := roundi(to_s * sr) if is_finite(to_s) else -1
	var rows := []   # [frame, chain index, compiled]
	for i: int in by_index:
		var ci := 0   # the effect's place in the running chain
		var typed := int(AKStreamFx.compile(specs[i]).get("type", 0)) > 0
		for k in i:
			if int(AKStreamFx.compile(specs[k]).get("type", 0)) > 0:
				ci += 1
		if not typed:
			continue
		var at := {from_f: true}
		for lane: Dictionary in by_index[i]:
			var c := curve(lane.points, sr)
			var fr: PackedInt64Array = c[0]
			var vs: PackedFloat64Array = c[1]
			for k in fr.size():
				if fr[k] > from_f and (to_f < 0 or fr[k] < to_f):
					at[int(fr[k])] = true
				if k + 1 < fr.size() and vs[k] != vs[k + 1]:
					var g := (int(fr[k]) / STEP + 1) * STEP
					while g < fr[k + 1]:
						if g > from_f and (to_f < 0 or g < to_f):
							at[g] = true
						g += STEP
		var fs := at.keys()
		fs.sort()
		var last: Variant = null
		for f: int in fs:
			var spec: Dictionary = (specs[i] as Dictionary).duplicate(true)
			for lane: Dictionary in by_index[i]:
				spec[String(lane.key)] = lane_value(lane, float(f) / sr)
			var c2 := AKStreamFx.compile(spec)
			if last != null and c2 == last:
				continue
			last = c2
			rows.append([f, ci, c2])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for row: Array in rows:
		frames.append(int(row[0]))
		indices.append(int(row[1]))
		compiled.append(row[2])
	return {frames = frames, indices = indices, compiled = compiled}
