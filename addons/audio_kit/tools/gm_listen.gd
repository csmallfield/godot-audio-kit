# SPDX-License-Identifier: Apache-2.0
# Renders a demo phrase for each GM program (all 128, or the programs named)
# to <out>/<program>_<name>.wav, for listening, and prints what each measures like: the C4 note's
# peak (the bank's convention is -6 dBFS), the phrase's peak and loudness, the CPU of a voice, of the
# patch's fixed part (effects) and of the phrase, and warnings for obvious breakage (silence, a peak
# far past full scale, a mod wheel that changes nothing). The WAVs are brought under -1 dBFS.
# With --drums: each GM drum note (35-81) to <out>/drums/<note>_<name>.wav with its peak and
# loudness, the kit in note order (drums_tour.wav) and a groove through the .mid import with the
# hats choking (drums_groove.wav).
#   godot --headless --path . -s res://addons/audio_kit/tools/gm_listen.gd -- [--out /path] [--drums] [program ...]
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
		elif args[i] == "--drums":
			_drums(out)
			quit()
			return
		elif args[i].is_valid_int():
			progs.append(args[i].to_int())
		i += 1
	if progs.is_empty():
		for n in 128:
			progs.append(n)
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
	match program / 8:
		0:
			return _piano_phrase(program)
		1:
			return _mallet_phrase(program)
		3:
			return _guitar_phrase(program)
		4:
			if program < 38:
				return _bass_phrase(program)
		5:
			return _orchestral_phrase(program)
		7, 8, 9:
			if program < 61 or program >= 64:
				return _wind_phrase(program)
		6:
			if program >= 52:
				return _voice_phrase(program)
		13:
			return _ethnic_phrase(program)
		14:
			return _percussive_phrase(program)
		15:
			return _sfx_phrase(program)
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


## Keyboards: chords over a bass (soft, then loud), a run across the keyboard with rising velocity,
## single notes low, middle and high left to ring; the clavinet adds a riff with the mod wheel up.
static func _piano_phrase(program: int) -> Array:
	var notes := []
	var t := 0.0
	for ch in [[36, 60, 64, 67], [33, 57, 60, 64], [29, 53, 57, 60, 65], [31, 55, 59, 62, 67]]:
		var v := 0.45 if t < 1.0 else 0.9
		for k in ch:
			notes.append({time_s = t, note = k, length_s = 0.85, velocity = v})
		t += 0.9
	t += 0.2
	for i in 22:
		notes.append({time_s = t, note = 36 + i * 3, length_s = 0.12, velocity = 0.3 + 0.03 * i})
		t += 0.09
	t += 0.4
	for k in [28, 60, 96]:
		notes.append({time_s = t, note = k, length_s = 1.6, velocity = 0.8})
		t += 1.8
	if program == 7:
		var riff := [48, 48, 51, 53, 48, 55, 53, 51]
		for rep in 2:
			if rep == 1:
				notes.append({time_s = t, mod_wheel = 1.0})
			for k in 8:
				notes.append({time_s = t, note = riff[k], length_s = 0.1, velocity = 0.9 if k % 2 == 0 else 0.6})
				notes.append({time_s = t, note = riff[k] + 12, length_s = 0.1, velocity = 0.7})
				t += 0.16
	return notes


## Mallets and bells: single strikes low to high (soft, then hard), a melody, a rolled chord left to
## ring; the mod wheel raised on the chord (the vibraphone's motor, elsewhere a softer mallet).
static func _mallet_phrase(program: int) -> Array:
	var notes := []
	var t := 0.0
	var span := [48, 60, 72, 84] if program != 14 else [55, 60, 67, 72]
	for v in [0.4, 1.0]:
		for k in span:
			notes.append({time_s = t, note = k, length_s = 0.5, velocity = v})
			t += 0.55
	for k in [72, 74, 76, 79, 81, 79, 76, 74, 72, 67]:
		notes.append({time_s = t, note = k, length_s = 0.18, velocity = 0.75})
		t += 0.2
	t += 0.3
	for i in 4:
		notes.append({time_s = t + 0.06 * i, note = [60, 64, 67, 71][i], length_s = 3.0, velocity = 0.8})
	notes.append({time_s = t + 1.2, mod_wheel = 1.0})
	return notes


