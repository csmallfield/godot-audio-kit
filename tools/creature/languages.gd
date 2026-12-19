# SPDX-License-Identifier: Apache-2.0
## The prototype's languages: what any creature can speak. Each has its own sounds, syllables, rhythm and melody, after
## measurements of people reading in 28 languages (Google FLEURS, CC BY 4.0, measured only: speech_measure.py).
## A known word becomes a word of the language, the same one every time; one you invent is said as written.
##   words                     how many syllables a word has
##   onsets / vowels / codas   sound(s): how often ("" = none)
##   rate, vowel, stress       speed, vowel length, how much longer a stressed one is
##   join                      0 stops shut hard .. 1 everything runs together
##   edge                      0 stops shut and open softly .. 1 hard (the default)
##   leak                      the least voice left through a closure or a hiss (0 silent)
##   aspirate                  how long the breath after p t k lasts
##   tones, span               the figures a syllable's pitch can take (its word decides), semitones; `step` between syllables
extends RefCounted

const NAMES := ["smooth", "tonal", "click", "clipped", "rolling", "open", "even", "fused"]
const LIKE := {smooth = "ta_in", tonal = "cmn_hans_cn", click = "xh_za", clipped = "ka_ge", rolling = "it_it", open = "mi_nz", even = "ja_jp"}


static func get_language(name: String) -> Dictionary:
	match name:
		"smooth":   # Tamil, Hindi, Yoruba: voiced, humming, few hisses; the mouth never quite shuts
			return {name = name, words = [2, 2, 3, 3, 4], onsets = {"n": 5, "m": 4, "l": 4, "r": 4, "v": 3, "y": 3, "d": 4, "g": 3, "b": 2, "k": 2, "t": 2, "": 2}, vowels = {"a": 7, "aa": 3, "i": 4, "u": 4, "e": 2, "o": 2}, codas = {"": 8, "n": 3, "m": 2, "l": 2, "r": 2},
				rate = 0.95, vowel = 0.85, stress = 0.5, join = 0.42, edge = 0.6}
		"tonal":   # Mandarin, Vietnamese: one shape of syllable, and the pitch is part of the word
			return {name = name, words = [1, 1, 2, 2], onsets = {"S": 2, "C": 2, "J": 2, "s": 1, "h": 2, "l": 2, "m": 2, "n": 2, "d": 4, "t": 3, "b": 3, "k": 2, "g": 3, "p": 1, "w": 2, "y": 2}, vowels = {"a": 4, "i": 4, "u": 3, "e": 3, "ai": 2, "au": 2, "ia": 2, "uo": 2, "ei": 2}, codas = {"": 6, "n": 3, "G": 3},
				rate = 1.0, vowel = 0.62, stress = 0.4, join = 0.05, tones = ["flat", "rise", "dip", "fall"], heights = [3.0, 0.0, -2.5, 2.0], span = 3.2}
		"click":   # Xhosa, Zulu: open syllables, long vowels, clicks in the place of stops
			return {name = name, words = [2, 3, 3, 4], onsets = {"!": 4, "|": 3, "#": 2, "n!": 2, "n|": 1, "nd": 2, "mb": 2, "k": 2, "l": 3, "w": 3, "y": 2, "z": 2, "b": 2, "t": 1, "h": 1, "s": 1}, vowels = {"a": 6, "e": 4, "i": 4, "o": 3, "u": 4}, codas = {"": 1},
				rate = 0.85, vowel = 1.7, stress = 0.8, join = 0.5, edge = 0.5, tones = ["flat", "flat", "fall"], heights = [1.5, -1.5, 1.0], span = 1.5}
		"clipped":   # Georgian: runs of consonants, popped stops, short vowels
			return {name = name, words = [1, 2, 2, 3], onsets = {"tk": 2, "ks": 2, "kS": 1, "Sk": 1, "spt": 1, "C": 2, "kr": 2, "sX": 1, "tsk": 2, "g": 2, "gv": 2, "p": 2, "t": 2, "k": 2, "X": 2, "S": 2, "dz": 2, "m": 1, "r": 1, "": 1}, vowels = {"a": 4, "e": 4, "i": 5, "o": 3, "u": 2}, codas = {"": 4, "s": 2, "k": 2, "X": 1, "rt": 1, "ts": 1, "b": 1, "Q": 2},
				rate = 0.95, vowel = 0.8, stress = 0.35, join = 0.3, edge = 0.35, leak = 0.09, step = 1.4}
		"rolling":   # Italian, Spanish: open syllables, the last but one long and high, rolled r
			return {name = name, words = [2, 2, 3, 3, 4], onsets = {"R": 3, "l": 3, "n": 2, "m": 2, "d": 3, "t": 3, "k": 3, "s": 2, "p": 2, "v": 2, "C": 2, "b": 1, "g": 1, "tr": 1, "st": 1, "sp": 1, "": 2}, vowels = {"a": 6, "o": 5, "e": 4, "i": 4, "ia": 1, "io": 1, "ue": 1}, codas = {"": 9, "n": 2, "r": 1, "l": 1, "s": 1}, ends = {"a": 4, "o": 4, "e": 2, "i": 2},
				rate = 1.05, vowel = 1.0, stress = 1.0, join = 0.25, penult = true, figure = "fall"}
		"open":   # Maori: ten consonants, every syllable ends in a vowel, hard stops
			return {name = name, words = [2, 2, 3, 4], onsets = {"h": 2, "k": 4, "m": 2, "n": 2, "G": 2, "p": 2, "r": 3, "t": 4, "w": 3, "f": 1, "": 4}, vowels = {"a": 6, "e": 3, "i": 4, "o": 4, "u": 3, "aa": 2, "ai": 1, "au": 1, "oi": 1}, codas = {"": 1},
				rate = 0.64, vowel = 0.75, stress = 0.7, join = 0.1, step = 1.3}
		"even":   # Japanese: every beat the same length, a step in pitch rather than a push
			return {name = name, words = [2, 3, 3, 4], onsets = {"k": 4, "s": 3, "S": 2, "t": 3, "n": 4, "h": 1, "m": 3, "r": 3, "g": 2, "d": 1, "y": 1, "w": 1, "C": 1, "ts": 1, "": 2}, vowels = {"a": 5, "i": 4, "u": 3, "e": 3, "o": 4, "oo": 1}, codas = {"": 9, "n": 2, "Q": 1},
				rate = 0.9, vowel = 1.0, stress = 0.0, join = 0.35, edge = 0.5, leak = 0.08, tones = ["flat", "fall", "fall"], heights = [2.6, -1.6, 1.2], span = 1.5}
		"fused":   # strong stops on open vowels (kah, doh, boh), and hisses knotted into stops (spht, schk, ksha)
			return {name = name, words = [1, 2, 2, 3], onsets = {"k": 5, "d": 4, "b": 4, "g": 2, "t": 2, "p": 2, "m": 1, "r": 1, "sp": 2, "Sk": 2, "kS": 2, "pt": 1, "st": 1, "": 1}, vowels = {"a": 6, "aa": 3, "o": 5, "oo": 2, "e": 2, "i": 1, "u": 1}, codas = {"": 7, "k": 2, "Sk": 1, "pt": 1, "pht": 1, "ks": 1, "St": 1, "p": 1},
				rate = 0.95, vowel = 1.1, stress = 0.8, join = 0.12, aspirate = 1.2, step = 1.0}
	return {}


static func choose(table: Dictionary, x: float) -> String:
	var total := 0.0
	for k: String in table:
		total += float(table[k])
	x *= total
	for k: String in table:
		x -= float(table[k])
		if x < 0.0:
			return k
	return table.keys()[-1]
