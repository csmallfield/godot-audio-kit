# SPDX-License-Identifier: Apache-2.0
## Creature speech, a prototype: written words spoken by things that aren't people.
##
## A species is one voice with one mouth. Every letter is a place for the mouth to be: how open it is, where it is
## closing, how much it hums, hisses or rolls; the voice glides from each to the next, so a word blends and breaks as
## a spoken one does (measured: real speech changes colour by 0.7-1 octave in 30 ms, dips 18-21 times a second and shuts
## fully about 3). The voice can be a throat (a buzz through formants) or a machine (an oscillator through a moving
## filter). `accent` is a second pitch close to the first, saying the same thing; `inside` puts
## knocks in its throat and chest, behind the mouth. The same word is always the same in a species. Text, stress and clause ends come from AKSpeechText.
extends RefCounted

const Languages := preload("res://tools/creature/languages.gd")

const C4 := 261.6256
const N := 256
const TAIL := 0.07
const VOWEL := {a = 0.0, e = 0.25, i = 0.5, o = 0.75, u = 1.0}
## How open the mouth is, for a machine's filter (octaves above its note).
const OPEN := {a = 2.8, e = 3.3, i = 4.0, o = 1.4, u = 0.5}
const VOWEL_ST := {a = 0.0, e = 1.5, i = 3.0, o = -1.5, u = -3.0}
## Letters to sounds, longest first. Capitals are sounds of two letters: C ch, J j, S sh, T th, X kh, G ng, R a roll, Q a catch.
const SPELL := [["tions", "Suns"], ["tion", "Sun"], ["sion", "Sun"], ["igh", "ai"], ["tch", "C"], ["tu", "Cu"], ["ch", "C"], ["sh", "S"], ["ck", "k"], ["kh", "X"], ["gh", "X"], ["ng", "G"], ["th", "T"], ["ph", "f"], ["wh", "w"], ["qu", "kw"],
	["rr", "R"], ["ce", "se"], ["ci", "si"], ["c", "k"], ["q", "k"], ["x", "ks"], ["j", "J"], ["'", "Q"], ["’", "Q"], ["ee", "i"], ["ea", "i"], ["oo", "u"], ["ou", "au"], ["ow", "au"], ["ay", "ei"], ["ai", "ei"], ["oy", "oi"]]
## Each sound: [seconds, voice, colour shift (octaves), breath, hiss, hiss Hz, roughness, own vowel ("" = its neighbours'), pitch (semitones)].
const SOUNDS := {
	"p": [[0.055, 0.0, -0.45, 0, 0, 900, 0, "", 0], [0.03, 0.0, -0.15, 0.75, 0.08, 1200, 0, "", 0]], "b": [[0.045, 0.14, -0.5, 0, 0, 900, 0, "u", -1], [0.012, 0.6, -0.2, 0, 0.0, 900, 0, "", 0]],
	"t": [[0.045, 0.0, 0.2, 0, 0, 4200, 0, "", 0], [0.03, 0.0, 0.15, 0.75, 0.12, 4000, 0, "", 0]], "d": [[0.035, 0.14, 0.1, 0, 0, 3600, 0, "i", -1], [0.012, 0.6, 0.15, 0, 0.0, 3600, 0, "", 0]],
	"k": [[0.052, 0.0, 0.0, 0, 0, 1900, 0, "", 0], [0.035, 0.0, 0.1, 0.75, 0.12, 2000, 0.15, "", 0]], "g": [[0.045, 0.14, -0.1, 0, 0, 1600, 0.3, "u", -1], [0.014, 0.6, 0.1, 0, 0.0, 1600, 0.3, "", 0]],
	"C": [[0.04, 0.0, 0.1, 0, 0, 3200, 0, "", 0], [0.07, 0.04, 0.15, 0.2, 0.85, 3200, 0, "i", 0]], "J": [[0.03, 0.14, 0.1, 0, 0, 2800, 0, "", -1], [0.05, 0.4, 0.1, 0.1, 0.5, 2800, 0.2, "i", 0]],
	"s": [[0.095, 0.0, 0.2, 0, 0.7, 5800, 0, "i", 0]], "z": [[0.07, 0.4, 0.1, 0, 0.4, 5200, 0.2, "i", -0.5]], "S": [[0.095, 0.0, 0.1, 0.1, 0.8, 2900, 0, "", 0]], "f": [[0.075, 0.0, -0.3, 0.15, 0.35, 4500, 0, "", 0]],
	"v": [[0.055, 0.5, -0.35, 0, 0.18, 3500, 0.1, "", -0.5]], "T": [[0.06, 0.25, 0.0, 0.1, 0.25, 5000, 0, "", 0]], "h": [[0.05, 0.0, 0.0, 0.7, 0.1, 1500, 0, "", 0]], "X": [[0.11, 0.12, -0.1, 0.8, 0.55, 1300, 1.0, "", -2]],
	"m": [[0.07, 0.42, -0.6, 0, 0, 800, 0, "u", 0]], "n": [[0.06, 0.45, -0.25, 0, 0, 800, 0, "u", 0]], "G": [[0.07, 0.4, -0.35, 0, 0, 800, 0.1, "u", 0]],
	"l": [[0.055, 0.6, -0.1, 0, 0, 800, 0, "o", 0]], "r": [[0.065, 0.62, -0.3, 0, 0, 800, 0.25, "o", -0.5]], "w": [[0.06, 0.55, -0.35, 0, 0, 800, 0, "u", 0]], "y": [[0.05, 0.6, 0.15, 0, 0, 800, 0, "i", 0]],
	"R": [[0.026, 0.12, -0.2, 0, 0, 800, 0.6, "", -1], [0.028, 0.8, 0.1, 0, 0, 800, 0.6, "", 0], [0.026, 0.12, -0.2, 0, 0, 800, 0.6, "", -1], [0.028, 0.8, 0.1, 0, 0, 800, 0.6, "", 0], [0.026, 0.15, -0.2, 0, 0, 800, 0.6, "", -1]],
	# (The pop of a stop's release is rendered apart, at its exact moment: POP.)
	# Clicks: a hush, then the mouth's own cavity let go and the vowel straight after (Xhosa: 24-28 dB down, gone in 6-10 ms).
	"!": [[0.075, 0.0, -0.1, 0, 0, 1100, 0, "", 0], [0.018, 0.3, 0.0, 0, 0, 1100, 0, "", 0]], "|": [[0.06, 0.0, 0.1, 0, 0, 2600, 0, "", 0], [0.02, 0.25, 0.1, 0, 0.12, 2600, 0, "", 0]], "#": [[0.065, 0.0, 0.0, 0, 0, 1700, 0, "", 0], [0.025, 0.25, 0.0, 0, 0.1, 1700, 0, "", 0]],
	"Q": [[0.06, 0.0, 0.0, 0, 0, 800, 0, "", 0]]}