## Guitars: a strummed chord (strings a few ms apart, down then up), picked arpeggios, a held note
## with the mod wheel's vibrato, power chords for the driven ones.
static func _guitar_phrase(program: int) -> Array:
	var notes := []
	var t := 0.0
	var chords := [[40, 47, 52, 56, 59, 64], [45, 52, 57, 61, 64], [43, 47, 50, 55, 59, 67], [38, 45, 50, 54, 57]]
	if program == 29 or program == 30:
		chords = [[40, 47, 52], [43, 50, 55], [45, 52, 57], [38, 45, 50]]
	for c in chords:
		for dir in 2:
			var ks: Array = c.duplicate()
			if dir == 1:
				ks.reverse()
			for i in ks.size():
				notes.append({time_s = t + 0.012 * i, note = ks[i], length_s = 0.45 - 0.012 * i, velocity = 0.85 if dir == 0 else 0.6})
			t += 0.5
	for k in [52, 55, 59, 64, 67, 64, 59, 55, 57, 60, 64, 69]:
		notes.append({time_s = t, note = k, length_s = 0.24, velocity = 0.7})
		t += 0.25
	notes.append({time_s = t, note = 64, length_s = 2.0, velocity = 0.9})
	notes.append({time_s = t + 0.25, mod_wheel = 1.0})
	notes.append({time_s = t + 2.0, mod_wheel = 0.0})
	return notes


## Basses: a walking line, a funk line of short notes (slaps and pops by velocity), a held low note
## with the mod wheel's vibrato.
static func _bass_phrase(_program: int) -> Array:
	var notes := []
	var t := 0.0
	for k in [28, 31, 33, 35, 36, 35, 33, 31, 28, 40, 38, 35]:
		notes.append({time_s = t, note = k, length_s = 0.3, velocity = 0.8})
		t += 0.32
	for i in 16:
		var k: int = [28, 40, 28, 38, 28, 40, 43, 40][i % 8]
		notes.append({time_s = t, note = k, length_s = 0.1, velocity = 1.0 if k > 35 else 0.7})
		t += 0.16
	notes.append({time_s = t, note = 33, length_s = 2.0, velocity = 0.9})
	notes.append({time_s = t + 0.8, mod_wheel = 1.0})
	return notes


## Strings: bowed solos play a slow melody in their range (vibrato blooming on held notes, the mod
## wheel deepening it), double stops; tremolo holds a chord; pizzicato and harp run arpeggios; the
## timpani strikes, rolls and plays soft and loud.
static func _orchestral_phrase(program: int) -> Array:
	var notes := []
	var t := 0.0
	var base: int = {40: 67, 41: 60, 42: 48, 43: 36}.get(program, 60)
	if program <= 43:
		for st in [[0, 0.5], [2, 0.5], [4, 1.0], [7, 0.5], [5, 0.5], [4, 1.5], [0, 2.0]]:
			notes.append({time_s = t, note = base + int(st[0]), length_s = float(st[1]) - 0.03, velocity = 0.75})
			t += float(st[1])
		notes.append({time_s = t - 1.5, mod_wheel = 1.0})
		notes.append({time_s = t, mod_wheel = 0.0})
		notes.append({time_s = t, note = base, length_s = 1.5, velocity = 0.8})
		notes.append({time_s = t, note = base + 7, length_s = 1.5, velocity = 0.8})
		return notes
	if program == 44:
		for k in [48, 55, 60, 64]:
			notes.append({time_s = 0.0, note = k, length_s = 3.0, velocity = 0.8})
		for k in [50, 57, 62, 65]:
			notes.append({time_s = 3.2, note = k, length_s = 2.0, velocity = 0.6})
		return notes
	if program == 47:
		for v in [0.5, 1.0]:
			for k in [41, 48]:
				notes.append({time_s = t, note = k, length_s = 0.5, velocity = v})
				t += 0.9
		for i in 24:
			notes.append({time_s = t, note = 43, length_s = 0.06, velocity = 0.4 + 0.025 * i})
			t += 0.07
		notes.append({time_s = t, note = 36, length_s = 0.5, velocity = 1.0})
		return notes
	for c in [[48, 55, 60, 64, 67, 72], [45, 52, 57, 60, 64, 69], [41, 48, 53, 57, 60, 65], [43, 50, 55, 59, 62, 67]]:
		for k in c:
			notes.append({time_s = t, note = k, length_s = 0.4, velocity = 0.75})
			t += 0.12
	for k in [36, 48, 60, 72, 84]:
		notes.append({time_s = t, note = k, length_s = 1.0, velocity = 0.8})
		t += 0.6
	return notes


