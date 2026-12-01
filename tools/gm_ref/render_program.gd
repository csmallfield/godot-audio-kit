# SPDX-License-Identifier: Apache-2.0
# Renders a GM program's notes, one WAV per note and velocity, for tools/gm_ref/measure.py.
#   godot --headless --path . -s res://tools/gm_ref/render_program.gd -- <program or patch.tres> <out_dir>
#       [--notes 21,27,...] [--vels 0.16,0.32,...] [--gate 4.0] [--length 5.0] [--chord] [--sr 44100] [--no-pan]
# Files: <out_dir>/<program>_<note>_v<velocity 0-127>.wav, and with --chord
# <out_dir>/<program>_chord60_v<velocity>.wav (C4 E4 G4 C5). A patch file (a reference, such as a
# converted DX7 patch from the library folder) renders as program 999. --no-pan drops the patch's pan rows
# (an autopan tremolo swings the mid that measure.py reads).
extends SceneTree


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 2:
		printerr("usage: <program> <out_dir> [--notes ..] [--vels ..] [--gate s] [--length s] [--chord] [--sr n]")
		quit(1)
		return
	var program := 999 if a[0].ends_with(".tres") else int(a[0])
	var out := a[1]
	var notes: Array = [36, 48, 60, 72, 84]
	var vels: Array = [0.3, 0.6, 1.0]
	var gate := 1.5
	var length := 2.5
	var chord := false
	var sr := 44100
	var no_pan := false
	var i := 2
	while i < a.size():
		match a[i]:
			"--notes":
				notes = Array(a[i + 1].split(",")).map(func(s: String) -> int: return int(s))
				i += 1
			"--vels":
				vels = Array(a[i + 1].split(",")).map(func(s: String) -> float: return float(s))
				i += 1
			"--gate":
				gate = float(a[i + 1])
				i += 1
			"--length":
				length = float(a[i + 1])
				i += 1
			"--sr":
				sr = int(a[i + 1])
				i += 1
			"--chord":
				chord = true
			"--no-pan":
				no_pan = true
		i += 1
	DirAccess.make_dir_recursive_absolute(out)
	var p: AKPatch = load(a[0]) if program == 999 else AKGeneralMidi.program_patch(program)
	if p == null:
		printerr("can't load ", a[0])
		quit(1)
		return
	if no_pan:
		p = p.duplicate(true)
		p.mods = p.mods.filter(func(m: Dictionary) -> bool: return m.get("dest", "") != "pan")
	for v: float in vels:
		var v127 := roundi(v * 127.0)
		for n: int in notes:
			var buf := AKSynth.render_notes(p, [{time_s = 0.0, note = n, velocity = v, length_s = gate}], length, sr)
			buf.save_wav(out.path_join("%03d_%03d_v%03d.wav" % [program, n, v127]))
		if chord:
			var ev: Array = []
			for n: int in [60, 64, 67, 72]:
				ev.append({time_s = 0.0, note = n, velocity = v, length_s = gate})
			AKSynth.render_notes(p, ev, length, sr).save_wav(out.path_join("%03d_chord60_v%03d.wav" % [program, v127]))
	print("rendered program %d to %s" % [program, out])
	quit()
