# SPDX-License-Identifier: Apache-2.0
# Phase 3: MIDI files (parser, import to songs, the GM starter bank), live
# MIDI input (router, keyboard), the engine's sustain pedal and voice
# stealing, patch lanes in patterns, and the synth page of the lab.
# The corpus in tests/midi/ comes from tools/midi_corpus/make_corpus.py,
# with an answer key (.json) per file written independently of the parser.
extends RefCounted

const SR := 48000
const DIR := "res://tests/midi/"
const FILES := ["minuet_g", "ode_format0", "groove_meter_pedal", "smpte_25fps"]


func _key(name: String) -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + name + ".json"))
	return d.notes if d is Dictionary else []


func test_parser_reads_every_flavour() -> String:
	var m := AKMidiFile.load_file(DIR + "minuet_g.mid")
	if m.error != "" or m.format != 1 or m.ppq != 480 or m.tracks.size() != 3:
		return "minuet: format %d, ppq %d, %d tracks, error '%s'" % [m.format, m.ppq, m.tracks.size(), m.error]
	if m.tracks[1].name != "Melody":
		return "track names: %s" % m.tracks[1].name
	var o := AKMidiFile.load_file(DIR + "ode_format0.mid")
	var ons := 0
	var offs := 0
	for e in o.tracks[0].events:
		if e.type == "note_on":
			ons += 1
		elif e.type == "note_off":
			offs += 1
	if o.format != 0 or ons != 30 or offs != 30:
		return "ode (running status, velocity-0 offs): format %d, %d ons, %d offs" % [o.format, ons, offs]
	if o.tempo_list().size() != 3:
		return "ode tempo changes: %s" % [o.tempo_list()]
	var s := AKMidiFile.load_file(DIR + "smpte_25fps.mid")
	if s.error != "" or absf(s.tick_to_seconds(1000) - 1.0) > 1e-9:
		return "SMPTE 25 fps x 40: 1000 ticks should be 1 s (%.4f), error '%s'" % [s.tick_to_seconds(1000), s.error]
	var t := AKMidiFile.load_file(DIR + "truncated.mid")
	if t.error == "" or t.tracks.is_empty():
		return "a cut-off file should report an error and keep what it read"
	var junk := AKMidiFile.from_bytes("not midi at all".to_ascii_buffer())
	if junk.error == "":
		return "junk should be refused"
	return ""


## Every note of every corpus file lands where the answer key says: time
## within 1 ms, length within 2 ms, the right pitch (drums: unpitched).
func test_import_matches_the_answer_keys() -> String:
	for f in FILES:
		var song := AKMidi.import_file(DIR + f + ".mid")
		if song == null:
			return "%s didn't import" % f
		var evs := song.events()
		var want := _key(f)
		if evs.size() != want.size():
			return "%s: %d notes imported, the key has %d" % [f, evs.size(), want.size()]
		var used := {}
		for w: Dictionary in want:
			var hit := -1
			for i in evs.size():
				var e: Dictionary = evs[i]
				if used.has(i) or absf(float(e.time_s) - float(w.time_s)) > 0.001:
					continue
				var drum := int(w.channel) == 9
				if absf(float(e.velocity) - float(w.velocity) / 127.0) > 0.002:
					continue
				if (drum and int(e.midi) == -1) or (not drum and int(e.midi) == int(w.midi)):
					if absf(float(e.gate_s) - float(w.length_s)) <= 0.002:
						hit = i
						break
			if hit < 0:
				return "%s: no imported note for %s" % [f, w]
			used[hit] = true
			var e: Dictionary = evs[hit]
			if absf(float(e.velocity) - float(w.velocity) / 127.0) > 0.002:
				return "%s: velocity %.3f for %s" % [f, e.velocity, w]
	return ""


func test_import_structure() -> String:
	var g := AKMidi.import_file(DIR + "groove_meter_pedal.mid")
	var names := g.sections.map(func(s: Dictionary) -> String: return s.name)
	if names != ["verse", "chorus"]:
		return "markers should make sections: %s" % [names]
	var segs := g.tempo.segments()
	var last: Dictionary = segs.back()
	if absf(float(last.bpb) - 3.5) > 1e-9 or absf(float(last.bar) - 6.0) > 1e-9:
		return "7/8 from bar 7 should be 3.5 beats a bar: %s" % [segs]
	if absf(float(segs[1].bar) - 2.5) > 1e-9 or absf(float(segs[1].bpm) - 110.0) > 1e-3:
		return "the mid-bar tempo change should sit at bar 2.5: %s" % [segs]
	var lanes := {}
	for s in g.sections:
		for p in s.patterns:
			for l in p.lanes:
				lanes[l.name] = l
	for want in ["drums.bass_drum_1", "drums.acoustic_snare", "drums.closed_hi_hat", "bass_2_ch2", "keys_3_ch3"]:
		if not lanes.has(want):
			return "missing lane %s (have %s)" % [want, lanes.keys()]
	if String(lanes["bass_2_ch2"].patch) != AKGeneralMidi.program_path(38):
		return "program 38 should play its own patch (Synth Bass 1): %s" % lanes["bass_2_ch2"].patch
	if not String(lanes["drums.bass_drum_1"].recipe).ends_with("drums/36_bass_drum_1.tres"):
		return "kick lane recipe: %s" % lanes["drums.bass_drum_1"].recipe
	if absf(float(lanes["bass_2_ch2"].pan) - (40.0 - 64.0) / 63.0) > 0.01:
		return "CC 10 should pan the bass: %s" % lanes["bass_2_ch2"].pan
	if absf(float(lanes["keys_3_ch3"].send) - 60.0 / 127.0 * 0.5) > 0.01:
		return "CC 91 should set the send: %s" % lanes["keys_3_ch3"].send
	var m := AKMidi.import_file(DIR + "minuet_g.mid")
	var bass: Dictionary = m.sections[0].patterns[0].lanes[1]
	if absf(float(bass.gain_db) - 40.0 * log(90.0 / 127.0) / log(10.0)) > 0.01:
		return "CC 7 = 90 should be about -6 dB: %s" % bass.gain_db
	# Bars: 16 bars of 3/4.
	if absf(m.length_s() - 16 * 3 * 60.0 / 112.0) > 0.01:
		return "minuet length %.3f s" % m.length_s()
	# The editor import plugin made the same song.
	var imported: Resource = load(DIR + "minuet_g.mid")
	if not (imported is AKSong) or imported.events().size() != m.events().size():
		return "loading a .mid in the project should give the AKSong (%s)" % imported
	return ""