static func unit(a: int, b: int) -> float:
	return float(AKSpeechText.mix(a, b, 77) % 100003) / 100003.0


static func bi(a: int, b: int) -> float:
	return unit(a, b) * 2.0 - 1.0


static func pick(list: Array, a: int, b: int) -> Variant:
	return list[mini(list.size() - 1, int(unit(a, b) * list.size()))]


## A word's letters as sounds, one character each.
static func spell(raw: String) -> String:
	var s := raw.to_lower()
	var n := s.length()
	# A silent e makes the vowel before it say its name: nice, made, home.
	if n > 3 and s.ends_with("e") and not VOWEL.has(s[n - 2]) and VOWEL.has(s[n - 3]) and s[n - 2] not in ["r", "m", "v"]:
		var mid: String = {"i": "ai", "a": "ei", "o": "ou_"}.get(s[n - 3], s[n - 3])
		s = s.substr(0, n - 3) + mid.replace("ou_", "o") + ("s" if s[n - 2] == "c" else s[n - 2])
		if mid == "ai":   # past the "ai" of rain
			return spell(s.substr(0, n - 3)) + "ai" + spell(s.substr(n - 1))
	elif n > 3 and s.ends_with("e") and not VOWEL.has(s[n - 2]):
		s = s.substr(0, n - 1)
	var out := ""
	var i := 0
	while i < s.length():
		var hit := false
		for p: Array in SPELL:
			if s.substr(i, p[0].length()) == p[0]:
				out += p[1]
				i += p[0].length()
				hit = true
				break
		if hit:
			continue
		var c := s[i]
		if c == "y" and (i + 1 == s.length() or not VOWEL.has(s[i + 1])):
			c = "i"
		if VOWEL.has(c) or SOUNDS.has(c):
			# A doubled consonant is one; a doubled vowel is held.
			if VOWEL.has(c) or out == "" or out[out.length() - 1] != c:
				out += c
		i += 1
	return out


## A known word in a language: as many syllables as its words have (`words`), made of its sounds, the same every time.
static func translate(w: Dictionary, lang: Dictionary) -> String:
	var h := AKSpeechText.hash32(String(w.norm) + "/" + String(lang.name))
	var n: int = w.syllables.size()
	if not w.function:
		n = maxi(n, int(pick(lang.get("words", [1]), h, 5)))
	w.beat = maxi(0, n - 2) if lang.get("penult", false) else int(unit(h, 6) * n)
	var out := ""
	for i in n:
		var on := Languages.choose(lang.onsets, unit(h, 10 * i + 1))
		var vo := Languages.choose(lang.ends if lang.has("ends") and i == n - 1 else lang.vowels, unit(h, 10 * i + 2))
		var co := Languages.choose(lang.codas, unit(h, 10 * i + 3))
		# Two vowels don't meet, and a little word is a little syllable.
		if on == "" and i > 0 and VOWEL.has(out[out.length() - 1]):
			on = lang.onsets.keys()[int(unit(h, 10 * i + 4) * 4.0)]
		if w.function:
			vo = vo[0]
			co = ""
		out += on + vo + co
	return out