## Voices: a held chord swelling, a slow melody, the mod wheel moving the vowel; the hit stabs.
static func _voice_phrase(program: int) -> Array:
	var notes := []
	if program == 55:
		var t := 0.0
		for k in [60, 60, 63, 58, 48, 72]:
			notes.append({time_s = t, note = k, length_s = 0.2, velocity = 0.9})
			t += 0.6
		return notes
	for k in [48, 55, 60, 64]:
		notes.append({time_s = 0.0, note = k, length_s = 3.0, velocity = 0.8})
	for k in 9:
		notes.append({time_s = 1.2 + 0.2 * k, mod_wheel = minf(1.0, k / 4.0) if k <= 4 else maxf(0.0, (8 - k) / 4.0)})
	var t := 3.3
	for k in [67, 69, 71, 72, 74, 72]:
		notes.append({time_s = t, note = k, length_s = 0.55, velocity = 0.75})
		t += 0.6
	notes.append({time_s = t, note = 79, length_s = 1.0, velocity = 0.75})
	notes.append({time_s = t, note = 43, length_s = 1.0, velocity = 0.75})
	return notes


## Winds: a melody in the instrument's range (scoops into notes, vibrato blooming on the long ones),
## staccato notes soft and loud, a held note with the mod wheel raised (growl, vibrato or the mute).
static func _wind_phrase(program: int) -> Array:
	var notes := []
	var base: int = {56: 65, 57: 53, 58: 41, 59: 65, 60: 53, 64: 67, 65: 62, 66: 55, 67: 48, 68: 67, 69: 62, 70: 48, 71: 60,
		72: 79, 73: 72, 74: 72, 75: 67, 76: 60, 77: 62, 78: 79, 79: 67}.get(program, 60)
	var t := 0.0
	# Played as a person would: each note a little stronger toward the top of the line, tongued apart.
	var k := 0
	for st in [[0, 0.4], [2, 0.4], [4, 0.4], [7, 1.2], [5, 0.4], [4, 0.4], [2, 0.4], [0, 1.2]]:
		notes.append({time_s = t + [0.0, 0.012, 0.0, 0.01, 0.0, 0.015, 0.0, 0.01][k], note = base + int(st[0]), length_s = float(st[1]) - 0.05,
			velocity = [0.58, 0.64, 0.7, 0.82, 0.72, 0.66, 0.6, 0.55][k]})
		t += float(st[1])
		k += 1
	for i in 6:
		notes.append({time_s = t, note = base + [0, 4, 7, 12, 7, 4][i], length_s = 0.1, velocity = 0.45 if i < 3 else 1.0})
		t += 0.18
	notes.append({time_s = t, note = base + 2, length_s = 2.4, velocity = 0.85})
	# The wheel comes up over half a second and stays, as a hand moves it.
	for i in 11:
		notes.append({time_s = t + 0.8 + 0.06 * i, mod_wheel = i / 10.0})
	notes.append({time_s = t + 2.45, mod_wheel = 0.0})
	return notes


## Ethnic: the plucked strings play a melody in their range with a held note (the mod wheel's
## vibrato) and a quick run; the kalimba plays as the mallets; pipes, fiddle and shehnai as winds.
static func _ethnic_phrase(program: int) -> Array:
	if program == 108:
		return _mallet_phrase(program)
	if program >= 109:
		return _wind_phrase(program)
	var notes := []
	var base: int = {104: 50, 105: 55, 106: 52, 107: 57}.get(program, 52)
	var t := 0.0
	for st in [[0, 0.3], [3, 0.3], [5, 0.3], [7, 0.9], [8, 0.3], [7, 0.3], [5, 0.3], [3, 0.3], [0, 1.2]]:
		notes.append({time_s = t, note = base + int(st[0]), length_s = float(st[1]) * 1.6, velocity = 0.8})
		t += float(st[1])
	for i in 12:
		notes.append({time_s = t, note = base + [0, 7, 12, 7][i % 4] + (12 if i >= 8 else 0), length_s = 0.15, velocity = 0.5 + 0.04 * i})
		t += 0.13
	t += 0.2
	notes.append({time_s = t, note = base + 12, length_s = 2.4, velocity = 0.95})
	notes.append({time_s = t + 0.7, mod_wheel = 1.0})
	notes.append({time_s = t + 2.4, mod_wheel = 0.0})
	notes.append({time_s = t + 2.6, note = base - 12, length_s = 1.5, velocity = 0.8})
	return notes