## The phase gate, part 1: real files import and play recognisably. Bake
## each melody and check, note by note, that the strongest pitch around the
## note's middle is the written one (within a third of a semitone), and that
## its loudness follows the notes.
func test_imported_songs_play_recognisably() -> String:
	for f in ["minuet_g", "ode_format0"]:
		var song := AKMidi.import_file(DIR + f + ".mid")
		var t := Time.get_ticks_msec()
		var out := song.render(true, false)
		var ms := Time.get_ticks_msec() - t
		var stem: AKBuffer = null
		for k in out.stems:
			if String(k).begins_with("music.melody") or String(k).begins_with("music.ode"):
				stem = out.stems[k]
		if stem == null:
			return "%s: no melody stem in %s" % [f, out.stems.keys()]
		var good := 0
		var notes: Array = _key(f).filter(func(n: Dictionary) -> bool: return n.part == "melody")
		for n: Dictionary in notes:
			var mid := float(n.time_s) + minf(0.12, float(n.length_s) * 0.5)
			var hz := AKNotes.midi_to_hz(int(n.midi))
			if _pitch_ok(stem, mid, hz):
				good += 1
		var share := float(good) / notes.size()
		print("        %s: %d/%d notes at the written pitch, rendered in %d ms" % [f, good, notes.size(), ms])
		if share < 0.9:
			return "%s: only %d of %d notes measure at their pitch" % [f, good, notes.size()]
		if out.mix.peak() < 0.05:
			return "%s: silent" % f
	return ""


## Is `hz` the best-scoring pitch among the 25 semitones around it (±1
## octave) near `t`? A pitch scores by its first three harmonics together
## (a product, as a harmonic product spectrum), so a bright tone whose second
## harmonic is its loudest partial still reads at its fundamental, as an ear
## hears it.
func _pitch_ok(buf: AKBuffer, t: float, hz: float) -> bool:
	var n := 2048
	var start := clampi(roundi(t * buf.sample_rate) - n / 2, 0, maxi(0, buf.frames() - n))
	var best := -1
	var best_e := -INF
	for k in range(-12, 13):
		var f := hz * pow(2.0, k / 12.0)
		var e := 0.0
		for h in [1, 2, 3]:
			e += log(_goertzel(buf, start, n, f * h) + 1e-12)
		if e > best_e:
			best_e = e
			best = k
	return best == 0


func _goertzel(buf: AKBuffer, start: int, n: int, f: float) -> float:
	var w := TAU * f / buf.sample_rate
	var c := 2.0 * cos(w)
	var s1 := 0.0
	var s2 := 0.0
	for i in n:
		var win := 0.5 - 0.5 * cos(TAU * i / (n - 1))
		var x := 0.5 * (buf.l[start + i] + buf.r[start + i]) * win
		var s0 := x + c * s1 - s2
		s2 = s1
		s1 = s0
	return s1 * s1 + s2 * s2 - c * s1 * s2


func test_imported_song_plays_live_as_baked() -> String:
	if not AKLive.available():
		return ""
	var song := AKMidi.import_file(DIR + "ode_format0.mid")
	song.master_fx = [{type = &"limit", ceiling_db = -1.0}]
	var baked: AKBuffer = song.render().mix
	var live := AKLive.new()
	var m := AKCueMap.new()
	m.master_fx = song.master_fx
	m.reverb = song.reverb
	live.prepare([], m)
	live.song_play(song, &"song")
	var got := live.render_playing(baked.frames())
	var e := 0.0
	var s := 0.0
	for i in mini(got.frames(), baked.frames()):
		s += baked.l[i] * baked.l[i]
		e += (baked.l[i] - got.l[i]) * (baked.l[i] - got.l[i])
	var snr := 10.0 * log(s / maxf(e, 1e-30)) / log(10.0)
	return "" if snr > 90.0 else "the imported song live vs baked: SNR %.1f dB" % snr


func test_patch_and_event_lanes_in_patterns() -> String:
	var p := AKPattern.new()
	p.steps = 8
	p.lanes = [{name = "lead", patch = "res://addons/audio_kit/patches/pluck.tres", steps = "x.x.x.x.", notes = ["C4", "E4", "G4", "C5"]},
		{name = "free", patch = AKPatchLib.preset(&"organ"), events = [[0.0, 0.5, 60, 1.0], [0.75, 0.25, 64, 0.5], [9.0, 1.0, 67, 1.0]]}]
	var tm := AKTempoMap.make(120.0)
	var evs := p.events(tm, 0.0, 2.0)
	var lead := evs.filter(func(e: Dictionary) -> bool: return e.lane == "lead")
	var free := evs.filter(func(e: Dictionary) -> bool: return e.lane == "free")
	if lead.size() != 4 or free.size() != 2:
		return "lanes gave %d lead and %d free events (want 4, 2: beat 9 is past the pattern)" % [lead.size(), free.size()]
	if absf(float(free[1].time_s) - 0.375) > 1e-9 or absf(float(free[1].gate_s) - 0.125) > 1e-9 or absf(float(free[1].velocity) - 0.5) > 1e-9:
		return "free event timing: %s" % [free[1]]
	if p.lane_recipe(0) != p.lane_recipe(0):
		return "a patch lane should keep one recipe (stable bake keys)"
	var song := AKSong.new()
	song.tempo = tm
	song.sections = [{name = "a", bars = 1, patterns = [p]}]
	var buf: AKBuffer = song.render().mix
	if buf.peak() < 0.05:
		return "a song of patch lanes is silent"
	# Velocity reaches the patch: a soft note is quieter.
	var q := AKPattern.new()
	q.lanes = [{name = "bass", patch = AKGeneralMidi.program_patch(38), steps = "x"}]
	var r := q.lane_recipe(0)
	var loud := AK.render(r, 1.0, {}, 0, {_note_hz = 110.0, _gate_s = 0.3})
	var soft := AK.render(r, 0.2, {}, 0, {_note_hz = 110.0, _gate_s = 0.3})
	return "" if soft.peak() < loud.peak() * 0.8 else "velocity should reach the patch (%.3f vs %.3f)" % [soft.peak(), loud.peak()]