## The line laid out: words of timed segments {t, d, v, sh, br, hs, hz, rg, vow, pt, st, vel, kind, stress, seed}.
static func plan(text: String, sp: Dictionary, lang := {}) -> Dictionary:
	var a := AKSpeechText.analyse(text)
	var salt := AKSpeechText.hash32(String(sp.name))
	var t := 0.05
	var tempo := float(sp.get("tempo", 1.0)) * float(lang.get("rate", 1.0))
	var join := float(lang.get("join", 0.3))
	var machine: bool = sp.get("mouth", "throat") == "filter"
	var rng := float(sp.get("range", 5.0))
	var firm := float(sp.get("consonants", 1.0))   # how long the consonants are held
	var words := []
	for cl: Dictionary in a.clauses:
		var count := int(cl.last) - int(cl.first) + 1
		for wi in range(int(cl.first), int(cl.last) + 1):
			var w: Dictionary = a.words[wi]
			var seed_ := AKSpeechText.mix(AKSpeechText.hash32(String(w.text).to_lower()), salt, 5)
			var sounds := spell(w.text) if not sp.get("raw", false) else String(w.text)   # raw: the text is already sounds
			if not lang.is_empty() and not sp.get("raw", false) and (bool(w.function) or String(w.source).begins_with("dictionary") or int(w.get("occurrence", 0)) < 0):
				sounds = translate(w, lang)
			var x := float(wi - int(cl.first)) / maxf(1.0, count - 1.0)
			var last := wi == int(cl.last)
			var segs := []
			var u := 0.0
			var groups := 0
			var vowel_total := 0
			for i in sounds.length():
				if VOWEL.has(sounds[i]) and (i == 0 or not VOWEL.has(sounds[i - 1])):
					vowel_total += 1
			var st := 0.3 * rng
			var stress := 0.0
			var tone := ""
			for i in sounds.length():
				var c := sounds[i]
				var isv := VOWEL.has(c)
				var sseed := AKSpeechText.mix(seed_, i, 3)
				if isv and (i == 0 or not VOWEL.has(sounds[i - 1])):
					var sy: Array = w.syllables
					stress = [0.0, 1.0, 0.5][int(sy[mini(groups, sy.size() - 1)].stress) if not w.function else 0]
					if w.has("beat") and not w.function:
						stress = 1.0 if groups == int(w.beat) else 0.0
					if vowel_total == 1 and not w.function:
						stress = 1.0
					groups += 1
					var y := 0.25 - 0.5 * x + 0.55 * stress * (1.3 if x == 0.0 else 0.8) + 0.35 * float(lang.get("step", 1.0)) * bi(sseed, 2)
					if cl.end == "!":
						y += 0.45 * (1.0 - x)
					if last:
						y += {"?": 0.9, "!": -0.4, ",": 0.15, "…": -0.7}.get(cl.end, -0.6) * float(groups) / maxf(1.0, vowel_total)
					st = y * rng
					tone = ""
					if lang.has("tones"):
						# The word's own tune; the sentence still bends it.
						var ti := int(unit(sseed, 33) * lang.tones.size())
						tone = lang.tones[ti]
						st = 0.5 * st + float(lang.heights[ti])
					elif lang.has("figure") and stress >= 1.0:
						tone = lang.figure
				var vel := clampf(0.62 + 0.28 * stress + (0.1 if cl.end == "!" else 0.0) - (0.12 if w.function else 0.0), 0.2, 1.0)
				var rate := (0.82 if w.function else 1.0) / tempo
				if isv:
					var held := i > 0 and sounds[i - 1] == c
					var glide := i > 0 and VOWEL.has(sounds[i - 1]) and not held
					var d := (0.065 + 0.05 * stress * float(lang.get("stress", 1.0))) * float(lang.get("vowel", 1.0)) * (0.9 if glide else 1.0) * (1.0 + 0.15 * bi(sseed, 1)) * rate * float(sp.get("vowels", 1.0))
					# A fancy syllable takes its time.
					if unit(sseed, 12) < float(sp.get("fancy", 0.0)) * (0.5 + stress):
						d *= float(sp.get("linger", 1.3))
					if last and groups == vowel_total:
						d *= {"?": 1.35, "!": 1.0, "…": 1.9}.get(cl.end, 1.4)
					if held or glide:
						# One movement: a held vowel grows, a diphthong's second half has the first's syllable.
						if held:
							segs.back().d += d
							u += d
							continue
					segs.append({c = c, t = u, d = d, v = 1.0 if not glide else 0.85, sh = 0.0, br = 0.05, hs = 0.0, hz = 800.0, rg = 0.0, vow = c, pt = VOWEL_ST[c] * float(sp.get("vowel_pitch", 0.3)), st = st, vel = vel, vowel = true, tone = tone, glide = glide, stress = stress, seed = sseed})
					u += d
				else:
					var rows: Array = SOUNDS[c]
					for k in rows.size():
						var r: Array = rows[k]
						var d := float(r[0]) * rate * firm * (1.0 + 0.12 * bi(sseed, 4 + k))
						var v := float(r[1])
						var pt := float(r[8])
						# A joined language leaves its inner stops half open.
						if i > 0 and v < 0.2 and float(r[4]) == 0.0 and c not in ["Q", "!", "|", "#"]:
							v = maxf(v, 0.45 * maxf(0.0, join - 0.3) / 0.7)
							d *= 1.1 - 0.4 * join
						if k == 0 and rows.size() == 2:   # a person's mouth stays shut 60-90 ms
							d *= 1.45
						# How much of the speech is hiss: a hissed sound (s, sh, f, kh) shortened, the puff after a stop softened.
						var hs := float(r[4])
						if rows.size() == 1 and hs >= 0.3:
							d *= float(sp.get("fricative", 1.0))
						var br := float(r[3])
						# A language that hardly breaks keeps a trace of voice through its closures and hisses.
						if v < float(lang.get("leak", 0.0)) and c not in ["Q", "!", "|", "#"]:
							v = float(lang.leak)
						if k == 1 and c in "ptk":   # the breath after a voiceless stop
							d *= float(sp.get("aspirate", 1.0)) * float(lang.get("aspirate", 1.0))
						var e := 1.0
						var hard := float(lang.get("edge", 1.0))   # how hard the language's stops shut and open
						if k == 0 and rows.size() == 2:
							e = lerpf(1.0, 0.3, hard)
						elif k == 1 and rows.size() == 2:
							e = lerpf(1.0, 0.5, hard)
						if machine and c in ["!", "|", "#"] and k == 1:   # a machine clicks with its own tone
							v = 0.9
							pt = {"!": 7.0, "|": 14.0, "#": 10.0}[c]
							d *= 1.6
						segs.append({c = c, t = u, d = d, v = v, sh = float(r[2]), br = br, hs = hs, e = e, hz = float(r[5]), rg = float(r[6]), vow = r[7], pt = pt, st = st, vel = vel, vowel = false, part = k, stress = stress, seed = sseed})
						u += d
			if segs.is_empty():
				continue
			# A consonant with no vowel of its own has the next one's, as the mouth is already going there.
			var nv := "e"
			for i in range(segs.size() - 1, -1, -1):
				if segs[i].vow != "" and segs[i].vowel:
					nv = segs[i].vow
				elif segs[i].vow == "":
					segs[i].vow = nv
			# A consonant before a vowel takes that syllable's pitch too.
			for i in range(segs.size() - 2, -1, -1):
				if not segs[i].vowel:
					segs[i].st = segs[i + 1].st
			words.append({t = t, seed = seed_, segs = segs, dur = u, end = String(cl.end) if last else "", function = bool(w.function), text = w.text, sounds = sounds})
			t += u + float(sp.get("gap", 0.02)) * (0.0 if w.function and not lang.is_empty() else 1.0) / tempo * (1.0 + 0.5 * bi(seed_, 9))
		t += {".": 0.36, "?": 0.38, "!": 0.28, ",": 0.16, "…": 0.5}.get(String(cl.end), 0.25) / tempo * float(sp.get("pause", 1.0))
	return {words = words, dur = t}


