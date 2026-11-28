# SPDX-License-Identifier: Apache-2.0
# Writes the General MIDI bank (AKGeneralMidi) to addons/audio_kit/bank/: a patch per
# rebuilt program (programs/), a patch per family that still has programs to rebuild
# (patches/), a recipe per drum lane, and gm_bank.tres. Stale files are removed.
#   godot --headless --path . -s res://addons/audio_kit/tools/make_bank.gd
extends SceneTree


func _init() -> void:
	var dir := AKGeneralMidi.BANK_DIR
	DirAccess.make_dir_recursive_absolute(dir + "patches")
	DirAccess.make_dir_recursive_absolute(dir + "drums")
	DirAccess.make_dir_recursive_absolute(dir + "programs")
	var bad := 0
	var keep := {}
	for i in 16:
		var path := dir + "patches/gm_%s.tres" % AKGeneralMidi.FAMILIES[i]
		if AKGeneralMidi.family_rebuilt(i):
			continue
		keep[path] = true
		bad += _save(AKGeneralMidi.family_patch(i), path)
	for n in AKGeneralMidi.REBUILT:
		keep[AKGeneralMidi.program_path(n)] = true
		bad += _save(AKGeneralMidi.program_patch(n), AKGeneralMidi.program_path(n))
	for sub in ["patches/", "programs/"]:
		for f in DirAccess.get_files_at(dir + sub):
			if f.ends_with(".tres") and not keep.has(dir + sub + f):
				DirAccess.remove_absolute(dir + sub + f)
				print("gone  %s" % (dir + sub + f))
	var lanes: Array = AKGeneralMidi.DRUM_LANES.keys()
	lanes.append("perc")
	for lane in lanes:
		bad += _save(AKGeneralMidi.drum_recipe(lane), dir + "drums/%s.tres" % lane)
	bad += _save(AKGeneralMidi.make_bank(), AKGeneralMidi.DEFAULT_BANK)
	print("%d failed" % bad)
	quit(1 if bad else 0)


func _save(r: Resource, path: String) -> int:
	var err := ResourceSaver.save(r, path)
	print("%s  %s" % ["ok  " if err == OK else "FAIL", path])
	return 0 if err == OK else 1