func test_tempo_map_beats() -> String:
	var tm := AKTempoMap.make(120.0, 4)
	tm.changes = [{bar = 2.5, bpm = 60.0}, {bar = 4.0, beats_per_bar = 3.5}]
	# 10 beats at 120 = 5 s; then 6 beats at 60 = 6 s -> beat 16 at 11 s.
	if absf(tm.beat_to_seconds(10.0) - 5.0) > 1e-9 or absf(tm.beat_to_seconds(16.0) - 11.0) > 1e-9:
		return "beat_to_seconds: %.4f, %.4f" % [tm.beat_to_seconds(10.0), tm.beat_to_seconds(16.0)]
	if absf(tm.beats_at_bar(5.0) - (16.0 + 3.5)) > 1e-9:
		return "beats_at_bar(5) = %.3f" % tm.beats_at_bar(5.0)
	if absf(AKMidi.tm_bar(tm, 19.5) - 5.0) > 1e-9:
		return "tm_bar(19.5) = %.4f" % AKMidi.tm_bar(tm, 19.5)
	if not is_equal_approx(tm.beats_per_bar_at(4.5), 3.5):
		return "fractional meter"
	return ""


func test_bank_is_complete_and_fresh() -> String:
	var bank := AKGeneralMidi.default_bank()
	if bank == null or bank.families.size() != 16:
		return "the shipped bank should have 16 family entries"
	for n in 128:
		if String(bank.programs.get(n, "")) != AKGeneralMidi.program_path(n):
			return "program %d should have its own patch in the bank (%s)" % [n, bank.programs.get(n)]
	# Every program's and drum's file matches the code that builds it.
	for prog in 128:
		var p := bank.patch_for(prog)
		if p == null:
			return "no patch for program %d" % prog
		if not _close(p.describe(), AKGeneralMidi.program_patch(prog).describe()):
			return "%s (program %d) is stale: run tools/make_bank.gd" % [p.resource_path, prog]
	for note in range(34, 83):
		var d := bank.drum_for(note)
		var r: AKRecipe = load(String(d.recipe))
		if r == null:
			return "no drum for note %d" % note
		if String(d.lane) != AKGeneralMidi.drum_slug(note) or String(d.recipe) != AKGeneralMidi.drum_path(note):
			return "note %d: %s" % [note, d]
		if not _close(AK._hashable(r.describe()), AK._hashable(AKGeneralMidi.drum_recipe(note).describe())) or not is_equal_approx(r.gain_db, AKGeneralMidi.drum_recipe(note).gain_db):
			return "%s (drum %d) is stale: run tools/make_bank.gd" % [r.resource_path, note]
	if bank.drum_for(36).lane != "bass_drum_1" or bank.drum_for(42).lane != "closed_hi_hat" or bank.drum_for(81).lane != "open_triangle" \
			or bank.drum_for(27).lane != "percussion":
		return "drum lanes: %s %s %s %s" % [bank.drum_for(36), bank.drum_for(42), bank.drum_for(81), bank.drum_for(27)]
	return ""