# ------------------------------------------------------------------ the voice

## A curve gliding between the segments' values: `up` and `down` seconds to rise and fall; from nothing when `zero`.
static func track(w: Dictionary, f: Callable, up: float, down: float, zero := false, sharp := false) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(N)
	var total: float = w.dur + TAIL
	var segs: Array = w.segs
	var sub := 8
	var dt := total / (N - 1) / sub
	var j := 0
	var y: float = 0.0 if zero else f.call(segs[0])
	for i in N:
		out[i] = y
		for k in sub:
			var t := dt * (i * sub + k)
			while j + 1 < segs.size() and t >= float(segs[j + 1].t):
				j += 1
			var target: float = f.call(segs[j]) if t < float(w.dur) else (0.0 if zero else y)
			var tc: float = (up if target > y else down) * (float(segs[j].get("e", 1.0)) if sharp else 1.0)
			y += (target - y) * (1.0 - exp(-dt / tc))
	return out


static func lfo(p: AKPatch, c: PackedFloat64Array, secs: float, rows: Array) -> void:
	var top := 1e-6
	for v in c:
		top = maxf(top, absf(v))
	var pts := []
	for v in c:
		pts.append(snappedf(v / top, 0.0001))
	add_lfo(p, {shape = "custom", points = pts, interp = "linear", once = true, rate_hz = 1.0 / secs})
	for d: Array in rows:
		var m := {source = "lfo%d" % (2 + p.lfos.size()), dest = d[0], amount = top * float(d[1])}
		if d.size() > 2:
			m.via = d[2]
		p.mods.append(m)


static func add_lfo(p: AKPatch, d: Dictionary) -> void:
	p.lfos.append(d)


static func patch(oscs: Array, filt := {type = "off"}) -> AKPatch:
	var p := AKPatch.new()
	var o: Array[Dictionary] = []
	for d: Dictionary in oscs:
		o.append(d)
	p.oscillators = o
	p.filter = filt
	p.amp_env = {attack_s = 0.002, decay_s = 1.0, sustain = 1.0, release_s = 0.012}
	var m: Array[Dictionary] = []
	p.mods = m
	var l: Array[Dictionary] = []
	p.lfos = l
	p.velocity_sens = 0.0
	return p


## How the mouth moves through the word: its vowel (or opening) and the shift of its closures, as controller moves.
static func mouth_moves(w: Dictionary, sp: Dictionary, secs: float) -> Array:
	var machine: bool = sp.get("mouth", "throat") == "filter"
	var blend := float(sp.get("blend", 1.0))
	var mouth := track(w, func(s: Dictionary) -> float: return (OPEN[s.vow] / 4.0) if machine else VOWEL[s.vow], 0.016 * blend, 0.016 * blend)
	var shift := track(w, func(s: Dictionary) -> float: return s.sh * float(sp.get("closing", 1.0)) * (2.2 if machine else 1.0), 0.013 * blend, 0.010 * blend)
	var out := []
	for i in N:
		var t := secs * i / (N - 1)
		out.append({time_s = t, mod_wheel = clampf(mouth[i], 0.0, 1.0)})
		out.append({time_s = t, aftertouch = clampf(0.5 + 0.5 * shift[i] / (2.0 if machine else 1.0), 0.0, 1.0)})
	return out


static func mouth_filter(sp: Dictionary) -> Dictionary:
	if sp.get("mouth", "throat") == "filter":
		var hz := C4 * pow(2.0, (float(sp.note) - 60.0) / 12.0)
		return {type = "lowpass", cutoff_hz = hz * float(sp.get("open", 1.0)), q = float(sp.get("q", 1.6)), slope_db = 24.0}
	return {type = "formant", vowel = 0.0, formant_set = sp.get("set", "tenor"), formant_shift = float(sp.get("size", 0.0)) - 12.0, formant_q = float(sp.get("q", 1.4))}


## A click is the mouth's own cavity, as big as the creature (semitones from a person's), about as loud as its vowels.
## A stop's release: 5-10 ms of noise at the place it shut. [centre Hz, Q, ms, level dB]; the lips' pop is low and spread,
## the tongue tip's high, the back of the tongue's a narrow peak that follows the vowel to come (K_HZ). b d g pop softer.
const POP := {p = [1000.0, 0.6, 6.0, 0.0], b = [900.0, 0.6, 4.0, -7.0], t = [4600.0, 1.3, 7.0, 0.0], d = [4100.0, 1.3, 5.0, -6.0], k = [0.0, 2.5, 9.0, 0.0], g = [0.0, 2.5, 7.0, -6.0],
	C = [3300.0, 1.5, 6.0, -4.0], J = [2900.0, 1.5, 5.0, -9.0]}
const K_HZ := {i = 2900.0, e = 2500.0, a = 1800.0, o = 1300.0, u = 1150.0}
const CLICKS := {"!": [["click", 0.0, 1.0]], "|": [["click", 9.0, 0.7]], "#": [["click", 4.0, 0.75]]}


