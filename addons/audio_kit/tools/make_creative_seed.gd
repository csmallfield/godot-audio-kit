# SPDX-License-Identifier: Apache-2.0
# Writes the creative library's seed sounds (docs/flavor.md, "The creative library") into the
# kit's addons/audio_kit/patches/creative/ the way the Flavor page's Promote does (Promote itself
# writes to the project's res://audio/patches/creative/): levelled, with
# their knob positions, two macros, a category and library metadata. Run it again after
# Flavor's recipes are retuned, so the shipped files match what the knobs now build:
#   godot --headless --path . -s res://addons/audio_kit/tools/make_creative_seed.gd
# Sounds you promoted yourself are left alone; only these names are rewritten.
extends SceneTree

## [name, category, settings].
const SEED := [
	["Cave Dweller", "voice", {body = "voice", hum_sing = -0.8, haunted = 0.7, murky_sparkly = -0.5, dry_drenched = 0.6, lean_beefy = 0.4, steady_wonky = 0.2}],
	["Haunted Choir", "voice", {body = "voice", hum_sing = 0.8, haunted = 0.8, solo_crowd = 0.6, pluck_bloom = 0.5, dry_drenched = 0.5}],
	["Struck Glass Marimba", "perc", {body = "mallet", soft_struck = 0.8, woody_glassy = 0.7, murky_sparkly = 0.3, dry_drenched = 0.3}],
	["Grainy Wind", "fx", {body = "pipe", smooth_grainy = 0.85, haunted = 0.3, pluck_bloom = 0.6, murky_sparkly = 0.2, dry_drenched = 0.6, still_swirl = 0.3}],
	["Soft Pipe", "woodwind", {body = "pipe", soft_struck = -0.8, smooth_grainy = -0.7, hum_sing = 0.3, dry_drenched = 0.4, solo_crowd = -0.6}],
	["Funk String", "pluck", {body = "pluck", shut_quack = 0.8, soft_struck = 0.6, silky_gritty = 0.4, lean_beefy = 0.3, stiff_slinky = 0.1}],
	["Ghost Piano", "keys", {body = "epiano", haunted = 0.6, still_swirl = 0.35, murky_sparkly = -0.3, dry_drenched = 0.5, steady_wonky = 0.3}],
	["Drowned Bell", "bell", {body = "bell", haunted = 0.5, lean_beefy = 0.3, dry_drenched = 0.7, murky_sparkly = -0.4}],
]


func _init() -> void:
	var lab := AKFlavorLab.new()
	root.add_child(lab)
	# Into the kit's folder, not the project's creative library where Promote writes.
	lab.creative_dir = AKPatchLibrary.CREATIVE_DIR
	for s: Array in SEED:
		lab.set_settings(s[2])
		var path := lab.promote(s[0], s[1], true)
		print("%s  %s  %s" % ["ok  " if path != "" else "FAIL", path, ", ".join(lab.last_macros)])
	lab.queue_free()
	quit()