## The drum map: every GM drum note 35-81 has its own recipe, named after its GM name, audible and
## under full scale; the hats, whistles, guiros, cuicas and triangles are choke groups, and a .mid's
## closed or pedal hat stops the open hat ringing before it.
func test_bank_drum_map() -> String:
	var bank := AKGeneralMidi.default_bank()
	var seen := {}
	for note in range(35, 82):
		var d := bank.drum_for(note)
		if seen.has(String(d.recipe)) or seen.has(String(d.lane)):
			return "note %d shares %s" % [note, d]
		seen[String(d.recipe)] = true
		seen[String(d.lane)] = true
		if String(d.lane) != AKGeneralMidi.drum_name(note).to_lower().replace(" ", "_").replace("-", "_"):
			return "note %d lane %s" % [note, d.lane]
		var buf := AK.render(load(String(d.recipe)) as AKRecipe, 1.0)
		if is_nan(buf.peak()) or buf.peak() < 0.05 or buf.peak() > 0.9:
			return "%s peaks %.3f" % [d.lane, buf.peak()]
	for g in [[42, 44, 46], [71, 72], [73, 74], [78, 79], [80, 81]]:
		for note: int in g:
			if String(bank.drum_for(note).get("choke", "")) != String(bank.drum_for(g[0]).get("choke", "")) or String(bank.drum_for(note).get("choke", "")) == "":
				return "note %d should choke with %d" % [note, g[0]]
	if bank.drum_for(36).has("choke") or bank.drum_for(49).has("choke"):
		return "kick and crash take no choke group"
	# Open hat at beat 0, closed hat at 0.5, open at 1, pedal at 2; a kick at 0 (ignores the hats).
	var m := AKMidiFile.new()
	m.ppq = 96
	var evs := []
	for h in [[0, 46], [0, 36], [48, 42], [96, 46], [192, 44]]:
		evs.append({tick = h[0], type = "note_on", ch = 9, key = h[1], vel = 100})
		evs.append({tick = h[0] + 12, type = "note_off", ch = 9, key = h[1], vel = 0})
	evs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.tick < b.tick)
	evs.append({tick = 384, type = "end"})
	m.tracks = [{name = "drums", events = evs}]
	var song := AKMidi.to_song(m)
	var lanes := {}
	for l: Dictionary in song.sections[0].patterns[0].lanes:
		lanes[l.name] = l
	var open: Array = lanes["drums.open_hi_hat"].events
	if open.size() != 2 or open[0].size() < 5 or absf(float(open[0][4]) - 0.5) > 1e-6 or absf(float(open[1][4]) - 1.0) > 1e-6:
		return "open hat cuts: %s" % [open]
	if (lanes["drums.bass_drum_1"].events[0] as Array).size() > 4 or String(lanes["drums.open_hi_hat"].get("choke", "")) != "hats":
		return "kick %s, open hat lane %s" % [lanes["drums.bass_drum_1"].events, lanes["drums.open_hi_hat"]]
	# Rendered: the open hat stops at the closed hat (0.25 s at 120 bpm), where alone it rings on.
	var res: Dictionary = song.render(true)
	var oh: AKBuffer = res.stems["music.drums.open_hi_hat"]
	var sr := oh.sample_rate
	var e_before := 0.0
	var e_after := 0.0
	for i in range(int(0.05 * sr), int(0.24 * sr)):
		e_before += oh.l[i] * oh.l[i]
	for i in range(int(0.33 * sr), int(0.48 * sr)):
		e_after += oh.l[i] * oh.l[i]
	var alone := AK.render(load(String(bank.drum_for(46).recipe)) as AKRecipe, 1.0)
	var e_alone := 0.0
	for i in range(int(0.33 * sr), mini(alone.frames(), int(0.48 * sr))):
		e_alone += alone.l[i] * alone.l[i]
	if e_after > 1e-4 * e_before or e_alone < 0.05 * e_before:
		return "open hat after the closed hat: %.2e (before %.2e, unchoked %.2e)" % [e_after, e_before, e_alone]
	return ""


## Every rebuilt program plays across the keyboard, finite and unclipped, and one C4 note peaks near
## -6 dBFS (plus its balance trim): docs/plans/gm-bank.md.
func test_bank_programs_play_at_level() -> String:
	var bad: Array[String] = []
	for n in 128:
		var p := AKGeneralMidi.program_patch(n)
		var want := 0.5 * db_to_linear(float(AKGeneralMidi.BALANCE_DB.get(n, 0.0)))
		var pk := AKSynth.render_note(p, 60, 1.0, 1.5).peak()
		# Without the native core a baked sample's clusters are thinned (the patch voice's GDSCRIPT_MODES), so
		# applause's claps are coarser and its peak, a matter of which claps coincide, moves; its loudness holds.
		var tol := 3.0 if n == 126 and AKDsp.nat() == null else 1.5
		if absf(linear_to_db(pk / want)) > tol:
			bad.append("%d %s: C4 peaks %.1f dB from its level" % [n, AKGeneralMidi.program_name(n), linear_to_db(pk / want)])
		for key in [36, 84]:
			var b := AKSynth.render_note(p, key, 0.8, 0.6, 1.0)
			var m := b.peak()
			if is_nan(m) or m < 0.02 or m > 1.0:
				bad.append("%d %s: key %d peaks %.3f" % [n, AKGeneralMidi.program_name(n), key, m])
	return "" if bad.is_empty() else "; ".join(bad)


## The balance pass: the rebuilt programs played in a phrase suited to their role sit within a
## window of each other's loudness (none dominates or vanishes), and the GM fixtures render through
## the bank with every part audible.
func test_bank_balance() -> String:
	var loud := {}
	for n in 128:
		var p := AKGeneralMidi.program_patch(n)
		var notes := []
		if p.category in ["pad", "strings", "organ", "fx", "brass"]:
			for k in [48, 55, 60, 64]:
				notes.append({time_s = 0.0, note = k, length_s = 2.0, velocity = 0.8})
		else:
			for k in 8:
				notes.append({time_s = 0.25 * k, note = [60, 64, 67, 72, 67, 64, 62, 59][k] - (24 if p.category == "bass" else 0), length_s = 0.22, velocity = 0.8})
		loud[n] = AKDynamics.lufs(AKSynth.render_notes(p, notes, 3.0))
	var vals: Array = loud.values()
	vals.sort()
	var med: float = vals[vals.size() / 2]
	var bad: Array[String] = []
	for n in loud:
		if absf(float(loud[n]) - med) > 7.0:
			bad.append("%d %s: %.1f LUFS against a median of %.1f" % [n, AKGeneralMidi.program_name(n), loud[n], med])
	for f in ["groove_meter_pedal", "minuet_g", "ode_format0"]:
		var song := AKMidi.import_file(DIR + f + ".mid")
		var res: Dictionary = song.render(true)
		var mix: AKBuffer = res.mix
		if mix.peak() > 1.0 or mix.peak() < 0.05:
			bad.append("%s: mix peaks %.3f" % [f, mix.peak()])
		# The melodic parts against each other: none more than 10 LU from the loudest.
		var parts := {}
		for k in res.stems:
			if not String(k).contains("drums.") and not String(k).ends_with("reverb"):
				parts[k] = AKDynamics.lufs(res.stems[k])
		var top := -INF
		for k in parts:
			top = maxf(top, float(parts[k]))
		for k in parts:
			if float(parts[k]) < top - 10.0:
				bad.append("%s: %s at %.1f LUFS, the loudest part %.1f" % [f, k, parts[k], top])
	return "" if bad.is_empty() else "; ".join(bad)