## Knocks from inside: struck in the throat or the chest a moment before the mouth opens, heard through the flesh
## (`tissue_hz`, a low-pass) and the same moving mouth as the voice, so they take the word's colour and never lie on top.
## `inside` = {sound: [[kind, cavity (semitones), level], ...]}; "beat" is the push of breath under a stressed vowel.
static func inside(w: Dictionary, sp: Dictionary) -> AKBuffer:
	var secs: float = w.dur + TAIL
	var table: Dictionary = CLICKS.duplicate() if sp.get("mouth", "throat") != "filter" else {}
	table.merge(sp.get("inside", {}), true)
	var hits := {}
	for i in w.segs.size():
		var s: Dictionary = w.segs[i]
		if not s.vowel and int(s.get("part", 0)) == 0:
			for h: Array in table.get(s.c, []):
				# As the closure gives.
				_hit(hits, h[0], s.t + s.d * 0.75 + 0.004 * bi(s.seed, 46), float(h[1]) + (float(sp.get("size", 0.0)) if h[0] == "click" else 0.0) + 1.5 * bi(s.seed, 45), float(h[2]) * s.vel)
		elif s.vowel and s.stress >= 1.0 and not s.glide:
			for h: Array in table.get("beat", []):
				_hit(hits, h[0], s.t - 0.01, float(h[1]) + 1.5 * bi(s.seed, 47), float(h[2]) * s.vel)
	if hits.is_empty():
		return null
	var out: AKBuffer = null
	for kind: String in hits:
		var p := strike(kind)
		for o: Dictionary in p.oscillators:
			o.filter = "1"
		p.filter = mouth_filter(sp)
		p.mods.append({source = "mod_wheel", dest = "vowel", amount = 1.0})
		p.mods.append({source = "aftertouch", dest = "cutoff", amount = 2.0})
		p.effects = [{type = "filter", mode = "lowpass", cutoff_hz = 3200.0 if kind == "click" else float(sp.get("tissue_hz", 1200.0)), q = 0.6, slope_db = 12.0}] as Array[Dictionary]
		var b := AKSynth.render_notes(p, mouth_moves(w, sp, secs) + hits[kind], secs + 0.25, AK.sample_rate)
		if kind == "click":   # from the mouth itself, so as loud as it is, whatever the chest's knocks are
			b.apply_gain(float(sp.get("click", 26.0)) / float(sp.get("inside_level", 1.0)))
		if out == null:
			out = b
		else:
			b.mix_into(out, 0, 1.0)
	return out


