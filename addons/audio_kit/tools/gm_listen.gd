# SPDX-License-Identifier: Apache-2.0
# Renders a demo phrase for each rebuilt GM program (AKGeneralMidi.REBUILT, or the programs named)
# to <out>/<program>_<name>.wav, for listening, and prints what each measures like: the C4 note's
# peak (the bank's convention is -6 dBFS), the phrase's peak and loudness, the CPU of a voice, of the
# patch's fixed part (effects) and of the phrase, and warnings for obvious breakage (silence, a peak
# far past full scale, a mod wheel that changes nothing). The WAVs are brought under -1 dBFS.
#   godot --headless --path . -s res://addons/audio_kit/tools/gm_listen.gd -- [--out /path] [program ...]
extends SceneTree

const PRESET_AB := preload("res://addons/audio_kit/tools/preset_ab.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "out/gm"
	var progs: Array[int] = []
	var i := 0
	while i < args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out = args[i + 1]
			i += 1
		elif args[i].is_valid_int():
			progs.append(args[i].to_int())
		i += 1
	if progs.is_empty():
		progs = AKGeneralMidi.REBUILT.duplicate()
	DirAccess.make_dir_recursive_absolute(out)
	print("native core: %s" % ("yes" if AKSynth.available() else "no (GDScript: CPU figures are ~100x)"))
	print("%-4s %-26s %7s %7s %7s %7s %7s %7s  %s" % ["prog", "name", "C4 pk", "pk dB", "LUFS", "voice%", "fixed%", "phrase%", "notes"])
	for n in progs:
		var p := AKGeneralMidi.program_patch(n)
		var warn: Array[String] = []
		var c4 := AKSynth.render_note(p, 60, 1.0, 1.5)
		# Cost: one held note and a held four-note chord (3 s each, render time over audio time); a
		# voice is a third of the difference, the rest (effects, setup) is the patch's fixed cost.
		var t0 := Time.get_ticks_usec()
		AKSynth.render_notes(p, [{time_s = 0.0, note = 60, length_s = 3.0}], 3.0)
		var one := float(Time.get_ticks_usec() - t0) / 1e6 / 3.0
		var chord := []
		for k in [48, 55, 60, 64]:
			chord.append({time_s = 0.0, note = k, length_s = 3.0})
		t0 = Time.get_ticks_usec()
		AKSynth.render_notes(p, chord, 3.0)
		var four := float(Time.get_ticks_usec() - t0) / 1e6 / 3.0
		var voice := maxf(0.0, (four - one) / 3.0)
		var fixed := maxf(0.0, one - voice)
		var notes := phrase(n, p.category)
		t0 = Time.get_ticks_usec()
		var buf := AKSynth.render_notes(p, notes)
		var cpu := float(Time.get_ticks_usec() - t0) / 1e6 / maxf(0.001, buf.seconds())
		if buf.peak() < 0.05:
			warn.append("near silent")
		if buf.peak() > 2.0:
			warn.append("peaks past +6 dBFS")
		var flat := notes.filter(func(e: Dictionary) -> bool: return not e.has("mod_wheel"))
		if _has_wheel(p) and flat.size() < notes.size():
			var a := AKSynth.render_notes(p, flat, buf.seconds())
			if _diff(a, buf) < 1e-4:
				warn.append("mod wheel does nothing")
		var pk := buf.peak()
		var lufs := AKDynamics.lufs(buf)
		# Saved with headroom: chords of -6 dBFS notes pass full scale, so the file is brought under -1 dBFS.
		if pk > db_to_linear(-1.0):
			buf.apply_gain(db_to_linear(-1.0) / pk)
		buf.save_wav(out.path_join("%d_%s.wav" % [n, AKGeneralMidi.program_slug(n)]))
		print("%-4d %-26s %7.1f %7.1f %7.1f %7.2f %7.2f %7.2f  %s" % [n, AKGeneralMidi.program_name(n).left(26), linear_to_db(c4.peak()),
			linear_to_db(pk), lufs, 100.0 * voice, 100.0 * fixed, 100.0 * cpu, ", ".join(warn)])
	quit()


static func _has_wheel(p: AKPatch) -> bool:
	for m: Dictionary in p.mods:
		if String(m.get("source", "")) == "mod_wheel" or String(m.get("via", "")) == "mod_wheel":
			return true
	return false


static func _diff(a: AKBuffer, b: AKBuffer) -> float:
	var d := 0.0
	for i in mini(a.l.size(), b.l.size()):
		d = maxf(d, absf(a.l[i] - b.l[i]))
	return d


## A phrase suited to the program: the preset tool's phrase for its category, with the mod wheel
## raised on a held note; organs and pads hold chords; effects get a held chord and a few notes.
static func phrase(program: int, category: String) -> Array:
	match category:
		"organ":
			var notes := []
			var t := 0.0
			# A riff of chords with a held one, the mod wheel up for the rotor (or the bellows).
			for ch in [[["C4", "E4", "G4"], 0.3], [["D4", "F4", "A4"], 0.3], [["E4", "G4", "B4"], 0.6], [["F3", "A3", "C4", "F4"], 2.4]]:
				for nm in ch[0]:
					notes.append({time_s = t, note = nm, length_s = ch[1] - 0.03, velocity = 0.85})
				t += ch[1]
			for k in 9:
				notes.append({time_s = 1.6 + 0.15 * k, mod_wheel = minf(1.0, k / 3.0) if k <= 5 else maxf(0.0, (8 - k) / 3.0)})
			for nm in ["C5", "D5", "E5", "G5", "E5", "D5", "C5"]:
				notes.append({time_s = t, note = nm, length_s = 0.2, velocity = 0.8})
				t += 0.22
			return notes
		"fx":
			var notes := []
			for nm in ["C3", "G3", "D4", "E4"]:
				notes.append({time_s = 0.0, note = nm, length_s = 3.5, velocity = 0.8})
			for k in 9:
				notes.append({time_s = 1.5 + 0.2 * k, mod_wheel = minf(1.0, k / 4.0) if k <= 4 else maxf(0.0, (8 - k) / 4.0)})
			var t := 4.2
			for nm in ["G4", "C5", "E5", "D5"]:
				notes.append({time_s = t, note = nm, length_s = 0.5, velocity = 0.9})
				t += 0.6
			return notes
		"bass":
			var notes: Array = PRESET_AB.phrase("bass")
			notes.append({time_s = 4.4, mod_wheel = 0.8})
			notes.append({time_s = 5.5, mod_wheel = 0.0})
			return notes
		"strings":
			return PRESET_AB.phrase("pad")
	return PRESET_AB.phrase(category)
