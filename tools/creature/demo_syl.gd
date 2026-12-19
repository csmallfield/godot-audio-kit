# SPDX-License-Identifier: Apache-2.0
## Syllables said exactly: godot --headless --path . -s res://tools/creature/demo_syl.gd -- <out dir> [key=value ...]
## (sounds: S sh, X kh, T th, C ch; see creature.gd)
extends SceneTree

const Creature := preload("res://tools/creature/creature.gd")
const Species := preload("res://tools/creature/species.gd")
const Languages := preload("res://tools/creature/languages.gd")
const SENTENCES := ["The birch canoe slid on the smooth planks.", "Four hours of steady work faced us. Where did you come from?"]
const LINES := {cv = "kaa, koo, daa, doo, baa, boo.", cl = "spht, Sk, kSa, ptht.", mix = "kaSpo dobaSk, kSaa bopta doo."}
const VOICES := [["mogg", "wanderer", 0.7], ["skrit", "trader", 0.7], ["ulkha", "seer", 0.7]]


func _init() -> void:
	AK.disk_cache = false
	var a := OS.get_cmdline_user_args()
	for v: Array in VOICES:
		var sp := Species.between(Species.get_species(v[0]), Species.get_species(v[1]), v[2])
		sp.hiss = float(sp.get("hiss", 0.5)) * 0.35
		sp.hiss_top = minf(float(sp.get("hiss_top", 6000.0)), 4500.0)
		sp.fricative = 0.4
		sp.raw = true
		for kv: String in a.slice(1):
			sp[kv.get_slice("=", 0)] = kv.get_slice("=", 1).to_float()
		for li in SENTENCES.size():
			for l: String in ["fused", "clipped"]:
				var q := sp.duplicate()
				q.raw = false
				var r := Creature.say(SENTENCES[li], q, Languages.get_language(l))
				var b: AKBuffer = r.buf
				b.apply_gain(db_to_linear(-18.0 - AKDynamics.lufs(b)))
				AKDynamics.limit(b, -1.0)
				b.save_wav("%s/%s_%s_%d.wav" % [a[0], v[0], l, li])
				if v[0] == "mogg":
					var ws := PackedStringArray()
					for w: Dictionary in r.plan.words:
						ws.append(w.sounds)
					print("XX %s: %s" % [l, " ".join(ws)])
		for k: String in LINES:
			var r := Creature.say(LINES[k], sp)
			var b: AKBuffer = r.buf
			b.apply_gain(db_to_linear(-18.0 - AKDynamics.lufs(b)))
			AKDynamics.limit(b, -1.0)
			b.save_wav("%s/%s_%s.wav" % [a[0], v[0], k])
			var ws := PackedStringArray()
			for w: Dictionary in r.plan.words:
				ws.append(w.sounds)
			print("XX %s %s: %s" % [v[0], k, " ".join(ws)])
	quit()