## Percussive: strikes across the range, soft then hard, a rhythm, and a strike with the mod wheel
## up; the reverse cymbal swells on a few keys.
static func _percussive_phrase(program: int) -> Array:
	var notes := []
	var t := 0.0
	if program == 119:
		for k in [60, 72, 48]:
			notes.append({time_s = t, note = k, length_s = 2.0, velocity = 0.8})
			t += 2.2
		notes.append({time_s = t - 1.0, mod_wheel = 1.0})
		notes.append({time_s = t, note = 60, length_s = 2.0, velocity = 1.0})
		return notes
	var base: int = {112: 72, 113: 67, 114: 60, 115: 72, 116: 60, 117: 55, 118: 55}.get(program, 60)
	for v in [0.4, 1.0]:
		for k in [-12, 0, 7, 12]:
			notes.append({time_s = t, note = base + k, length_s = 0.3, velocity = v})
			t += 0.45
	for i in 16:
		notes.append({time_s = t, note = base + [0, 0, 7, 0, 3, 0, 7, 10][i % 8], length_s = 0.1, velocity = 1.0 if i % 4 == 0 else 0.6})
		t += 0.15
	t += 0.3
	notes.append({time_s = t, mod_wheel = 1.0})
	for k in [0, 7, 12]:
		notes.append({time_s = t, note = base + k, length_s = 0.5, velocity = 0.9})
		t += 0.6
	notes.append({time_s = t + 1.0, mod_wheel = 0.0})
	return notes


## Sound effects: a held note with the mod wheel swept up and down, short notes low, middle and high
## (the key moves the effect's pitch or rate), the same with the mod wheel up, and two long notes.
static func _sfx_phrase(_program: int) -> Array:
	var notes := [{time_s = 0.0, note = 60, length_s = 4.0, velocity = 0.8}]
	for k in 9:
		notes.append({time_s = 1.5 + 0.25 * k, mod_wheel = minf(1.0, k / 4.0) if k <= 4 else maxf(0.0, (8 - k) / 4.0)})
	var t := 5.0
	for wheel in [0.0, 1.0]:
		notes.append({time_s = t - 0.05, mod_wheel = wheel})
		for st in [[48, 0.4], [72, 0.4], [60, 0.15], [60, 0.15]]:
			notes.append({time_s = t, note = int(st[0]), length_s = float(st[1]), velocity = 0.9})
			t += float(st[1]) + 0.35
	notes.append({time_s = t - 0.05, mod_wheel = 0.0})
	for k in [36, 84]:
		notes.append({time_s = t, note = k, length_s = 1.5, velocity = 0.9})
		t += 1.85
	return notes