static func speak(w: Dictionary, sp: Dictionary) -> AKBuffer:
	var secs: float = w.dur + TAIL
	var machine: bool = sp.get("mouth", "throat") == "filter"
	var blend := float(sp.get("blend", 1.0))   # how slowly it moves from sound to sound
	var level := track(w, func(s: Dictionary) -> float: return s.v * s.vel, 0.009 * blend, 0.007 * blend, true, true)
	var glide := float(sp.get("glide", 0.035))
	var st := track(w, func(s: Dictionary) -> float: return s.st + s.pt, glide, glide)
	var figs: Array = sp.get("figures", ["fall", "arch", "flat"])
	for si in w.segs.size():
		var s: Dictionary = w.segs[si]
		if not s.vowel or s.glide:
			continue
		# A figure belongs to the syllable: its vowels together.
		var d: float = s.d
		if si + 1 < w.segs.size() and w.segs[si + 1].vowel:
			d += w.segs[si + 1].d
		var kind := String(pick(figs, s.seed, 11))
		if s.tone != "":
			kind = s.tone
		var big: bool = unit(s.seed, 12) < float(sp.get("fancy", 0.0)) * (0.5 + s.stress)
		if big:
			kind = String(pick(sp.fancies, s.seed, 14))
		var span: float = float(sp.get("bend", 2.0)) * (float(sp.get("fancy_span", 1.5)) if big else 1.0) * (0.6 + 0.4 * s.stress)
		if s.tone != "" and not big and sp.has("_span"):
			span = float(sp._span)
		for i in N:
			var x: float = (secs * i / (N - 1) - s.t) / d
			if x >= 0.0 and x < 1.0:
				var sh := _shape(kind, x, d)
				# The figure comes in and goes out with the vowel, so it joins its neighbours.
				st[i] += span * sh.x * smoothstep(0.0, 0.12, x) * (1.0 - smoothstep(0.85, 1.0, x))
				if big and kind in ["trill", "chirps", "steps", "steps_down"]:
					level[i] *= lerpf(0.25, 1.0, sh.y)
	var rough := track(w, func(s: Dictionary) -> float: return clampf(s.rg + (float(sp.get("growl", 0.0)) * (0.6 + 0.6 * s.stress) if s.v > 0.3 else 0.0), 0.0, 1.0), 0.015, 0.03)
	# Creak: at the end of a statement the voice runs out of air and drops into slow, uneven pulses (vocal fry).
	var fry := float(sp.get("fry", 0.0)) * (1.0 if w.end in [".", "…", ","] else 0.0) * (0.5 if w.end == "," else 1.0)
	if fry > 0.0:
		for i in N:
			var k := smoothstep(0.55, 0.95, float(i) / (N - 1))
			rough[i] = clampf(rough[i] + fry * k, 0.0, 1.0)
			st[i] -= 1.5 * fry * k
	var slack := float(sp.get("slack", 0.0))
	for i in N:
		st[i] -= slack * rough[i] * rough[i]
	var breath := track(w, func(s: Dictionary) -> float: return s.br * s.vel, 0.006, 0.014, true, true)
	var hiss := track(w, func(s: Dictionary) -> float: return s.hs * s.vel, 0.007, 0.011, true, true)
	var where := track(w, func(s: Dictionary) -> float: return log(minf(s.hz, float(sp.get("hiss_top", 6000.0))) / 2000.0) / log(2.0), 0.012, 0.012)
	var note := float(sp.note)
	var filt := mouth_filter(sp)
	var ac: Dictionary = sp.get("accent", {})
	var gap := 0.0
	if not ac.is_empty():
		gap = float(pick(ac.home if w.end == "." and ac.has("home") else ac.over, w.seed, 51))
	var pa := patch([
		{shape = sp.get("wave", "pulse"), width = sp.get("width", 0.18), level = 0.0, filter = "1", drift = sp.get("drift", 3.0), stack = int(sp.get("stack", 1)), stack_cents = 14.0, fm_from = 6, fm_index = float(sp.get("fm", 0.0))},
		{shape = "pulse", width = 0.12, semitones = -12.0, level = 0.0, filter = "1", drift = 4.0},
		{shape = "noise", color = "pink", level = 0.0, filter = "1"},
		{shape = "noise", color = "white", level = 0.0, filter = "2"},
		{shape = ac.get("wave", "triangle"), semitones = gap, level = 0.0, filter = ac.get("through", "1"), drift = 4.0, width = 0.3},
		{shape = "sine", ratio = float(sp.get("ratio", 2.0)), level = 0.0, drift = 0.0},
		{shape = "sine", level = 0.0, filter = "none", drift = 3.0}], filt)
	pa.filter2 = {type = "bandpass", cutoff_hz = 2000.0 * float(sp.get("hiss_at", 1.0)), q = float(sp.get("hiss_q", 1.1)), slope_db = 24.0}
	pa.filter_routing = "parallel"
	pa.bend_range = 0.0
	pa.lfo1 = {shape = "custom", points = [1.0, 0.55, 0.1, -0.4, -0.75, -0.95, -1.0, -0.6, 0.4], interp = "linear", rate_hz = float(sp.get("growl_hz", 30.0))}
	pa.lfo2 = {shape = "smooth", rate_hz = 48.0}
	var g := float(sp.get("level", 1.0))
	lfo(pa, level, secs, [["osc1.level", g], ["osc2.level", g * float(sp.get("sub", 0.0))], ["osc5.level", g * float(ac.get("level", 0.0))], ["osc7.level", g * float(sp.get("body", 0.0))]])
	lfo(pa, st, secs, [["pitch", 1.0]] + ([["cutoff", 1.0 / 12.0]] if machine else []))
	lfo(pa, breath, secs, [["osc3.level", g * float(sp.get("breath", 0.5))]])
	lfo(pa, hiss, secs, [["osc4.level", float(sp.get("hiss", 0.5))], ["osc1.fm", float(sp.get("hiss_fm", 0.0))]])
	lfo(pa, rough, secs, [["amp", -0.2], ["amp", 0.5, "lfo1"], ["amp", 0.3, "lfo2"], ["pitch", float(sp.get("uneven", 1.2)), "lfo2"]])
	add_lfo(pa, {shape = "smooth", rate_hz = 6.0})
	for m: Dictionary in [{source = "mod_wheel", dest = "cutoff" if machine else "vowel", amount = 4.0 if machine else 1.0}, {source = "aftertouch", dest = "cutoff", amount = 4.0 if machine else 2.0}, {source = "bend", dest = "cutoff2", amount = 3.0},
			{source = "lfo2", dest = "lfo1.rate", amount = 0.6}, {source = "lfo8", dest = "pitch", amount = float(sp.get("sway", 0.12))}, {source = "lfo2", dest = "pitch", amount = float(sp.get("jitter", 0.05))}]:
		pa.mods.append(m)
	if machine:
		pa.filter.cutoff_hz /= 4.0   # aftertouch's middle
	pa.seed = 1 + int(w.seed) % 9973
	var notes := mouth_moves(w, sp, secs)
	for i in N:
		notes.append({time_s = secs * i / (N - 1), bend = clampf(where[i] / 3.0, -1.0, 1.0)})
	notes.append({time_s = 0.0, note = note, velocity = 1.0, length_s = secs - 0.02})
	return AKSynth.render_notes(pa, notes, secs + 0.05, AK.sample_rate)


## A movement of pitch (-1..1) and level (0..1) across a syllable.
static func _shape(kind: String, x: float, d: float) -> Vector2:
	# In over 12 ms and out over 35, however long it is: a voice, not a switch.
	var edge := smoothstep(0.0, minf(0.35, 0.012 / d), x) * (1.0 - smoothstep(1.0 - minf(0.5, 0.035 / d), 1.0, x))
	var hump := edge
	match kind:
		"rise": return Vector2(lerpf(-0.7, 1.0, x * x), hump)
		"fall": return Vector2(lerpf(0.8, -1.0, pow(x, 1.4)), hump)
		"arch": return Vector2(sin(PI * x) * 1.6 - 0.8, hump)
		"dip": return Vector2(0.6 - 1.5 * sin(PI * x), hump)
		"flat": return Vector2(0.0, hump)
		"hook": return Vector2(-0.9 + 1.9 * smoothstep(0.55, 0.9, x), hump)
		"warble": return Vector2(0.45 * sin(TAU * x * roundf(maxf(2.0, d * 24.0))), hump)
		"trill":   # two notes by turns, the gap between them just heard
			var n := roundf(maxf(3.0, d * 22.0))
			var f := fposmod(x * n, 1.0)
			return Vector2(0.5 if fposmod(x * n, 2.0) < 1.0 else -0.5, hump * smoothstep(0.0, 0.14, f) * (1.0 - smoothstep(0.82, 1.0, f)))
		"chirps":   # the same quick sweep again and again
			var n2 := roundf(maxf(2.0, d * 14.0))
			var g := fposmod(x * n2, 1.0)
			return Vector2(lerpf(0.9, -0.8, g), hump * pow(sin(PI * clampf(g / 0.72, 0.0, 1.0)), 0.6) if g < 0.72 else 0.0)
		"whoo":   # a long one: up, over and away down
			return Vector2(lerpf(-0.6, -0.9, x) + 1.7 * pow(sin(PI * pow(x, 0.7)), 1.5), hump)
		"blip":
			return Vector2(0.0, smoothstep(0.0, 0.1, x) * (1.0 - smoothstep(0.55, 0.95, x)))
		"boop":   # round: it leans down as it dies
			return Vector2(0.3 - 1.0 * x, smoothstep(0.0, 0.12, x) * pow(1.0 - x, 0.6))
		"zip":
			return Vector2(lerpf(-1.0, 1.0, pow(x, 0.7)), hump)
		"steps":
			return Vector2([-0.8, 0.3, 1.0, -0.2, 0.6][int(x * 4.99)], 1.0 * edge * smoothstep(0.0, 0.12, fposmod(x * 5.0, 1.0)) * (1.0 - smoothstep(0.7, 0.9, fposmod(x * 5.0, 1.0))))
		"steps_down":
			return Vector2([1.0, 0.45, -0.1, -0.6, -1.0][int(x * 4.99)], 1.0 * edge * smoothstep(0.0, 0.12, fposmod(x * 5.0, 1.0)) * (1.0 - smoothstep(0.7, 0.9, fposmod(x * 5.0, 1.0))))
	return Vector2(0.0, hump)