## Batch 2's key-up layers (a piano's damper, a harpsichord's jack, fret noise ...): every rebuilt
## program's oscillator that follows a key-up envelope is silent while the key is down and heard
## after the key-up.
func test_bank_key_up_layers() -> String:
	var bad: Array[String] = []
	var found := 0
	for n in 128:
		var p := AKGeneralMidi.program_patch(n)
		var envs := [p.amp_env, p.env2, p.env3]
		envs.append_array(p.envelopes)
		for i in p.oscillators.size():
			var le := int(p.oscillators[i].get("level_env", 0))
			if le < 1 or le > envs.size() or String((envs[le - 1] as Dictionary).get("trigger", "")) != "release":
				continue
			found += 1
			var q: AKPatch = p.duplicate(true)
			q.oscillators[i].level = 0.0
			var a := AKSynth.render_note(p, 60, 0.8, 0.5, 0.9)
			var b := AKSynth.render_note(q, 60, 0.8, 0.5, 0.9)
			var before := 0.0
			var after := 0.0
			var cut := int(0.5 * a.sample_rate)
			for s in a.l.size():
				var d := absf(a.l[s] - b.l[s])
				if s < cut:
					before = maxf(before, d)
				else:
					after = maxf(after, d)
			# 1e-3: the quietest layers (guitar harmonics, shamisen) at the bank's -16 LUFS balance.
			if before > 1e-6 or after < 1e-3:
				bad.append("%d %s osc %d: %.6f before the key-up, %.4f after" % [n, AKGeneralMidi.program_name(n), i + 1, before, after])
	if found < 3:
		bad.append("only %d key-up layers" % found)
	return "" if bad.is_empty() else "; ".join(bad)