## The drum map: each note alone, the kit in order, and a groove through the .mid import.
static func _drums(out: String) -> void:
	var bank := AKGeneralMidi.make_bank()
	DirAccess.make_dir_recursive_absolute(out.path_join("drums"))
	print("%-4s %-22s %7s %7s %7s  %s" % ["note", "name", "pk dB", "LUFS", "len s", "choke"])
	for note in range(35, 82):
		var r := AKGeneralMidi.drum_recipe(note)
		var b := AK.render(r, 1.0)
		print("%-4d %-22s %7.1f %7.1f %7.2f  %s" % [note, AKGeneralMidi.drum_name(note), linear_to_db(b.peak()), AKDynamics.lufs(b), b.seconds(),
			AKGeneralMidi.DRUM_CHOKE.get(note, "")])
		b.save_wav(out.path_join("drums/%d_%s.wav" % [note, AKGeneralMidi.drum_slug(note)]))
	var tour := []
	for k in 47:
		tour.append([k * 48, 35 + k, 100])
	_save_song(_drum_song(tour, 120.0), out.path_join("drums_tour.wav"), bank)
	# Two bars of a rock beat (open hats closed by the next hat, a fill on the toms, a crash), then a
	# Latin bar of congas, bongos, timbales, agogo, guiro, cabasa, whistle and cuica, twice.
	var g := []
	for bar in 2:
		var t0 := bar * 384
		for s8 in 8:
			var t := t0 + s8 * 48
			g.append([t, 46 if s8 == 7 else 42, 90 if s8 % 2 == 0 else 60])
			if s8 in [0, 3, 5]:
				g.append([t, 36, 110])
			if s8 in [2, 6]:
				g.append([t, 38, 105])
	g.append([768, 49, 110])
	g.append([768, 36, 110])
	for i in 8:
		g.append([768 + i * 24, [50, 50, 48, 48, 47, 45, 43, 41][i], 100])
	g.append([960, 57, 105])
	g.append([960, 35, 110])
	g.append([960, 44, 80])
	for rep in 2:
		var t0 := 1152 + rep * 384
		for s16 in 16:
			var t := t0 + s16 * 24
			g.append([t, 69 if s16 % 2 == 0 else 70, 70 if s16 % 4 == 0 else 50])
			if s16 in [0, 6, 8, 14]:
				g.append([t, [64, 63, 62, 63][[0, 6, 8, 14].find(s16)], 95])
			if s16 in [3, 11]:
				g.append([t, 60, 90])
			if s16 in [4, 12]:
				g.append([t, 61, 90])
			if s16 in [0, 3, 6, 10, 12]:
				g.append([t, 75, 85])
		g.append([t0 + 96, 67, 90])
		g.append([t0 + 144, 68, 90])
		g.append([t0 + 192, 74, 85])
		g.append([t0 + 288, 73, 85])
		g.append([t0 + 336, 65, 95])
		g.append([t0 + 360, 66, 95])
		g.append([t0 + 240, 79 if rep == 0 else 78, 90])
		g.append([t0 + 264, 78, 80])
		g.append([t0 + 312, 72 if rep == 0 else 71, 90])
		g.append([t0 + 0, 56, 70])
		g.append([t0 + 192, 56, 70])
	g.append([1920, 81, 90])
	g.append([1968, 80, 90])
	g.append([1992, 58, 100])
	g.append([1920, 53, 80])
	g.append([1944, 51, 70])
	g.append([1968, 59, 70])
	g.append([2016, 54, 90])
	g.append([2040, 55, 95])
	g.append([2064, 52, 95])
	g.append([2064, 36, 110])
	g.append([2064, 39, 100])
	g.append([2064, 37, 90])
	g.append([2064, 40, 90])
	g.append([2064, 76, 80])
	g.append([2088, 77, 80])
	_save_song(_drum_song(g, 100.0), out.path_join("drums_groove.wav"), bank)


## A channel-10 song of [tick (96 a beat), note, velocity] hits, through the .mid import.
static func _drum_song(hits: Array, bpm: float) -> AKMidiFile:
	var m := AKMidiFile.new()
	m.ppq = 96
	var evs := [{tick = 0, type = "tempo", us_per_quarter = roundi(60e6 / bpm)}]
	var last := 0
	for h: Array in hits:
		evs.append({tick = int(h[0]), type = "note_on", ch = 9, key = int(h[1]), vel = int(h[2])})
		evs.append({tick = int(h[0]) + 12, type = "note_off", ch = 9, key = int(h[1]), vel = 0})
		last = maxi(last, int(h[0]) + 96)
	evs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.tick < b.tick)
	evs.append({tick = last + 192, type = "end"})
	m.tracks = [{name = "drums", events = evs}]
	return m


static func _save_song(m: AKMidiFile, path: String, bank: AKBank) -> void:
	var song := AKMidi.to_song(m, {bank = bank})
	var buf: AKBuffer = song.render().mix
	print("%s: peak %.1f dB, %.1f LUFS, %.1f s" % [path.get_file(), linear_to_db(buf.peak()), AKDynamics.lufs(buf), buf.seconds()])
	if buf.peak() > db_to_linear(-1.0):
		buf.apply_gain(db_to_linear(-1.0) / buf.peak())
	buf.save_wav(path)