# ------------------------------------------------------------------ clicks, pops, scrapes

static func modal(rows: Array, level: float, extra := {}) -> Dictionary:
	var m := []
	for r: Array in rows:
		m.append({ratio = float(r[0]) / C4, level = db_to_linear(float(r[1])), decay_s = float(r[2])})
	var d := {shape = "modal", modes = m, normalize = false, level = level, contact_ms = 0.05, vary_db = 3.0, drift = 0.0}
	d.merge(extra, true)
	return d


static func burst(bands: Array, level: float, extra := {}) -> Dictionary:
	var d := {shape = "cluster", bands = bands, count = 90, spacing = 0.7, blur = 1.0, level = level, vary_db = 2.0, drift = 0.0}
	d.merge(extra, true)
	return d


## One patch a kind of sound; the note (60 as written) is the size of the cavity that answers.
static func strike(kind: String) -> AKPatch:
	var p: AKPatch
	match kind:
		"k":   # the back of the tongue leaving the palate: a hollow, dull click
			p = patch([modal([[760, 0, 0.011], [1520, -3, 0.008], [2500, -7, 0.005], [3900, -13, 0.003]], 0.8),
				burst([[400, -12, 0.006], [1400, 0, 0.008], [3000, -5, 0.006], [7000, -16, 0.003]], 0.5)])
		"t":   # the tip: small and bright
			p = patch([modal([[2300, 0, 0.005], [3700, -2, 0.004], [5900, -8, 0.0025]], 0.6),
				burst([[1500, -10, 0.003], [4000, 0, 0.005], [8000, -8, 0.003]], 0.4)])
		"p":   # lips popping open: the mouth behind them rises in pitch as it opens
			p = patch([{shape = "sine", level = 0.9, drift = 0.0}, burst([[150, 0, 0.008], [600, -4, 0.006], [1800, -14, 0.003]], 0.45)])
			p.amp_env = {attack_s = 0.0008, decay_s = 0.022, sustain = 0.0, release_s = 0.02, curve = "exp"}
			p.env2 = {attack_s = 0.0, decay_s = 0.014, sustain = 0.0, release_s = 0.02, curve = "exp"}
			p.mods = [{source = "env2", dest = "osc1.pitch", amount = -13.0}] as Array[Dictionary]
		"c":   # ch: let go, then scraped along the palate
			p = patch([modal([[1700, 0, 0.006], [3100, -3, 0.004]], 0.35),
				burst([[900, -14, 0.02, 0.002], [2300, -1, 0.034, 0.004], [3600, 0, 0.032, 0.004], [6000, -7, 0.024, 0.003], [10000, -18, 0.012]], 0.62, {count = 130})])
		"s":   # a hiss let past the teeth
			p = patch([burst([[1800, -16, 0.03, 0.02], [3800, -2, 0.034, 0.022], [5600, 0, 0.034, 0.022], [9000, -10, 0.025, 0.02]], 0.42, {count = 130})])
		"tick":   # a mandible, a claw
			p = patch([modal([[2900, 0, 0.0035], [4700, -2, 0.0025], [1250, -8, 0.005]], 0.6), burst([[3000, 0, 0.002], [7500, -4, 0.0015]], 0.35)])
		"click":   # a Xhosa q: one cavity at about 1.1 kHz, full below it and little above, 20 dB down in 10 ms
			p = patch([modal([[1080, 0, 0.0045], [560, -4, 0.005], [1750, -12, 0.003], [2300, -19, 0.002]], 1.0), burst([[300, -8, 0.005], [700, -2, 0.0045], [1100, 0, 0.004], [1700, -9, 0.003], [4000, -24, 0.002]], 0.9)])
		"block":   # hollow wood
			p = patch([modal([[520, 0, 0.034], [1390, -7, 0.016], [2260, -13, 0.009], [3800, -20, 0.005]], 0.8), burst([[500, -8, 0.005], [1800, -4, 0.004], [5000, -13, 0.002]], 0.45)])
		"log":
			p = patch([modal([[148, 0, 0.11], [231, -5, 0.07], [420, -9, 0.04], [870, -15, 0.018]], 0.9), burst([[160, -6, 0.02], [700, -4, 0.008], [2600, -14, 0.003]], 0.5)])
		"drip":   # a bubble closing: its pitch climbs as it shrinks
			p = patch([{shape = "sine", level = 0.8, drift = 0.0}])
			p.amp_env = {attack_s = 0.001, decay_s = 0.04, sustain = 0.0, release_s = 0.03, curve = "exp"}
			p.env2 = {attack_s = 0.0, decay_s = 0.05, sustain = 0.0, release_s = 0.1, curve = "exp"}
			p.mods = [{source = "env2", dest = "osc1.pitch", amount = -9.0}] as Array[Dictionary]
		"ping":   # a whale's click: a few cycles, very sharp
			p = patch([modal([[3400, 0, 0.0011], [6800, -5, 0.0007], [1500, -5, 0.0018]], 1.1, {contact_ms = 0.02})])
		"snort":
			p = patch([burst([[120, -4, 0.07, 0.006], [330, 0, 0.09, 0.01], [900, -5, 0.07, 0.01], [2200, -13, 0.04, 0.01], [5000, -24, 0.03]], 0.7, {count = 150})])
		_:
			push_error("no strike '%s'" % kind)
	p.velocity_sens = 0.9
	p.polyphony = 24
	if kind not in ["p", "drip"]:
		p.amp_env = {attack_s = 0.0, decay_s = 4.0, sustain = 1.0, release_s = 0.05}
	return p


