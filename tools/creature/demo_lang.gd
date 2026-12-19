# SPDX-License-Identifier: Apache-2.0
## Creatures speaking the languages: godot --headless --path . -s res://tools/creature/demo_lang.gd -- <out dir> [species] [languages ...]
extends SceneTree

const Creature := preload("res://tools/creature/creature.gd")
const Species := preload("res://tools/creature/species.gd")
const Languages := preload("res://tools/creature/languages.gd")
const LINES := ["The birch canoe slid on the smooth planks.", "Four hours of steady work faced us. Where did you come from?"]


func _init() -> void:
	AK.disk_cache = false
	var a := OS.get_cmdline_user_args()
	var who: PackedStringArray = [a[1]] if a.size() > 1 and a[1] != "all" else PackedStringArray(Species.NAMES)
	for n in who:
		for l: String in (a.slice(2) if a.size() > 2 else Languages.NAMES):
			for i in LINES.size():
				var r := Creature.say(LINES[i], Species.get_species(n), Languages.get_language(l))
				var b: AKBuffer = r.buf
				b.apply_gain(db_to_linear(-18.0 - AKDynamics.lufs(b)))
				AKDynamics.limit(b, -1.0)
				b.save_wav("%s/%s_%s_%d.wav" % [a[0], n, l, i])
				if n == who[0]:
					var ws := PackedStringArray()
					for w: Dictionary in r.plan.words:
						ws.append(w.sounds)
					print("XX %s %.1f s: %s" % [l, b.frames() / float(b.sample_rate), " ".join(ws)])
	quit()
