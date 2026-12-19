# SPDX-License-Identifier: Apache-2.0
## The halfway voices in every language: godot --headless --path . -s res://tools/creature/demo_vs.gd -- <out dir>
extends SceneTree

const Creature := preload("res://tools/creature/creature.gd")
const Species := preload("res://tools/creature/species.gd")
const Languages := preload("res://tools/creature/languages.gd")
const LINES := ["The birch canoe slid on the smooth planks.", "Four hours of steady work faced us. Where did you come from?"]
const VOICES := [["mogg", "wanderer", 0.7], ["skrit", "trader", 0.7], ["ulkha", "seer", 0.7]]


func _init() -> void:
	AK.disk_cache = false
	var a := OS.get_cmdline_user_args()
	for v: Array in VOICES:
		var sp := Species.between(Species.get_species(v[0]), Species.get_species(v[1]), v[2])
		sp.hiss = float(sp.get("hiss", 0.5)) * 0.35
		sp.hiss_top = minf(float(sp.get("hiss_top", 6000.0)), 4500.0)
		sp.fricative = 0.4
		for l: String in Languages.NAMES:
			for i in LINES.size():
				var b: AKBuffer = Creature.say(LINES[i], sp, Languages.get_language(l)).buf
				b.apply_gain(db_to_linear(-18.0 - AKDynamics.lufs(b)))
				AKDynamics.limit(b, -1.0)
				b.save_wav("%s/%s_%s_%d.wav" % [a[0], v[0], l, i])
	quit()
