# SPDX-License-Identifier: Apache-2.0
# Writes the General MIDI bank (AKGeneralMidi) to addons/audio_kit/bank/: a patch per
# program (programs/), a recipe per GM drum note and one for the notes around them
# (drums/), and gm_bank.tres. Stale files are removed.
#   godot --headless --path . -s res://addons/audio_kit/tools/make_bank.gd
extends SceneTree


func _init() -> void:
	var dir := AKGeneralMidi.BANK_DIR
	DirAccess.make_dir_recursive_absolute(dir + "drums")
	DirAccess.make_dir_recursive_absolute(dir + "programs")
	var bad := 0
	var keep := {}
	for n in 128:
		keep[AKGeneralMidi.program_path(n)] = true
		bad += _save(AKGeneralMidi.program_patch(n), AKGeneralMidi.program_path(n))
	var notes: Array = AKGeneralMidi.DRUM_NAMES.keys()
	notes.append(0)
	for note: int in notes:
		keep[AKGeneralMidi.drum_path(note)] = true
		bad += _save(AKGeneralMidi.drum_recipe(note), AKGeneralMidi.drum_path(note))
	for sub in ["patches/", "programs/", "drums/"]:
		if not DirAccess.dir_exists_absolute(dir + sub):
			continue
		for f in DirAccess.get_files_at(dir + sub):
			if f.ends_with(".tres") and not keep.has(dir + sub + f):
				DirAccess.remove_absolute(dir + sub + f)
				print("gone  %s" % (dir + sub + f))
	if DirAccess.dir_exists_absolute(dir + "patches") and DirAccess.get_files_at(dir + "patches").is_empty():
		DirAccess.remove_absolute(dir + "patches")
	bad += _save(AKGeneralMidi.make_bank(), AKGeneralMidi.DEFAULT_BANK)
	print("%d failed" % bad)
	quit(1 if bad else 0)


func _save(r: Resource, path: String) -> int:
	var err := ResourceSaver.save(r, path)
	print("%s  %s" % ["ok  " if err == OK else "FAIL", path])
	return 0 if err == OK else 1