static func _hit(out: Dictionary, kind: String, t: float, st: float, vel: float) -> void:
	if not out.has(kind):
		out[kind] = []
	out[kind].append({time_s = maxf(0.0, t), note = 60.0 + st, velocity = clampf(vel, 0.02, 1.0), length_s = 0.15})


# ------------------------------------------------------------------ speaking

## The pops of a word's stops, against its voice `vb` (each about as loud as its vowels' peak, `pop` dB more).
static func pops(w: Dictionary, sp: Dictionary, vb: AKBuffer) -> AKBuffer:
	var sr := vb.sample_rate
	var top := 0.0
	var win := roundi(0.01 * sr)
	for i in range(0, vb.frames() - win, win):
		var e := 0.0
		for j in range(i, i + win, 4):
			e += vb.l[j] * vb.l[j]
		top = maxf(top, sqrt(e / (win / 4.0)))
	var out: AKBuffer = null
	for s: Dictionary in w.segs:
		if s.vowel or int(s.get("part", 0)) != 1 or not POP.has(s.c):
			continue
		var q: Array = POP[s.c]
		var hz: float = float(q[0]) if float(q[0]) > 0.0 else float(K_HZ.get(s.vow, 1800.0))
		var ms: float = float(q[2])
		var amp: float = top * db_to_linear(float(q[3]) + float(sp.get("pop", 0.0))) * s.vel * 5.0
		if out == null:
			out = AKBuffer.new(vb.frames(), sr)
		# RBJ band-pass, white noise, a 0.3 ms rise and a fall over the burst
		var w0 := TAU * minf(hz, sr * 0.45) / sr
		var al := sin(w0) / (2.0 * float(q[1]))
		var a0 := 1.0 + al
		var b0 := al / a0
		var a1 := -2.0 * cos(w0) / a0
		var a2 := (1.0 - al) / a0
		var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
		var start := roundi(float(s.t) * sr)
		var n := roundi(ms * 0.003 * sr)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(s.seed) * 31 + 7
		for i in n:
			var x := rng.randf_range(-1.0, 1.0)
			var y := b0 * x - b0 * x2 - a1 * y1 - a2 * y2
			x2 = x1; x1 = x; y2 = y1; y1 = y
			var t := float(i) / sr
			var env := minf(1.0, t / 0.0003) * exp(-t / (ms * 0.0004))
			var k := start + i
			if k < out.frames():
				out.l[k] += y * env * amp
				out.r[k] += y * env * amp
	return out


## A line spoken: {buf, plan, layers}.
static func say(text: String, sp: Dictionary, lang := {}) -> Dictionary:
	if not lang.is_empty():
		sp = sp.duplicate()
		sp.blend = float(sp.get("blend", 1.0)) * lerpf(0.85, 1.35, float(lang.get("join", 0.3)))
		if lang.has("span"):
			sp._span = float(lang.span) * clampf(float(sp.get("range", 5.0)) / 4.0, 0.8, 1.6)
	var pl := plan(text, sp, lang)
	var sr := AK.sample_rate
	var frames := roundi((pl.dur + 0.4) * sr)
	var layers := {voice = AKBuffer.new(frames, sr)}
	for w: Dictionary in pl.words:
		var vb := speak(w, sp)
		vb.mix_into(layers.voice, roundi(w.t * sr), 1.0)
		var pb := pops(w, sp, vb)
		if pb != null:
			pb.mix_into(layers.voice, roundi(w.t * sr), 1.0)
		var knocks := inside(w, sp)
		if knocks != null:
			if not layers.has("inside"):
				layers.inside = AKBuffer.new(frames, sr)
			knocks.mix_into(layers.inside, roundi(w.t * sr), float(sp.get("inside_level", 1.0)))
	var mix := AKBuffer.new(frames, sr)
	for name: String in layers:
		layers[name].mix_into(mix, 0, 1.0)
	if sp.has("fx"):
		var fx: Array[Dictionary] = []
		for d: Dictionary in sp.fx:
			fx.append(d)
		mix.resize(frames + roundi(AKStreamFx.tail_s(fx) * sr))
		var lr := AKStreamFx.process(fx, mix.l, mix.r, sr)
		mix.l = lr[0]
		mix.r = lr[1]
	var last := mix.frames() - 1
	while last > 0 and absf(mix.l[last]) < 0.0004:
		last -= 1
	mix.resize(mini(mix.frames(), last + roundi(0.02 * sr)))
	return {buf = mix, plan = pl, layers = layers}
