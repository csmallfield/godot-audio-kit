# SPDX-License-Identifier: Apache-2.0
## Mixes one-shot hits (rendered buffers) for live play, with choke groups that fade the way a
## bake's do: a hit in a group stops the group's ringing hits over AK.CHOKE_FADE_S, with the same
## ramp as AK.cut (the bake's ramp ends where the next hit starts; live, the next hit is now, so the
## ramp starts there). AKMidiRouter plays channel 10 through one, feeding an AudioStreamGenerator.
##
##   var m := AKHitMixer.new()
##   m.play(open_hat_buffer, 0.8, "hats")
##   var a := m.mix(512)              # frames as Vector2 (left, right)
##   m.play(closed_hat_buffer, 0.8, "hats")   # the open hat fades out over 3 ms
class_name AKHitMixer
extends RefCounted

## At most this many hits sound at once; a new one past it replaces the oldest.
var polyphony := 32
var sample_rate := 48000

# Each hit: [left, right, position, gain, group, fade samples done (-1: not fading)].
var _hits: Array = []


## Start `buf` now at `gain`; a non-empty `group` first chokes the group's ringing hits.
func play(buf: AKBuffer, gain := 1.0, group := "") -> void:
	if group != "":
		choke(group)
	if _hits.size() >= polyphony:
		_hits.remove_at(0)
	_hits.append([buf.l, buf.r, 0, gain, group, -1])


## Fade out the group's ringing hits over AK.CHOKE_FADE_S.
func choke(group: String) -> void:
	for h: Array in _hits:
		if h[4] == group and int(h[5]) < 0:
			h[5] = 0


## Hits still sounding (fading ones included).
func active() -> int:
	return _hits.size()


func stop_all() -> void:
	_hits.clear()


## The next `frames` frames of the mix.
func mix(frames: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frames)
	out.fill(Vector2.ZERO)
	var fade := fade_frames()
	var keep: Array = []
	for h: Array in _hits:
		var l: PackedFloat32Array = h[0]
		var r: PackedFloat32Array = h[1]
		var pos: int = h[2]
		var g: float = h[3]
		var fd: int = h[5]
		var n := mini(frames, l.size() - pos)
		if fd >= 0:
			n = mini(n, fade - fd)
		for i in n:
			var gi := g
			if fd >= 0:
				# AK.cut's ramp: (fade - k) / (fade + 1) for the k-th sample of the fade.
				gi = g * float(fade - fd - i) / float(fade + 1)
			out[i] += Vector2(l[pos + i], r[pos + i]) * gi
		h[2] = pos + n
		if fd >= 0:
			h[5] = fd + n
		if int(h[2]) < l.size() and (fd < 0 or int(h[5]) < fade):
			keep.append(h)
	_hits = keep
	return out


## The choke fade's length in frames (as AK.cut's).
func fade_frames() -> int:
	return maxi(1, roundi(AK.CHOKE_FADE_S * sample_rate))
