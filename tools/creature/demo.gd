# SPDX-License-Identifier: Apache-2.0
## Speaks the demo lines: godot --headless --path . -s res://tools/creature/demo.gd -- <out dir> [species ...]
extends SceneTree

const Creature := preload("res://tools/creature/creature.gd")
const Species := preload("res://tools/creature/species.gd")
const LINES := ["Chk! N'chk ptaa. Goruwa'ka neshaam tchiko?", "The birch canoe slid on the smooth planks.", "Nice work, congratulations! Where did you come from?"]


func _init() -> void:
	AK.disk_cache = false
	var a := OS.get_cmdline_user_args()
	var dir: String = a[0]
	for n: String in (a.slice(1) if a.size() > 1 else Species.NAMES):
		for i in LINES.size():
			var t0 := Time.get_ticks_msec()
			var r := Creature.say(LINES[i], Species.get_species(n))
			var ms := Time.get_ticks_msec() - t0
			var b: AKBuffer = r.buf
			var info := ""
			for k: String in r.layers:
				info += " %s %.1f" % [k, AKDynamics.lufs(r.layers[k])]
				r.layers[k].save_wav("%s/%s_%d_%s.wav" % [dir, n, i, k])
			var raw := AKDynamics.lufs(b)
			b.apply_gain(db_to_linear(-18.0 - raw))
			var pk := b.peak()
			if pk > db_to_linear(-1.0):
				AKDynamics.limit(b, -1.0)
			b.save_wav("%s/%s_%d.wav" % [dir, n, i])
			print("XX %s %d: %.1f s, %d ms, raw %.1f LUFS, peak at -18: %.1f dB |%s" % [n, i, b.frames() / float(b.sample_rate), ms, raw, linear_to_db(pk), info])
	# A conversation.
	if a.size() < 2:
		var talk := [["bleep", "Boo weep! Twee'ip rrrr tikaboo.", -0.3], ["wozz", "Wogga dooba. Grawna wakadoo.", 0.3], ["bleep", "Pii?", -0.3], ["wozz", "Nawooga zeeboo.", 0.3], ["bleep", "Wooo... chiwala tee!", -0.3],
			["mogg", "Chaa! Oorr'ka m'tokuwa?", -0.35], ["skrit", "N'chk. Ptaka rreshi tchaa.", 0.35], ["mogg", "Who sent you?", -0.35], ["skrit", "Chk... kh'ree ptch?", 0.35], ["mogg", "Hmm. M'gooruba.", -0.35]]
		var mix := AKBuffer.new(AK.sample_rate * 60, AK.sample_rate)
		var t := 0.1
		for l: Array in talk:
			var r := Creature.say(l[1], Species.get_species(l[0]))
			var b: AKBuffer = r.buf
			b.apply_gain(db_to_linear(-18.0 - AKDynamics.lufs(b)))
			AKDynamics.limit(b, -3.0)
			for i in b.frames():
				b.l[i] *= cos((float(l[2]) + 1.0) * PI / 4.0) * 1.3
				b.r[i] *= sin((float(l[2]) + 1.0) * PI / 4.0) * 1.3
			b.mix_into(mix, roundi(t * mix.sample_rate), 1.0)
			print("XX talk %.1f %s: %s" % [t, l[0], l[1]])
			t += float(r.plan.dur) + 0.02
		mix.resize(roundi((t + 1.2) * mix.sample_rate))
		AKDynamics.limit(mix, -1.0)
		mix.save_wav("%s/talk.wav" % dir)
	quit()