func _close(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) <= 1e-9 * maxf(1.0, absf(float(a)))
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not _close(a[k], b[k]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _close(a[i], b[i]):
				return false
		return true
	return a == b


func test_sustain_pedal_and_stealing() -> String:
	var p := AKPatch.new()
	p.oscillators = [{shape = "sine", level = 1.0}]
	p.filter = {type = "off"}
	p.amp_env = {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 0.02}
	var c := p.compile()
	# Pedal down, note on, note off: it keeps sounding until the pedal lifts.
	var ev := [[0, AKSynth.E_SUSTAIN, 1.0, 0.0], [0, AKSynth.E_ON, 60.0, 1.0], [4800, AKSynth.E_OFF, 60.0, 0.0], [24000, AKSynth.E_SUSTAIN, 0.0, 0.0]]
	for gd in [false, true]:
		var b := AKSynth.render_events(c, ev, 36000, SR, gd)
		if _rms(b, 20000, 22000) < 0.3 or _rms(b, 30000, 32000) > 0.01:
			return "sustain (gd %s): %.3f while held, %.3f after the pedal" % [gd, _rms(b, 20000, 22000), _rms(b, 30000, 32000)]
	# Stealing fades: one voice, a second note takes over. The first must not
	# stop in a single sample: the largest sample-to-sample jump stays small.
	p.polyphony = 1
	p.amp_env.sustain = 1.0
	var ev2 := [[0, AKSynth.E_ON, 57.0, 1.0], [2410, AKSynth.E_ON, 81.0, 1.0]]
	var b2 := AKSynth.render_events(p.compile(), ev2, 4800)
	var gd2 := AKSynth.render_events(p.compile(), ev2, 4800, SR, true)
	var diff := 0.0
	for i in b2.frames():
		diff = maxf(diff, absf(b2.l[i] - gd2.l[i]))
	if diff > 1e-6:
		return "stealing: native and GDScript differ by %.2e" % diff
	var jump := 0.0
	for i in range(2405, 2440):
		jump = maxf(jump, absf(b2.l[i] - b2.l[i - 1]))
	# A 220 Hz sine at full level moves at most ~0.03 a sample; a hard cut at
	# the steal would jump up to 1.
	return "" if jump < 0.2 else "a stolen voice cut off (jump %.3f)" % jump


func _rms(b: AKBuffer, a: int, z: int) -> float:
	var s := 0.0
	for i in range(a, z):
		s += b.l[i] * b.l[i]
	return sqrt(s / (z - a))


## Live chokes fade as baked ones do: through AKHitStream (what AKMidiRouter plays channel 10
## with), a closed hat cut into a ringing open hat fades it over AK.CHOKE_FADE_S with AK.cut's
## ramp, sample for sample the bake's tail (live, the ramp starts at the cut; baked, it ends there),
## leaving no step at the cut; and every hit starts at its scheduled sample (no added latency).
func test_router_drum_choke_fades() -> String:
	if not ClassDB.class_exists(&"AKHitStream"):
		print("        (native core not built: skipped)")
		return ""
	var bank := AKGeneralMidi.default_bank()
	var rec := func(note: int) -> AKRecipe:
		var r: Variant = bank.drum_for(note).recipe
		return r if r is AKRecipe else load(String(r))
	var open := AK.render(rec.call(46))
	var closed := AK.render(rec.call(42))
	var sr := open.sample_rate
	var cut := roundi(0.1 * sr)
	var fade := roundi(AK.CHOKE_FADE_S * sr)
	var hs: Object = ClassDB.instantiate(&"AKHitStream")
	hs.set(&"sample_rate", sr)
	if hs.fade_frames() != fade:
		return "the live fade should be the bake's length (%d frames, got %d)" % [fade, hs.fade_frames()]
	var o_id: int = hs.add_buffer(open.l, open.r)
	var c_id: int = hs.add_buffer(closed.l, closed.r)
	hs.trigger(o_id, 1.0, 0.0, 1)
	var before: PackedFloat32Array = hs.render_offline(cut)[0]
	# No added delay: the open hat's first sample is the first sample played.
	for k in cut:
		if before[k] != open.l[k]:
			return "the open hat should start at the scheduled sample (frame %d: %.6f, not %.6f)" % [k, before[k], open.l[k]]
	hs.trigger(c_id, 1.0, 0.0, 1)
	var after: PackedFloat32Array = hs.render_offline(10)[0]
	if hs.voice_count() != 2:
		return "the choked hat should keep sounding while it fades (%d hits)" % hs.voice_count()
	after.append_array(hs.render_offline(roundi(0.1 * sr) - 10)[0])
	if hs.voice_count() != 1:
		return "the open hat should be gone after its fade (%d hits)" % hs.voice_count()
	# The open hat's part after the cut: the mix less the closed hat alone (which starts at the cut).
	var tail := PackedFloat32Array()
	for i in after.size():
		tail.append(after[i] - (closed.l[i] if i < closed.frames() else 0.0))
	# The bake's tail: the open hat cut where its fade ends.
	var baked := open.duplicate_buffer()
	AK.cut(baked, float(cut + fade) / sr)
	var worst := 0.0
	for k in fade:
		worst = maxf(worst, absf(tail[k] - baked.l[cut + k]))
	if worst > 1e-6:
		return "the live fade should be the bake's ramp (differs by %.9f)" % worst
	var lvl := 0.0
	for i in range(cut - roundi(0.01 * sr), cut):
		lvl = maxf(lvl, absf(before[i]))
	for k in range(fade, tail.size()):
		if absf(tail[k]) > 1e-7:
			return "the open hat should be silent after the fade (%.9f at %d)" % [tail[k], k]
	# No step: the last faded sample (what a hard stop would drop to zero from) is tiny against the
	# hat's level, and the fade's own steps are no bigger than the ringing hat's.
	var ring_step := 0.0
	for i in range(cut - roundi(0.01 * sr) + 1, cut):
		ring_step = maxf(ring_step, absf(before[i] - before[i - 1]))
	var step := absf(before[cut - 1] - tail[0])
	for k in range(1, fade + 1):
		step = maxf(step, absf(tail[k] - tail[k - 1]))
	if lvl <= 0.0 or absf(tail[fade - 1]) > 0.02 * lvl or step > ring_step * 1.05:
		return "the choke should leave no step (last faded sample %.4f against the hat's %.4f; largest step %.4f, ringing %.4f)" % [tail[fade - 1], lvl, step, ring_step]
	print("        live choke tail vs bake: largest difference %s over %d frames; the open hat starts at frame 0" % [str(worst), fade])
	return ""


## AKHitStream schedules to the sample: a hit triggered `delay_s` ahead lands exactly there, across
## mix blocks; pan turns the far side down (as AK's pan); a choke() with a delay fades from there.
func test_hit_stream_delay_is_exact() -> String:
	if not ClassDB.class_exists(&"AKHitStream"):
		print("        (native core not built: skipped)")
		return ""
	var hs: Object = ClassDB.instantiate(&"AKHitStream")
	hs.set(&"sample_rate", 48000)
	var l := PackedFloat32Array()
	l.resize(4000)
	for i in l.size():
		l[i] = 0.25 + 0.5 * float(i) / l.size()
	var id: int = hs.add_buffer(l, l)
	hs.render_offline(1000)  # the timeline moves on: delays count from the next mix
	hs.trigger(id, 0.5, 0.5, 0, 0.0125)  # 600 frames ahead
	var out: Array = hs.render_offline(300)
	var more: Array = hs.render_offline(1700)
	var ol: PackedFloat32Array = out[0] + more[0]
	var orr: PackedFloat32Array = out[1] + more[1]
	for i in 600:
		if ol[i] != 0.0 or orr[i] != 0.0:
			return "nothing should sound before the hit (frame %d: %.4f)" % [i, ol[i]]
	for i in range(600, 2000):
		var want := l[i - 600] * 0.5
		if absf(ol[i] - want * 0.5) > 1e-7 or absf(orr[i] - want) > 1e-7:
			return "the hit should land at frame 600, panned right (frame %d: %.5f %.5f, want %.5f %.5f)" % [i, ol[i], orr[i], want * 0.5, want]
	# A delayed choke fades from its frame (group 3).
	var hs2: Object = ClassDB.instantiate(&"AKHitStream")
	var id2: int = hs2.add_buffer(l, l)
	hs2.trigger(id2, 1.0, 0.0, 3)
	hs2.choke(3, 0.01)  # frame 480
	var c: PackedFloat32Array = hs2.render_offline(1000)[0]
	var fade: int = hs2.fade_frames()
	if c[479] != l[479] or absf(c[480] - l[480] * float(fade) / (fade + 1)) > 1e-7 or c[480 + fade - 1] == 0.0 or c[480 + fade] != 0.0:
		return "a delayed choke should fade from its frame (%.5f %.5f %.5f %.5f)" % [c[479], c[480], c[480 + fade - 1], c[480 + fade]]
	return ""


## Past the voice limit the oldest ringing hit fades out over the choke fade (no click) while the
## new one starts; the newest `voice_limit` hits keep sounding.
func test_hit_stream_voice_limit_steals_oldest() -> String:
	if not ClassDB.class_exists(&"AKHitStream"):
		print("        (native core not built: skipped)")
		return ""
	var hs: Object = ClassDB.instantiate(&"AKHitStream")
	hs.set(&"voice_limit", 4)
	if hs.get(&"voice_limit") != 4:
		return "the voice limit should be 4"
	var l := PackedFloat32Array()
	l.resize(20000)
	l.fill(1.0)
	var id: int = hs.add_buffer(l, l)
	for k in 6:  # gains 1, 2, 4 ... 32, one frame apart
		hs.trigger(id, float(1 << k), 0.0, 0, float(k) / 48000.0)
	hs.render_offline(10)
	if hs.voice_count() != 6:
		return "two stolen hits should be fading beside the four (%d voices)" % hs.voice_count()
	var fade: int = hs.fade_frames()
	var out: PackedFloat32Array = hs.render_offline(fade)[0]
	if hs.voice_count() != 4:
		return "the stolen hits should be gone after the fade (%d voices)" % hs.voice_count()
	if out[out.size() - 1] != 60.0:
		return "the four newest hits should sound (%.1f, want 60)" % out[out.size() - 1]
	# The first stolen hit faded from 1 rather than stopping: its level 1 frame into the fade.
	var hs2: Object = ClassDB.instantiate(&"AKHitStream")
	hs2.set(&"voice_limit", 1)
	var id2: int = hs2.add_buffer(l, l)
	hs2.trigger(id2, 1.0)
	hs2.trigger(id2, 2.0, 0.0, 0, 100.0 / 48000.0)
	var o2: PackedFloat32Array = hs2.render_offline(100 + fade + 2)[0]
	if o2[99] != 1.0 or absf(o2[100] - (2.0 + float(fade) / (fade + 1))) > 1e-6 or o2[100 + fade] != 2.0:
		return "a stolen hit should fade out under the new one (%.4f %.4f %.4f)" % [o2[99], o2[100], o2[100 + fade]]
	return ""


## The router's channel 10 plays through an AKHitStream with the native core (the closed hat fades
## out the open hat there), and through AudioStreamPolyphonic without it (AKDsp.native_enabled off).
func test_router_drums_native_and_fallback() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	if ClassDB.class_exists(&"AKHitStream"):
		# Out of the tree, so no audio thread plays the stream while the test renders it.
		var r := AKMidiRouter.new()
		r.open_inputs = false
		r.listen = false
		r.omni = false
		r.note_on(46, 0.8, 10)
		r.note_on(42, 0.8, 10)
		var hs: Object = r.drum_stream
		if hs == null or not hs.is_class("AKHitStream") or r.drum_player().stream != hs:
			r.free()
			return "channel 10 should play through an AKHitStream with the native core"
		var pend: int = hs.pending_count()
		hs.render_offline(1)
		var n: int = hs.voice_count()
		hs.render_offline(hs.fade_frames())
		var left: int = hs.voice_count()
		r.free()
		if pend != 2 or n != 2 or left != 1:
			return "the router's closed hat should fade out its open hat (%d queued, %d hits, %d after the fade)" % [pend, n, left]
	else:
		print("        (native core not built: native half skipped)")
	var was := AKDsp.native_enabled
	AKDsp.native_enabled = false
	var f := AKMidiRouter.new()
	f.open_inputs = false
	f.listen = false
	f.omni = false
	tree.root.add_child(f)
	f.note_on(46, 0.8, 10)
	f.note_on(42, 0.8, 10)
	AKDsp.native_enabled = was
	var p := f.drum_player()
	var ok := f.drum_stream == null and p != null and p.stream is AudioStreamPolyphonic
	var pb: AudioStreamPlaybackPolyphonic = p.get_stream_playback() as AudioStreamPlaybackPolyphonic if p else null
	var hats: Array = f._choke_ids.get("hats", [])
	var playing := pb != null and hats.size() == 1 and pb.is_stream_playing(hats[0])
	f.queue_free()
	if not ok or not playing:
		return "without the native core channel 10 should play through AudioStreamPolyphonic (stream %s, hat playing %s)" % [p.stream if p else null, playing]
	return ""


## The phase gate, part 2: patches play from a keyboard. MIDI events (as a
## MIDI keyboard sends them) go through the router to a live synth: notes,
## velocity, pitch bend, mod wheel, sustain, all-notes-off.
func test_router_plays_midi_events() -> String:
	if not AKSynth.available():
		return ""
	var r := AKMidiRouter.new()
	r.open_inputs = false
	r.listen = false
	r.patch = AKPatchLib.preset(&"organ")
	(Engine.get_main_loop() as SceneTree).root.add_child(r)
	var out := _router_checks(r)
	r.queue_free()
	return out


func _router_checks(r: AKMidiRouter) -> String:
	var s: Object = r.synth()
	r.handle(_midi(MIDI_MESSAGE_NOTE_ON, 0, {pitch = 60, velocity = 100}))
	r.handle(_midi(MIDI_MESSAGE_NOTE_ON, 0, {pitch = 64, velocity = 50}))
	var a: Array = s.render_offline(2400)
	if s.voice_count() != 2 or _peak(a[0]) < 0.05:
		return "two notes should sound (%d voices, peak %.3f)" % [s.voice_count(), _peak(a[0])]
	r.handle(_midi(MIDI_MESSAGE_NOTE_ON, 0, {pitch = 64, velocity = 0}))   # velocity 0 = off
	r.handle(_midi(MIDI_MESSAGE_CONTROL_CHANGE, 0, {controller_number = 64, controller_value = 127}))
	r.handle(_midi(MIDI_MESSAGE_NOTE_OFF, 0, {pitch = 60}))
	s.render_offline(SR / 2)
	if s.voice_count() != 1:
		return "the pedal should hold the first note (%d voices)" % s.voice_count()
	r.handle(_midi(MIDI_MESSAGE_CONTROL_CHANGE, 0, {controller_number = 64, controller_value = 0}))
	s.render_offline(SR)
	if s.voice_count() != 0:
		return "lifting the pedal should release it (%d voices)" % s.voice_count()
	# Bend: a sine patch, bent up a whole tone, measures two semitones higher.
	var sine := AKPatch.new()
	sine.oscillators = [{shape = "sine", level = 0.8}]
	sine.filter = {type = "off"}
	sine.amp_env = {attack_s = 0.0, decay_s = 0.1, sustain = 1.0, release_s = 0.05}
	r.patch = sine
	r.handle(_midi(MIDI_MESSAGE_PITCH_BEND, 0, {pitch = 16383}))
	r.handle(_midi(MIDI_MESSAGE_NOTE_ON, 0, {pitch = 69, velocity = 127}))
	s.render_offline(2400)
	var lr: Array = s.render_offline(SR / 2)
	var b := AKBuffer.new(0, SR)
	b.l = lr[0]
	b.r = lr[1]
	var f := AKSoundFeatures.of(b)
	if absf(12.0 * log(f.pitch_start_hz / 440.0) / log(2.0) - 2.0) > 0.1:
		return "full bend should be +2 semitones (measured %.1f Hz)" % f.pitch_start_hz
	r.handle(_midi(MIDI_MESSAGE_CONTROL_CHANGE, 0, {controller_number = 123, controller_value = 0}))
	s.render_offline(SR)
	if s.voice_count() != 0:
		return "all notes off (CC 123)"
	# Program change picks the bank's patch for the program.
	r.follow_program_changes = true
	r.handle(_midi(MIDI_MESSAGE_PROGRAM_CHANGE, 0, {instrument = 33}))
	var now: AKPatch = s.get(&"patch")
	var want := String(AKGeneralMidi.default_bank().patch_ref_for(33))
	if now == null or now.resource_path != want:
		return "program 33 should load %s (%s)" % [want, now.resource_path if now else "none"]
	return ""


func _midi(msg: int, ch: int, props: Dictionary) -> InputEventMIDI:
	var e := InputEventMIDI.new()
	e.message = msg
	e.channel = ch
	for k in props:
		e.set(k, props[k])
	return e


func _peak(a: PackedFloat32Array) -> float:
	var p := 0.0
	for x in a:
		p = maxf(p, absf(x))
	return p


func test_keyboard_and_synth_page() -> String:
	var lab := AKSynthLab.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(lab)
	var out := _lab_checks(lab)
	lab.router.all_notes_off()
	lab.queue_free()
	return out


func _lab_checks(lab: AKSynthLab) -> String:
	var kb := lab.keyboard
	kb.size = Vector2(700, 100)
	kb.low_note = 48
	# Keys under the mouse: white C at the left, a black C# above.
	if kb.note_at(Vector2(5, 90)) != 48:
		return "bottom-left should be C3 (%d)" % kb.note_at(Vector2(5, 90))
	var ww := kb.size.x / kb.white_count()
	if kb.note_at(Vector2(ww, 10)) != 49:
		return "the black key between C and D should be C# (%d)" % kb.note_at(Vector2(ww, 10))
	var got := []
	kb.note_on.connect(func(n: int, _v: float) -> void: got.append(n))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(ww * 2.5, 90)
	kb._gui_input(press)
	var key := InputEventKey.new()
	key.keycode = KEY_Q
	key.pressed = true
	kb._gui_input(key)
	if got != [52, 60]:
		return "mouse on the third white key and the Q key: %s (want [52, 60])" % [got]
	kb.release_all()
	lab.router.all_notes_off()
	lab.select_patch("res://addons/audio_kit/patches/organ.tres")   # a polyphonic patch
	kb._gui_input(press)
	kb._gui_input(key)
	if AKSynth.available():
		var s: Object = lab.router.synth()
		s.render_offline(1200)
		if s.voice_count() != 2:
			return "the keyboard should play the patch (%d voices)" % s.voice_count()
	var song := lab.open_song(DIR + "minuet_g.mid")
	if song == null or lab.patch_lanes().size() != 2:
		return "the lab should open a .mid as a song with 2 patch lanes"
	lab.set_lane_patch("melody_1", "res://addons/audio_kit/patches/fm_bell.tres")
	var lanes := lab.patch_lanes()
	if String(lanes["melody_1"]) != "res://addons/audio_kit/patches/fm_bell.tres":
		return "re-voicing a lane: %s" % [lanes]
	var r: AKRecipe = song.sections[0].patterns[0].lane_recipe(0)
	if String(r.params.patch) != "res://addons/audio_kit/patches/fm_bell.tres":
		return "the lane's recipe should follow its new patch"
	if lab.live:
		lab.play_song()
		var a := lab.live.render_playing(SR)
		lab.stop_song()
		if a.peak() < 0.02:
			return "the opened song didn't play live"
	return ""


## Channel 10 renders a drum at a few strengths and takes: the bake's strength times its gain is the velocity,
## takes alternate, and prepare_drums leaves nothing to render in the tune.
func test_router_drum_strengths_and_takes() -> String:
	if not AKMidiRouter.native_drums_available():
		print("        (native core not built: skipped)")
		return ""
	var r := AKMidiRouter.new()
	r.open_inputs = false
	r.listen = false
	r.omni = false
	r.prepare_drums([37])
	var err := ""
	var made: int = r._drum_cache.size()
	if made != AKMidiRouter.DRUM_STRENGTHS * AKMidiRouter.DRUM_TAKES:
		err = "prepare_drums made %d bakes" % made
	for v in [0.1, 0.35, 0.6, 0.85, 1.0]:
		for i in 3:
			r.note_on(37, v, 10)
	if err == "" and r._drum_cache.size() != made:
		err = "a prepared drum was rendered again"
	var recipe: AKRecipe = r._drum_cache.keys()[0][0]
	var a: Dictionary = r._drum_shot(recipe, 0.5)
	var b: Dictionary = r._drum_shot(recipe, 0.5)
	if err == "" and (a.take == b.take or not is_equal_approx(a.strength * a.gain, 0.5) or not is_equal_approx(a.strength, 0.6)):
		err = "velocity 0.5 played %s then %s" % [a, b]
	r.free()
	return err
