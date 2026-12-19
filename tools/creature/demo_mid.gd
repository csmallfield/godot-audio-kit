# SPDX-License-Identifier: Apache-2.0
## Deep to human in steps: godot --headless --path . -s res://tools/creature/demo_mid.gd -- <out dir> <hiss scale> [pair] [steps,] [key=value ...]
extends SceneTree

const Creature := preload("res://tools/creature/creature.gd")
const Species := preload("res://tools/creature/species.gd")
const Languages := preload("res://tools/creature/languages.gd")
const PAIRS := [["mogg", "wanderer", "clipped"], ["ulkha", "seer", "tonal"], ["skrit", "trader", "rolling"]]
const STEPS := [0.0, 0.25, 0.4, 0.55, 0.7, 1.0]
const LINE := "Four hours of steady work faced us. Where did you come from?"


func _init() -> void:
	AK.disk_cache = false
	var a := OS.get_cmdline_user_args()
	var hush := float(a[1]) if a.size() > 1 else 1.0
	var pairs := PAIRS.filter(func(q: Array) -> bool: return a.size() < 3 or a[2] == "all" or q[0] == a[2])
	var steps: Array = STEPS if a.size() < 4 or a[3] == "all" else Array(a[3].split(",")).map(func(v: String) -> float: return v.to_float())
	var tag := ""
	for pr: Array in pairs:
		for t: float in steps:
			var sp := Species.between(Species.get_species(pr[0]), Species.get_species(pr[1]), t)
			sp.hiss = float(sp.get("hiss", 0.5)) * hush
			sp.hiss_top = minf(float(sp.get("hiss_top", 6000.0)), 4500.0)
			for kv: String in a.slice(4):
				if kv.get_slice("=", 0) in ["accent", "fx", "inside"]:
					sp.erase(kv.get_slice("=", 0))
				else:
					sp[kv.get_slice("=", 0)] = kv.get_slice("=", 1).to_float()
				tag = "_" + kv.get_slice("=", 0) if a.size() == 5 else "_x"
			var r := Creature.say(LINE, sp, Languages.get_language(pr[2]))
			var b: AKBuffer = r.buf
			b.apply_gain(db_to_linear(-18.0 - AKDynamics.lufs(b)))
			AKDynamics.limit(b, -1.0)
			b.save_wav("%s/%s_%d%s.wav" % [a[0], pr[0], roundi(t * 100.0), tag])
			print("XX %s %d: note %.1f size %.1f" % [pr[0], roundi(t * 100.0), float(sp.note), float(sp.get("size", 0.0))])
	quit()
