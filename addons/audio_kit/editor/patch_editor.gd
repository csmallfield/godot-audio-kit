# SPDX-License-Identifier: Apache-2.0
## Panels for every part of an AKPatch, so an instrument can be built without
## editing the .tres: oscillators (shape, tuning, FM, sync, ring, tables),
## voice settings, the filter and filter 2, the envelopes (ADSR, stages, DX7 or CZ, with a
## picture of each, up to eight), two LFOs and up to six more (`lfos`), the macros,
## the modulation matrix and the effect chain. Oscillators show their operator fields
## (an FM list, ratio, their own envelopes, key scaling) when set, or on asking (Op), and
## each shape's own fields (a stack, noise color, start phase, a sample picker, partials and
## modes, grains). Tempo and the arpeggiator, analogue drift and slop, voice-slot pan, a level by
## key, the note-tuned comb, the pre-filter and saturation have panels too. A key that is unset
## shows the engine's default and is written only when its control is changed.
##
## Every edit is an undoable action (in the editor, part of the editor's
## history, so Ctrl+Z works), and writes the patch at once, so a playing
## AKSynthStream hears it. Edits by path work from code too:
##
##   ed.set_param("filter.cutoff_hz", 800.0)
##   ed.set_param("oscillators.1.shape", "square")
##   ed.add_mod("env2", "cutoff", 3.0)
##   ed.add_effect("chorus")
@tool
class_name AKPatchEditor
extends ScrollContainer

## After any edit made here (the patch has already changed).
signal edited(path: String)

## Missing keys read as these (the same defaults AKPatch.compile uses).
const OSC_DEFAULTS := {shape = "sine", level = 1.0, semitones = 0.0, cents = 0.0, width = 0.5, position = 0.0, pan = 0.0, filtered = true,
	table = "basic", fm_from = 0, fm_index = 0.0, sync_to = 0, ring_from = 0,
	source = "sine", envelope = "hann", density = 20.0, grain_ms = 50.0, jitter = 0.0, spray = 0.0, pan_spread = 0.0, position_jitter = 0.0,
	stack = 1, stack_cents = 0.0, fm_mode = "phase", color = "white", phase = 0.0, free = false, drift = 1.0, track = 1.0, start_s = 0.0,
	stretch = 0.0, hardness = 1.0, rolloff = 1.0, normalize = true, excite_from = 0,
	rise_s = 0.0, contact_ms = 0.0, contact_velocity = 1.0, vary_db = 0.0, bands = "cymbal", count = 200, spacing = 0.5, reverse_s = 0.0, blur = 0.0, delay_s = 0.0, spread_db = 0.0, group_hz = 90.0, decay_spread = 0.0}
const FILTER_DEFAULTS := {type = "lowpass", cutoff_hz = 18000.0, q = 0.707, slope_db = 12.0, resonance = 0.3, drive = 1.0}
const ENV_DEFAULTS := {attack_s = 0.0, decay_s = 0.2, sustain = 0.0, release_s = 0.15, curve = "linear"}
const LFO_DEFAULTS := {shape = "sine", rate_hz = 1.0, delay_s = 0.0, width = 0.5, phase = 0.0, free = false, rate_sync = "",
	interp = "linear", once = false}
## Filter 1's extra keys (the diode, the saturation) and either filter's formant and comb-type keys, unset.
const FILTER_EXTRA_DEFAULTS := {poles = 4.0, low = 1.0, band = 0.0, high = 0.0, gain_db = 0.0, diode = false, sat_gain_db = 12.0,
	sat_ceiling = 1.0, sat_curve = "exp", vowel = 0.0, formant_set = "tenor", formant_shift = 0.0, formant_q = 1.0,
	comb_feedback = 0.5, comb_damp_hz = 4000.0}
## The patch-wide dictionaries' keys, unset (what the engine uses).
const DICT_DEFAULTS := {
	arp = {on = true, mode = "up", octaves = 1, rate = "1/16", gate = 0.5},
	comb = {semitones = 0.0, cents = 0.0, feedback = 0.0, damp_hz = 4000.0, damp_track = 0.0},
	pre_filter = {lowpass_hz = 8000.0, highpass_hz = 80.0},
	drift = {cents = 0.0, rate_hz = 0.5},
	slop = {pitch_cents = 0.0, cutoff_octaves = 0.0, env_time = 0.0, level_db = 0.0},
}
## Note lengths offered for tempo sync (LFO rate_sync, the arpeggiator's rate, the delay's time_sync).
const SYNC_LENGTHS := ["4/1", "2/1", "1/1", "1/2", "1/2.", "1/2t", "1/4", "1/4.", "1/4t", "1/8", "1/8.", "1/8t",
	"1/16", "1/16.", "1/16t", "1/32", "1/32t"]
const OP_DEFAULTS := {pd_wave = "saw", pd_wave2 = "", pd_window = "none", pd_amount = 0.0, pd_noise = false, level_env = 0,
	shape_env = 0, pitch_env = 0, ratio = 1.0, fixed_hz = 0.0, feedback = 0.0, velocity_sens = 0.0, filter = ""}
const DX7_ENV_DEFAULTS := {output_level = 99, rate_scaling = 0, velocity_sens = 0}
const CZ_ENV_DEFAULTS := {kind = "dca", sustain = -1}
## Keys that make an oscillator an operator (its panel shows them).
const OP_KEYS := ["fm", "feedback", "level_env", "shape_env", "pitch_env", "ratio", "fixed_hz", "dx7_freq", "velocity_sens", "key_scaling"]
const ENV_MODES := ["adsr", "stages", "dx7", "dx7_pitch", "cz"]
## A new envelope of each mode.
const ENV_TEMPLATES := {
	adsr = {attack_s = 0.01, decay_s = 0.3, sustain = 0.7, release_s = 0.3},
	stages = {stages = [{time_s = 0.01, level = 1.0}, {time_s = 0.3, level = 0.7}, {time_s = 0.3, level = 0.0}], sustain = 1},
	dx7 = {mode = "dx7", rates = [99, 50, 35, 40], levels = [99, 80, 60, 0], output_level = 99, rate_scaling = 0, velocity_sens = 0},
	dx7_pitch = {mode = "dx7_pitch", rates = [99, 99, 99, 99], levels = [50, 50, 50, 50]},
	cz = {mode = "cz", kind = "dca", steps = [[119, 127], [80, 110], [60, 0]], sustain = 1, end = 2},
}

## Slider ranges: key -> [min, max, options]. Shared by oscillators,
## envelopes, LFOs, the filter, voice settings and effects.
const RANGES := {
	level = [0.0, 1.5, {}], semitones = [-48.0, 48.0, {integer = true, unit = " st"}], cents = [-100.0, 100.0, {unit = " c"}],
	width = [0.01, 0.99, {}], position = [0.0, 1.0, {}], fm_index = [0.0, 20.0, {tip = "FM depth in radians"}],
	attack_s = [0.001, 10.0, {log = true, unit = " s"}], decay_s = [0.001, 10.0, {log = true, unit = " s"}],
	sustain = [0.0, 1.0, {}], release_s = [0.001, 10.0, {log = true, unit = " s"}],
	rate_hz = [0.01, 50.0, {log = true, unit = " Hz"}], delay_s = [0.0, 5.0, {unit = " s"}],
	cutoff_hz = [20.0, 20000.0, {log = true, unit = " Hz"}], q = [0.1, 20.0, {log = true}],
	resonance = [0.0, 1.2, {tip = "Near 1 the ladder rings at the cutoff; above, it oscillates"}],
	drive = [0.1, 10.0, {log = true}],
	unison = [1.0, 16.0, {integer = true}], detune_cents = [0.0, 100.0, {unit = " c"}], spread = [0.0, 1.0, {}],
	unison_level = [0.0, 1.0, {tip = "The stacked voices' level against the middle one"}],
	velocity_curve = [0.25, 4.0, {log = true, tip = "1 linear, 2 squared (velocity 64 is 12 dB down)"}],
	polyphony = [1.0, 32.0, {integer = true}], glide_s = [0.0, 2.0, {unit = " s"}], bend_range = [0.0, 24.0, {integer = true, unit = " st"}],
	velocity_sens = [0.0, 1.0, {}], gain_db = [-36.0, 12.0, {unit = " dB"}], pan = [-1.0, 1.0, {}],
	seed = [0.0, 9999.0, {integer = true}],
	# Phase 2-4 fields
	pd_amount = [0.0, 1.0, {tip = "0 a cosine .. 1 the full wave (the CZ's DCW)"}],
	density = [0.1, 1000.0, {log = true, unit = " /s", tip = "Grains a second"}], grain_ms = [1.0, 2000.0, {log = true, unit = " ms"}],
	spray = [0.0, 48.0, {unit = " st", tip = "Each grain's pitch, up to this far either way at random"}],
	pan_spread = [0.0, 1.0, {tip = "Each grain placed at random across this much of the field"}],
	position_jitter = [0.0, 1.0, {tip = "Where each grain reads, up to this far either way at random"}],
	op_ratio = [0.125, 32.0, {log = true, tip = "Multiplies the note's frequency"}],
	fixed_hz = [0.0, 8000.0, {unit = " Hz", tip = "0: follows the key"}],
	op_feedback = [0.0, 12.6, {tip = "Self-modulation in radians"}],
	break_key = [0.0, 127.0, {integer = true}], db_oct = [-24.0, 24.0, {unit = " dB"}],
	dx7_coarse = [0.0, 31.0, {integer = true}], dx7_fine = [0.0, 99.0, {integer = true}], dx7_detune = [0.0, 14.0, {integer = true}],
	time_s = [0.0005, 20.0, {log = true, unit = " s"}], stage_level = [0.0, 1.0, {}],
	dx7_99 = [0.0, 99.0, {integer = true}], dx7_7 = [0.0, 7.0, {integer = true}], cz_127 = [0.0, 127.0, {integer = true}],
	poles = [1.0, 4.0, {tip = "The ladder's slope: 1 to 4 poles, fractional between"}],
	comb_fb = [-0.9999, 0.9999, {}], filter_feedback = [-1.0, 1.0, {tip = "The filter block's output back into its input, through tanh"}],
	mix_low = [0.0, 1.0, {}], mix_band = [0.0, 1.0, {}], mix_high = [0.0, 1.0, {}], shelf_db = [-24.0, 24.0, {unit = " dB"}],
	# The older settings without panels before, and the engine-expansion ones
	stack = [1.0, 16.0, {integer = true, tip = "Copies of this oscillator alone, spread across Stack spread (multiplies unison)"}],
	stack_cents = [0.0, 100.0, {unit = " c"}], phase = [0.0, 1.0, {tip = "Where each note starts, in cycles; unchecked: 0, or seeded random under unison or a stack"}],
	unison_pitch = [-24.0, 24.0, {unit = " st", tip = "Raises every other unison voice by this interval (12 an octave, 7 a fifth)"}],
	tempo_bpm = [20.0, 400.0, {unit = " bpm", tip = "The patch's tempo when the player sets none"}],
	arp_octaves = [1.0, 4.0, {integer = true}], arp_gate = [0.01, 1.0, {tip = "The share of each step a note sounds; 1 ties the steps"}],
	lfo_phase = [0.0, 1.0, {tip = "Where it starts each note, in cycles (free: where it was when playback started)"}],
	points = [2.0, 64.0, {integer = true, tip = "How many points the shape has (type up to 256)"}],
	comb_semis = [-24.0, 24.0, {unit = " st"}], comb_damp_hz = [200.0, 20000.0, {log = true, unit = " Hz", tip = "A low-pass in the loop: the highs die first"}],
	damp_track = [0.0, 1.0, {tip = "1: the damping follows the comb's pitch (the same tone up the keyboard)"}],
	sat_gain_db = [-24.0, 48.0, {unit = " dB", tip = "A soft clipper after the filter: its small-signal gain"}],
	sat_ceiling = [0.05, 4.0, {log = true, tip = "The level the clipper never passes"}],
	damping = [-0.5, 2.0, {tip = "The diode filter's damping in place of Q (1 / 2q); negative self-oscillates"}],
	pre_lp_hz = [20.0, 20000.0, {log = true, unit = " Hz", tip = "A one-pole low-pass before the filter"}],
	pre_hp_hz = [20.0, 5000.0, {log = true, unit = " Hz", tip = "A one-pole high-pass before the filter"}],
	vowel = [0.0, 1.0, {tip = "a, e, i, o, u at 0, 0.25, 0.5, 0.75, 1"}], formant_shift = [-24.0, 24.0, {unit = " st", tip = "Every formant up or down: a smaller or larger throat"}],
	formant_q = [0.25, 4.0, {log = true, tip = "Every formant's Q: sharper above 1, blurrier below"}],
	drift_cents = [0.0, 50.0, {unit = " c", tip = "How far each oscillator wanders, either way"}],
	drift_rate = [0.01, 20.0, {log = true, unit = " Hz", tip = "About how often it picks a new offset"}],
	osc_drift = [0.0, 2.0, {tip = "This oscillator's share of the patch's drift (0 holds it steady)"}],
	slop_cents = [0.0, 50.0, {unit = " c"}], slop_cutoff = [0.0, 2.0, {unit = " oct"}], slop_env = [0.0, 0.9, {tip = "Envelope times x 1 ± this"}],
	slop_level = [0.0, 6.0, {unit = " dB"}], key = [0.0, 127.0, {integer = true}], key_db = [-36.0, 24.0, {unit = " dB"}],
	track = [0.0, 1.0, {tip = "1 follows the key (a sample against its root, a cluster against C4); 0 the same on every key"}],
	start_s = [0.0, 5.0, {unit = " s", tip = "Seconds into the (trimmed) sound"}],
	partials_n = [1.0, 32.0, {integer = true, tip = "The harmonic series 1..N"}], rolloff = [0.0, 3.0, {tip = "Levels 1/n^rolloff (1 a saw, 2 triangle-ish)"}],
	partial_ratio = [0.1, 64.0, {log = true}], partial_level = [0.0, 1.5, {}], partial_decay = [0.001, 30.0, {log = true, unit = " s"}],
	mode_decay = [0.0, 30.0, {unit = " s", tip = "The fundamental's decay time constant (0: partials sustain)"}],
	mode_damping = [0.0, 3.0, {tip = "Higher partials decay faster: decay x ratio^-damping"}],
	stretch = [0.0, 0.01, {tip = "Inharmonicity B: a stiff string's stretched partials (piano 0.0001-0.001)"}],
	rise_s = [0.0, 2.0, {unit = " s", tip = "Every mode but the fundamental blooms this slowly after the strike"}],
	contact_ms = [0.0, 10.0, {unit = " ms", tip = "How long the beater stays on it: a longer, softer one takes off the top"}],
	contact_velocity = [0.0, 6.0, {unit = " oct", tip = "How much longer a soft hit stays"}],
	vary_db = [0.0, 12.0, {unit = " dB", tip = "How far each mode's level lands from its own, new at every hit"}],
	count = [1.0, 2048.0, {integer = true, log = true, tip = "Modes, spread over the bands (2048 a patch): a few hundred for a drum or a small bell, a thousand or more for a ringing cymbal"}],
	spread_db = [0.0, 18.0, {unit = " dB", tip = "How unequal the modes are: a cymbal's scatter by about 9 dB, a few strong tones over many weak ones"}],
	group_hz = [5.0, 1000.0, {log = true, unit = " Hz", tip = "How near each other the strong ones gather"}],
	decay_spread = [0.0, 1.5, {tip = "How differently they ring: a cymbal about 0.8"}],
	spacing = [0.0, 1.0, {tip = "0 evenly in Hz, as a plate's modes; 1 evenly in octaves"}],
	grain_delay = [0.0, 10.0, {unit = " s", tip = "The first grain this long after the note (two steady clouds taking turns)"}],
	blur = [0.0, 2.0, {tip = "0 rings as metal; 1 each mode wanders across its gap: noise of the bands' colour"}],
	reverse_s = [0.0, 8.0, {unit = " s", tip = "Backwards: each mode grows as fast as it would die, for this long, then stops"}],
	band_hz = [20.0, 20000.0, {log = true, unit = " Hz"}], band_db = [-60.0, 12.0, {unit = " dB", tip = "Level, an octave"}],
	band_decay = [0.001, 20.0, {log = true, unit = " s", tip = "Decay time constant"}], band_rise = [0.0, 3.0, {unit = " s", tip = "How slowly it blooms after the strike"}],
	hardness = [0.0, 1.0, {tip = "Lower takes the high modes down: a felt mallet against a hard one"}],
	# Effects
	depth_ms = [0.0, 20.0, {unit = " ms"}], delay_ms = [0.1, 50.0, {log = true, unit = " ms"}], voices = [1.0, 4.0, {integer = true}],
	mix = [0.0, 1.0, {}], feedback = [-0.95, 0.95, {}], stages = [1.0, 12.0, {integer = true}],
	center_hz = [50.0, 10000.0, {log = true, unit = " Hz"}], range_octaves = [0.0, 6.0, {}], depth = [0.0, 1.0, {}],
	low_db = [-18.0, 18.0, {unit = " dB"}], low_hz = [20.0, 1000.0, {log = true, unit = " Hz"}],
	mid_db = [-18.0, 18.0, {unit = " dB"}], mid_hz = [100.0, 10000.0, {log = true, unit = " Hz"}], mid_q = [0.1, 10.0, {log = true}],
	high_db = [-18.0, 18.0, {unit = " dB"}], high_hz = [1000.0, 18000.0, {log = true, unit = " Hz"}],
	threshold_db = [-60.0, 0.0, {unit = " dB"}], ratio = [1.0, 20.0, {log = true}],
	knee_db = [0.0, 24.0, {unit = " dB"}], makeup_db = [0.0, 24.0, {unit = " dB"}],
	drive_db = [0.0, 48.0, {unit = " dB"}], tone_hz = [500.0, 20000.0, {log = true, unit = " Hz"}],
	asymmetry = [-1.0, 1.0, {tip = "Even harmonics"}], output_db = [-24.0, 12.0, {unit = " dB"}],
}
## Effect attack and release need shorter ranges than envelopes.
const FX_RANGES := {attack_s = [0.0005, 0.5, {log = true, unit = " s"}], release_s = [0.005, 2.0, {log = true, unit = " s"}],
	ceiling_db = [-12.0, 0.0, {unit = " dB"}], predelay_ms = [0.0, 200.0, {unit = " ms"}],
	low_cut_hz = [0.0, 2000.0, {unit = " Hz", tip = "0: off"}], high_cut_hz = [0.0, 20000.0, {unit = " Hz", tip = "0: off"}],
	spread = [0.0, 2.0, {tip = "Left/right LFO offset, in quarter cycles"}],
	semitones = [-24.0, 24.0, {unit = " st"}], window_ms = [5.0, 200.0, {log = true, unit = " ms"}],
	freq_hz = [1.0, 16000.0, {log = true, unit = " Hz"}], jitter = [0.0, 1.0, {}], bits = [1.0, 16.0, {}],
	hold = [1.0, 32.0, {integer = true}], time_ms = [10.0, 2000.0, {log = true, unit = " ms"}],
	damp_hz = [200.0, 20000.0, {log = true, unit = " Hz"}], room = [0.0, 1.0, {}], damp = [0.0, 1.0, {}], width = [0.0, 1.0, {}],
	depth = [0.0, 2.0, {}], shift_hz = [-1000.0, 1000.0, {unit = " Hz"}], stereo = [0.0, 1.0, {tip = "1: the right channel shifts the other way"}],
	echo_ms = [0.0, 1000.0, {unit = " ms", tip = "The feedback's delay (0: a sample)"}],
	speed = [0.0, 1.0, {tip = "0 slow (chorale) .. 1 fast (tremolo)"}], horn_hz = [0.5, 15.0, {log = true, unit = " Hz"}],
	drum_hz = [0.5, 15.0, {log = true, unit = " Hz"}], accel_s = [0.01, 10.0, {log = true, unit = " s"}], drive = [0.0, 1.0, {}],
	crossover_hz = [100.0, 4000.0, {log = true, unit = " Hz"}], doppler = [0.0, 2.0, {}], tremolo = [0.0, 2.0, {}],
	resample_hz = [0.05, 100.0, {log = true, unit = " Hz", tip = "How often the stutter takes a new slice"}],
	softness = [0.0, 1.0, {tip = "0 hard edges .. 1 each repeat swells in and out"}],
	pitch = [-24.0, 24.0, {unit = " st", tip = "The repeats read faster (up) or slower (down)"}],
	bass_db = [-24.0, 24.0, {unit = " dB", tip = "A shelf at 200 Hz"}], treble_db = [-24.0, 24.0, {unit = " dB", tip = "A shelf at 4 kHz"}],
	balance = [-1.0, 1.0, {}], attack_ms = [0.1, 200.0, {log = true, unit = " ms"}], release_ms = [1.0, 3000.0, {log = true, unit = " ms"}],
	band1_db = [-12.0, 12.0, {unit = " dB"}], band2_db = [-12.0, 12.0, {unit = " dB"}], band3_db = [-12.0, 12.0, {unit = " dB"}], band4_db = [-12.0, 12.0, {unit = " dB"}], band5_db = [-12.0, 12.0, {unit = " dB"}], band6_db = [-12.0, 12.0, {unit = " dB"}], band7_db = [-12.0, 12.0, {unit = " dB"}], band8_db = [-12.0, 12.0, {unit = " dB"}], band9_db = [-12.0, 12.0, {unit = " dB"}], band10_db = [-12.0, 12.0, {unit = " dB"}], band11_db = [-12.0, 12.0, {unit = " dB"}],
	freq1_hz = [20.0, 20000.0, {log = true, unit = " Hz"}], freq2_hz = [20.0, 20000.0, {log = true, unit = " Hz"}],
	freq3_hz = [20.0, 20000.0, {log = true, unit = " Hz"}], q1 = [0.5, 100.0, {log = true}], q2 = [0.5, 100.0, {log = true}],
	q3 = [0.5, 100.0, {log = true}], gain1_db = [-48.0, 24.0, {unit = " dB"}], gain2_db = [-48.0, 24.0, {unit = " dB"}],
	gain3_db = [-48.0, 24.0, {unit = " dB"}], series = [0.0, 1.0, {integer = true, tip = "0 parallel, 1 series"}],
	curve = [0.0, 5.0, {integer = true, tip = "soft, hard, fold, sine, asym, digital"}], bias = [-1.0, 1.0, {}],
	pre_hp_hz = [0.0, 2000.0, {unit = " Hz", tip = "0: off"}], post_lp_hz = [0.0, 20000.0, {unit = " Hz", tip = "0: off"}],
	mid_db = [-48.0, 24.0, {unit = " dB"}], side_db = [-48.0, 24.0, {unit = " dB"}],
	side_hp_hz = [0.0, 2000.0, {unit = " Hz", tip = "0: off"}], mid_pan = [-1.0, 1.0, {}],
	slow_hz = [0.01, 10.0, {log = true, unit = " Hz"}], slow_depth = [0.0, 1.0, {}], fast_hz = [0.5, 20.0, {log = true, unit = " Hz"}],
	fast_depth = [0.0, 1.0, {}], center_ms = [2.0, 30.0, {log = true, unit = " ms"}],
	tune_hz = [20.0, 4000.0, {log = true, unit = " Hz"}], offset2 = [-24.0, 24.0, {unit = " st"}], offset3 = [-24.0, 24.0, {unit = " st"}],
	resonance = [-0.995, 0.995, {tip = "The combs' feedback; negative: odd harmonics, an octave down"}],
	noise = [0.0, 1.0, {tip = "Input swapped for noise that follows its envelope"}],
	hyst = [0.0, 1.0, {tip = "Hysteresis: rising and falling halves saturate differently"}], wow = [0.0, 1.0, {}], flutter = [0.0, 1.0, {}],
	bump_hz = [30.0, 250.0, {log = true, unit = " Hz"}], bump_db = [0.0, 12.0, {unit = " dB"}], hf_hz = [1000.0, 20000.0, {log = true, unit = " Hz"}],
	glide_ms = [0.0, 500.0, {unit = " ms"}], track_lp_hz = [100.0, 8000.0, {log = true, unit = " Hz"}],
	track_hp_hz = [10.0, 1000.0, {log = true, unit = " Hz"}],
	chirp = [0.0, 0.85, {tip = "How far the lows lag the highs in each echo (the drip)"}], length_ms = [10.0, 80.0, {log = true, unit = " ms"}],
	bass_hz = [40.0, 400.0, {log = true, unit = " Hz"}], boost_db = [0.0, 18.0, {unit = " dB"}], harmonics = [0.0, 1.0, {}],
	flip = [0.0, 1.0, {integer = true, tip = "0 crushes the positive side, 1 the negative"}],
	size_ms = [2.0, 250.0, {log = true, unit = " ms"}], regen = [0.0, 1.2, {tip = "Above 1 it keeps going on its own"}],
	wobble = [0.0, 1.0, {}], wobble_hz = [0.01, 10.0, {log = true, unit = " Hz"}],
	dry = [0.0, 2.0, {tip = "The dry gain, replacing what mix gives"}], wet = [0.0, 2.0, {tip = "The wet gain, replacing what mix gives"}],
	spread_ms = [-100.0, 100.0, {unit = " ms", tip = "The right side's repeats later by this much (the left's when negative)"}]}
## Ranges for one effect type's keys where a key means something else elsewhere (taken first).
const FX_TYPE_RANGES := {"granular": {
	pitch = [-48.0, 48.0, {unit = " st", tip = "The grains' pitch"}],
	density = [0.0, 1.0, {tip = "Below 0.5 evenly spaced grains, above at random; more the further from the middle (none at 0.5)"}],
	size = [0.0, 1.0, {tip = "Grain length: 32 .. 512 ms"}],
	position = [0.0, 1.0, {tip = "How far back in the 1 s buffer grains start"}],
	texture = [0.0, 1.0, {tip = "The grain window: 0 square, 0.375 a triangle, 0.75 smooth (Hann); above 0.75 the diffuser smears"}],
	recycle = [0.0, 1.0, {tip = "Feedback of the output into the buffer"}],
	pan_spread = [0.0, 1.0, {tip = "Each grain placed at random across this much of the field"}],
	reverb = [0.0, 1.0, {}],
	freeze = [0.0, 1.0, {integer = true, tip = "1 holds the buffer: the grains play what is in it"}]},
	"airwindows": {algo = [0.0, 9.0, {integer = true, tip = "density, console7channel, console7buss, console7, purestdrive, tube, capacitor, totape6, air, galactic"}],
		a = [0.0, 1.0, {tip = "The plugin's first parameter (docs/synth.md, Effects); unset: its default"}],
		b = [0.0, 1.0, {tip = "The second parameter"}], c = [0.0, 1.0, {tip = "The third parameter"}],
		d = [0.0, 1.0, {tip = "The fourth parameter"}], e = [0.0, 1.0, {tip = "The fifth parameter"}],
		f = [0.0, 1.0, {tip = "The sixth parameter"}]}}
## How far a matrix row can push each destination (the amount slider's range).
const MOD_RANGES := {"pitch": 24.0, "cutoff": 8.0, "q": 4.0, "amp": 1.0, "pan": 1.0, "lfo1.rate": 6.0, "lfo2.rate": 6.0,
	"cutoff2": 8.0, "q2": 4.0, "env1.time": 4.0, "feedback": 1.0, "env1.attack": 4.0,
	"comb.feedback": 0.9999, "comb.pitch": 24.0, "comb.damp": 4.0, "vowel": 1.0, "vowel2": 1.0, "osc.pitch": 24.0, "osc.level": 1.0, "osc.fm": 10.0, "osc.width": 0.5, "osc.position": 1.0}
const NICE := {crossover_hz = "Crossover", fm_index = "FM depth", fm_from = "FM from", sync_to = "Sync to", ring_from = "Ring from", cutoff_hz = "Cutoff",
	q = "Q", attack_s = "Attack", decay_s = "Decay", release_s = "Release", rate_hz = "Rate", delay_s = "Delay",
	detune_cents = "Detune", glide_s = "Glide", bend_range = "Bend range", velocity_sens = "Velocity", gain_db = "Gain",
	unison_level = "Side voices", velocity_curve = "Vel. curve",
	slope_db = "Slope", depth_ms = "Depth", delay_ms = "Delay", range_octaves = "Range", center_hz = "Centre",
	low_db = "Low", low_hz = "Low freq", mid_db = "Mid", mid_hz = "Mid freq", mid_q = "Mid Q", high_db = "High",
	high_hz = "High freq", threshold_db = "Threshold", knee_db = "Knee", makeup_db = "Make-up", drive_db = "Drive",
	tone_hz = "Tone", output_db = "Output", window_ms = "Window", freq_hz = "Frequency", time_ms = "Time",
	damp_hz = "Damping"}

## The patch being edited.
var patch: AKPatch
## An UndoRedo or EditorUndoRedoManager (the Sound Lab passes the editor's);
## null makes edits immediate (not undoable). A local UndoRedo by default.
var undo: Object
## Panels flow into columns this wide.
var panel_width := 300.0

var _flow: HFlowContainer
var _quiet := false          # a slider edit in progress: don't rebuild under it
var _rebuild_queued := false
var _own_undo: UndoRedo      # the local history, until the editor's replaces it
var _show_ops := {}          # oscillator index -> operator fields shown though none are set


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_flow = HFlowContainer.new()
	_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_flow)
	_own_undo = UndoRedo.new()
	undo = _own_undo


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _own_undo:
		_own_undo.free()


## Edit `p` (or nothing with null).
func edit(p: AKPatch) -> void:
	if patch and patch.changed.is_connected(_on_patch_changed):
		patch.changed.disconnect(_on_patch_changed)
	patch = p
	if patch:
		patch.changed.connect(_on_patch_changed)
	rebuild()


# ------------------------------------------------------------------ reading

## The value at `path` ("filter.cutoff_hz", "oscillators.2.shape",
## "mods.0.amount", "unison"), with the defaults filled in.
func get_param(path: String) -> Variant:
	if patch == null:
		return null
	var parts := path.split(".")
	var v: Variant = patch.get(parts[0])
	for i in range(1, parts.size()):
		if v is Array:
			var idx := parts[i].to_int()
			if idx < 0 or idx >= v.size():
				return null
			v = v[idx]
		elif v is Dictionary:
			v = v.get(parts[i], _default_for(parts, i))
		else:
			return null
	return v


func _default_for(parts: PackedStringArray, i: int) -> Variant:
	var key := parts[i]
	match parts[0]:
		"oscillators":
			if i == 2:
				if key in ["material", "decay_s", "damping", "partials"]:
					var o: Dictionary = patch.oscillators[parts[1].to_int()]
					var modal := String(o.get("shape", "")) == "modal"
					var mat: Dictionary = AKPatch.MATERIALS.get(String(o.get("material", "wood" if modal else "")), {})
					match key:
						"material":
							return "wood" if modal else ""
						"partials":
							return 8
						_:
							return float(mat.get(key, 0.0))
				return OSC_DEFAULTS.get(key, OP_DEFAULTS.get(key))
			return {from = 1, index = 0.0, break_key = 60, left_db_oct = 0.0, right_db_oct = 0.0, left_curve = "lin",
				right_curve = "lin", mode = 0, coarse = 1, fine = 0, detune = 7}.get(key)
		"filter", "filter2":
			if key == "damping":
				return 0.5 / maxf(0.05, float(get_param(parts[0] + ".q")))
			return FILTER_DEFAULTS.get(key, FILTER_EXTRA_DEFAULTS.get(key))
		"arp", "comb", "pre_filter", "drift", "slop":
			return (DICT_DEFAULTS[parts[0]] as Dictionary).get(key)
		"amp_env", "env2", "env3", "envelopes":
			if key == "trigger":
				return ""
			var root: Variant = patch.get(parts[0])
			var e: Variant = root[parts[1].to_int()] if (root is Array and parts.size() > 2) else root
			if e is Dictionary:
				match env_mode(e):
					"dx7":
						return DX7_ENV_DEFAULTS.get(key)
					"cz":
						return CZ_ENV_DEFAULTS.get(key)
					"stages":
						return {curve = "linear", level = 0.0, time_s = 0.0, sustain = -1}.get(key)
			return ENV_DEFAULTS.get(key)
		"lfo1", "lfo2", "lfos":
			return LFO_DEFAULTS.get(key)
		"effects":
			var e: Dictionary = patch.effects[parts[1].to_int()]
			var t := String(e.get("type", ""))
			match key:
				"dry", "wet":
					return fx_gain(e, key)
				"time_sync", "rate_sync", "resample_sync":
					return ""
				"spread_ms":
					return 0.0
				"mode":
					if t == "delay":
						return "stereo"
			return AKStreamFx.DEFAULTS.get(t, {}).get(key)
	return null


# ------------------------------------------------------------------ editing

## Set the value at `path` as one undoable edit. Edits with the same label (the path, unless
## `label` says otherwise) in a row merge into one step, as a slider drag does.
func set_param(path: String, value: Variant, label := "") -> void:
	if patch == null:
		return
	var parts := path.split(".")
	var prop := parts[0]
	if label == "":
		label = path
	if parts.size() == 1:
		_commit(prop, value, label)
		return
	var root: Variant = _copy(patch.get(prop))
	var node: Variant = root
	for i in range(1, parts.size() - 1):
		node = node[parts[i].to_int()] if node is Array else node[parts[i]]
	var last := parts[parts.size() - 1]
	if node is Array:
		node[last.to_int()] = value
	else:
		node[StringName(last)] = value   # keys as the .tres files write them (&"cutoff_hz")
	_commit(prop, root, label)


## Remove the key at `path` (back to the engine's default) as one undoable edit.
func erase_param(path: String) -> void:
	if patch == null or not has_param(path):
		return
	var parts := path.split(".")
	var root: Variant = _copy(patch.get(parts[0]))
	var node: Variant = root
	for i in range(1, parts.size() - 1):
		node = node[parts[i].to_int()] if node is Array else node[parts[i]]
	var last := parts[parts.size() - 1]
	if node is Dictionary:
		node.erase(StringName(last))
		node.erase(last)
	_commit(parts[0], root, path)


## True when `path` is set in the patch (not filled in from a default).
func has_param(path: String) -> bool:
	if patch == null:
		return false
	var parts := path.split(".")
	var v: Variant = patch.get(parts[0])
	for i in range(1, parts.size()):
		if v is Array:
			var idx := parts[i].to_int()
			if idx < 0 or idx >= v.size():
				return false
			v = v[idx]
		elif v is Dictionary:
			if not v.has(parts[i]) and not v.has(StringName(parts[i])):
				return false
			v = v.get(parts[i], v.get(StringName(parts[i])))
		else:
			return false
	return true


## An effect's dry or wet gain as the engine takes it: its own `dry`/`wet`, else what `mix` gives
## (a crossfade; for delay, reverb and spring the dry kept at 1).
static func fx_gain(e: Dictionary, which: String) -> float:
	if e.has(which):
		return float(e[which])
	var mix := float(e.get("mix", AKStreamFx.DEFAULTS.get(String(e.get("type", "")), {}).get("mix", 1.0)))
	if which == "wet":
		return mix
	return 1.0 if String(e.get("type", "")) in ["delay", "reverb", "spring"] else 1.0 - mix


## Add an oscillator (up to four): a copy of the last one, an octave down by
## default when there is one, else a saw.
func add_oscillator(o := {}) -> void:
	if patch == null or patch.oscillators.size() >= AKPatch.MAX_OSC:
		return
	var a: Array[Dictionary] = _copy(patch.oscillators)
	a.append(o if not o.is_empty() else {shape = "saw", level = 0.5})
	_commit("oscillators", a, "Add oscillator")


## Remove oscillator `i` (0-based). FM, sync, ring, excite and phase links to it are cleared
## and links to later oscillators renumbered; matrix rows aimed at it go.
func remove_oscillator(i: int) -> void:
	if patch == null or i < 0 or i >= patch.oscillators.size() or patch.oscillators.size() <= 1:
		return
	var a: Array[Dictionary] = _copy(patch.oscillators)
	a.remove_at(i)
	var gone := i + 1
	for o in a:
		for k in ["fm_from", "sync_to", "ring_from", "excite_from", "phase_with"]:
			var n := int(o.get(k, 0))
			if n == gone:
				o.erase(k)
				if k == "fm_from":
					o.erase("fm_index")
			elif n > gone:
				o[k] = n - 1
	var m: Array[Dictionary] = []
	for row in patch.mods:
		var d := String(row.get("dest", ""))
		var r: Dictionary = row.duplicate()
		if d.begins_with("osc") and d.find(".") > 3:
			var n := d.substr(3, d.find(".") - 3).to_int()
			if n == gone:
				continue
			if n > gone:
				r.dest = "osc%d%s" % [n - 1, d.substr(d.find("."))]
		m.append(r)
	_commit_many({oscillators = a, mods = m}, "Remove oscillator")


func add_mod(source := "lfo1", dest := "pitch", amount := 0.0) -> void:
	if patch == null or patch.mods.size() >= AKPatch.MAX_MODS:
		return
	var m: Array[Dictionary] = _copy(patch.mods)
	m.append({source = source, dest = dest, amount = amount})
	_commit("mods", m, "Add modulation")


## Add an LFO (lfo3 .. lfo8), a sine at 1 Hz unless `l` says otherwise.
func add_lfo(l := {}) -> void:
	if patch == null or patch.lfos.size() >= AKPatch.MAX_LFO - 2:
		return
	var a: Array[Dictionary] = _copy(patch.lfos)
	a.append(l if not l.is_empty() else {shape = "sine", rate_hz = 1.0})
	_commit("lfos", a, "Add LFO")


## Remove extra LFO `i` (0-based in `lfos`: lfo3 is 0). Matrix rows reading it or
## bending its rate go; rows on later LFOs are renumbered.
func remove_lfo(i: int) -> void:
	if patch == null or i < 0 or i >= patch.lfos.size():
		return
	var a: Array[Dictionary] = _copy(patch.lfos)
	a.remove_at(i)
	var gone := i + 3
	var renum := func(name: String) -> String:
		if not name.begins_with("lfo"):
			return name
		var dot := name.find(".")
		var n := (name.substr(3) if dot < 0 else name.substr(3, dot - 3)).to_int()
		if n == gone:
			return ""
		if n > gone:
			return "lfo%d%s" % [n - 1, "" if dot < 0 else name.substr(dot)]
		return name
	var m: Array[Dictionary] = []
	for row in patch.mods:
		var r: Dictionary = row.duplicate()
		var s: String = renum.call(String(row.get("source", "")))
		var d: String = renum.call(String(row.get("dest", "")))
		if s == "" or d == "":
			continue
		r.source = s
		r.dest = d
		m.append(r)
	_commit_many({lfos = a, mods = m}, "Remove LFO")


func remove_mod(i: int) -> void:
	if patch == null or i < 0 or i >= patch.mods.size():
		return
	var m: Array[Dictionary] = _copy(patch.mods)
	m.remove_at(i)
	_commit("mods", m, "Remove modulation")


## Append an effect of `type` (any of AKStreamFx.DEFAULTS) with its default settings.
func add_effect(type: String) -> void:
	if patch == null or not AKStreamFx.DEFAULTS.has(type):
		return
	var e: Array[Dictionary] = _copy(patch.effects)
	var spec := {type = type}
	spec.merge(AKStreamFx.DEFAULTS[type])
	e.append(spec)
	_commit("effects", e, "Add %s" % type)


func remove_effect(i: int) -> void:
	if patch == null or i < 0 or i >= patch.effects.size():
		return
	var e: Array[Dictionary] = _copy(patch.effects)
	e.remove_at(i)
	_commit("effects", e, "Remove effect")


## Move effect `i` earlier (-1) or later (+1) in the chain.
func move_effect(i: int, by: int) -> void:
	var j := i + by
	if patch == null or i < 0 or j < 0 or i >= patch.effects.size() or j >= patch.effects.size():
		return
	var e: Array[Dictionary] = _copy(patch.effects)
	var t := e[i]
	e[i] = e[j]
	e[j] = t
	_commit("effects", e, "Move effect")


func _copy(v: Variant) -> Variant:
	return v.duplicate(true) if (v is Array or v is Dictionary) else v


func _commit(prop: String, value: Variant, label: String) -> void:
	_commit_many({prop: value}, label)


func _commit_many(props: Dictionary, label: String) -> void:
	var action := "Patch: " + label
	if undo == null:
		for k in props:
			patch.set(k, props[k])
		patch.emit_changed()
	elif undo is UndoRedo:
		undo.create_action(action, UndoRedo.MERGE_ENDS)
		for k in props:
			undo.add_do_property(patch, k, props[k])
			undo.add_undo_property(patch, k, _copy(patch.get(k)))
		undo.add_do_method(patch.emit_changed)
		undo.add_undo_method(patch.emit_changed)
		undo.commit_action()
	else:
		undo.call(&"create_action", action, UndoRedo.MERGE_ENDS, patch)
		for k in props:
			undo.call(&"add_do_property", patch, k, props[k])
			undo.call(&"add_undo_property", patch, k, _copy(patch.get(k)))
		undo.call(&"add_do_method", patch, &"emit_changed")
		undo.call(&"add_undo_method", patch, &"emit_changed")
		undo.call(&"commit_action")
	edited.emit(label)


## Undo / redo the last patch edit (the local history outside the editor).
func undo_last() -> void:
	if undo is UndoRedo:
		undo.undo()


func redo_last() -> void:
	if undo is UndoRedo:
		undo.redo()


# ------------------------------------------------------------------ building

func _on_patch_changed() -> void:
	if _quiet or _rebuild_queued:
		return
	_rebuild_queued = true
	rebuild.call_deferred()


## Rebuild every panel from the patch.
func rebuild() -> void:
	_rebuild_queued = false
	for c in _flow.get_children():
		_flow.remove_child(c)
		c.queue_free()
	if patch == null:
		var l := Label.new()
		l.text = "Pick a patch, or New for a blank one."
		_flow.add_child(l)
		return
	for i in patch.oscillators.size():
		_osc_panel(i)
	if patch.oscillators.size() < AKPatch.MAX_OSC:
		var b := Button.new()
		b.text = "+ Oscillator"
		b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(func() -> void: add_oscillator())
		_flow.add_child(b)
	_voice_panel()
	_tempo_panel()
	_analogue_panel()
	_filter_panel()
	_filter2_panel()
	_comb_panel()
	_env_panel("amp_env", "Amp envelope (env1)")
	_env_panel("env2", "Envelope 2")
	_env_panel("env3", "Envelope 3")
	for i in patch.envelopes.size():
		_env_panel("envelopes.%d" % i, "Envelope %d" % (i + 4), i)
	if env_count() < AKPatch.MAX_ENV:
		var eb := Button.new()
		eb.text = "+ Envelope"
		eb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		eb.pressed.connect(func() -> void: add_envelope())
		_flow.add_child(eb)
	_lfo_panel("lfo1", "LFO 1")
	_lfo_panel("lfo2", "LFO 2")
	for i in patch.lfos.size():
		var box := _lfo_panel("lfos.%d" % i, "LFO %d" % (i + 3))
		_head_button(box, "x", "Remove this LFO (and matrix rows using it)", func() -> void: remove_lfo(i))
	if patch.lfos.size() < AKPatch.MAX_LFO - 2:
		var lb := Button.new()
		lb.text = "+ LFO"
		lb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		lb.pressed.connect(func() -> void: add_lfo())
		_flow.add_child(lb)
	_macros_panel()
	_matrix_panel()
	_effects_panel()


func _panel(title: String, wide := false) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size.x = panel_width * (2.0 if wide else 1.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.14, 0.17, 0.9)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(6)
	pc.add_theme_stylebox_override(&"panel", sb)
	_flow.add_child(pc)
	var box := VBoxContainer.new()
	pc.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var l := Label.new()
	l.text = title
	l.modulate = Color(1.0, 0.81, 0.23)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	box.set_meta(&"head", head)
	return box


## A slider bound to `path`; `key` picks the range.
func _slider(box: Control, path: String, key: String, ranges := RANGES, label := "") -> AKParamSlider:
	var r: Array = ranges.get(key, RANGES.get(key, [0.0, 1.0, {}]))
	var v: Variant = get_param(path)
	var s := AKParamSlider.make(label if label != "" else String(NICE.get(key, key.capitalize())), r[0], r[1],
		float(v if v != null else r[0]), r[2])
	s.name = path.replace(".", "_")
	s.set_meta(&"path", path)
	s.changed.connect(func(x: float) -> void:
		_quiet = true
		set_param(path, int(x) if s.integer else x)
		_quiet = false)
	box.add_child(s)
	return s


## A menu bound to `path`, choosing among `items` (the stored values) shown as `labels`.
func _menu(box: Control, path: String, text: String, items: Array, labels := []) -> OptionButton:
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 100
	row.add_child(l)
	var ob := OptionButton.new()
	ob.name = path.replace(".", "_")
	ob.set_meta(&"path", path)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cur: Variant = get_param(path)
	for i in items.size():
		ob.add_item(String(labels[i]) if i < labels.size() else str(items[i]))
		if _same(items[i], cur):
			ob.select(i)
	ob.item_selected.connect(func(i: int) -> void: set_param(path, items[i]))
	row.add_child(ob)
	return ob


## A menu whose first item stands for "unset": picking it erases the key instead of writing it.
func _menu_unset(box: Control, path: String, text: String, items: Array, labels := []) -> OptionButton:
	var ob := _menu(box, path, text, items, labels)
	for c in ob.item_selected.get_connections():
		ob.item_selected.disconnect(c.callable)
	ob.item_selected.connect(func(i: int) -> void:
		if i == 0:
			erase_param(path)
		else:
			set_param(path, items[i]))
	return ob


## A checkbox bound to the boolean at `path`.
func _check(box: Control, path: String, text: String, tip := "") -> CheckBox:
	var cb := CheckBox.new()
	cb.text = text
	cb.tooltip_text = tip
	cb.name = path.replace(".", "_")
	cb.set_meta(&"path", path)
	cb.button_pressed = bool(get_param(path))
	cb.toggled.connect(func(on: bool) -> void: set_param(path, on))
	box.add_child(cb)
	return cb


## A slider for a key that is off when unset: a checkbox (bound as `path#on`) beside it erases the
## key when cleared and writes the slider's value when ticked; moving the slider sets it too.
## Unset, the slider shows `on_value` (what ticking writes), dimmed.
func _opt_slider(box: Control, path: String, key: String, on_value: float, ranges := RANGES, label := "") -> AKParamSlider:
	var row := HBoxContainer.new()
	box.add_child(row)
	var cb := CheckBox.new()
	cb.name = path.replace(".", "_") + "_on"
	cb.set_meta(&"path", path + "#on")
	cb.tooltip_text = "Unticked: off (unset in the patch)"
	var on := has_param(path)
	cb.button_pressed = on
	row.add_child(cb)
	var s := _slider(row, path, key, ranges, label)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not on:
		s.set_value(on_value)
		s.modulate.a = 0.55
	cb.toggled.connect(func(t: bool) -> void:
		if t:
			set_param(path, int(s.get_value()) if s.integer else s.get_value())
		else:
			erase_param(path))
	return s


## A dimmed caption inside a panel.
func _caption(box: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.6)
	box.add_child(l)


func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	return str(a) == str(b)


func _head_button(box: VBoxContainer, text: String, tip: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.flat = true
	b.pressed.connect(f)
	(box.get_meta(&"head") as HBoxContainer).add_child(b)
	return b


func _osc_panel(i: int) -> void:
	var p := "oscillators.%d." % i
	var box := _panel("Oscillator %d" % (i + 1))
	if patch.oscillators.size() > 1:
		_head_button(box, "x", "Remove this oscillator", func() -> void: remove_oscillator(i))
	var shape := String(get_param(p + "shape"))
	var o: Dictionary = patch.oscillators[i]
	var has_ops := OP_KEYS.any(func(k: String) -> bool: return o.has(k))
	if not has_ops:
		_head_button(box, "Op", "Operator fields: an FM list, ratio, fixed frequency, its own envelopes, key scaling",
			func() -> void:
				_show_ops[i] = not bool(_show_ops.get(i, false))
				rebuild())
	_menu(box, p + "shape", "Shape", AKPatch.SHAPES)
	if shape == "noise":
		_menu(box, p + "color", "Color", AKPatch.NOISE_COLORS, ["white", "pink (-3 dB/oct)", "red (-6 dB/oct)"])
	if shape == "sample":
		_sample_row(box, i)
		_slider(box, p + "track", "track", RANGES, "Key track")
		_slider(box, p + "start_s", "start_s", RANGES, "Start")
	if shape == "partials" or shape == "modal":
		_partials_section(box, i, shape == "modal")
	if shape == "cluster":
		_cluster_section(box, i)
	if shape == "table":
		var tables: Array = AKWavetables.BUILTIN.duplicate()
		var cur: Variant = get_param(p + "table")
		if not (cur is String) or not tables.has(cur):
			tables.append(cur)
		var labels := tables.map(func(t: Variant) -> String: return t if t is String else "(custom)")
		_menu(box, p + "table", "Table", tables, labels)
	if shape == "pd":
		_menu(box, p + "pd_wave", "Wave", AKPatch.PD_WAVES)
		var w2: Array = [""]
		w2.append_array(AKPatch.PD_WAVES)
		var w2_labels: Array = ["(none)"]
		w2_labels.append_array(AKPatch.PD_WAVES)
		_menu(box, p + "pd_wave2", "Second wave", w2, w2_labels)
		_menu(box, p + "pd_window", "Window", AKPatch.PD_WINDOWS)
		_slider(box, p + "pd_amount", "pd_amount")
		_menu(box, p + "pd_noise", "Noise mod", [false, true], ["off", "on"])
	if shape == "grains":
		_menu(box, p + "source", "Source", AKPatch.GRAIN_SOURCES.keys())
		_menu(box, p + "envelope", "Grain window", AKPatch.GRAIN_ENVS)
		_slider(box, p + "density", "density")
		_slider(box, p + "grain_ms", "grain_ms")
		_slider(box, p + "jitter", "jitter")
		_slider(box, p + "spray", "spray")
		_slider(box, p + "delay_s", "grain_delay", RANGES, "Starts after")
		_slider(box, p + "pan_spread", "pan_spread")
		if String(get_param(p + "source")) == "sample":
			_sample_row(box, i)
			_slider(box, p + "track", "track", RANGES, "Key track")
			_slider(box, p + "position", "position")
			_slider(box, p + "position_jitter", "position_jitter")
	_slider(box, p + "level", "level")
	_slider(box, p + "semitones", "semitones")
	_slider(box, p + "cents", "cents")
	_slider(box, p + "pan", "pan")
	if patch.filter2.is_empty():
		_menu(box, p + "filtered", "Filter", [true, false], ["through it", "around it"])
	else:
		_menu(box, p + "filter", "Filter", ["", "1", "2", "both", "none"],
			["default (%s)" % ("both" if patch.filter_routing == "parallel" else "1, then 2"), "filter 1", "filter 2 only", "both", "none"])
	if shape == "pulse":
		_slider(box, p + "width", "width")
	if shape == "morph" or shape == "table":
		_slider(box, p + "position", "position")
	if shape in ["sine", "triangle", "saw", "square", "pulse", "morph", "table", "pd"]:
		_slider(box, p + "stack", "stack", RANGES, "Stack")
		if int(get_param(p + "stack")) > 1:
			_slider(box, p + "stack_cents", "stack_cents", RANGES, "Stack width")
		_opt_slider(box, p + "phase", "phase", 0.0, RANGES, "Start phase")
		_menu(box, p + "free", "Runs", [false, true], ["from each note's start", "free (random phase)"])
	if not patch.drift.is_empty():
		_slider(box, p + "drift", "osc_drift", RANGES, "Drift share")
	var others := [0]
	var names := ["none"]
	for j in patch.oscillators.size():
		if j != i:
			others.append(j + 1)
			names.append("osc %d" % (j + 1))
	if patch.oscillators.size() > 1 or int(get_param(p + "fm_from")) != 0:
		var fm_items := others.duplicate()
		var fm_names := names.duplicate()
		fm_items.append(i + 1)
		fm_names.append("itself (feedback)")
		_menu(box, p + "fm_from", "FM from", fm_items, fm_names)
		if int(get_param(p + "fm_from")) != 0:
			_slider(box, p + "fm_index", "fm_index")
		if (int(get_param(p + "fm_from")) != 0 or o.has("fm")) and shape != "pd":
			_menu(box, p + "fm_mode", "FM mode", AKPatch.FM_MODES, ["phase (radians)", "pitch (semitones)", "linear (Hz, through zero)"])
		_menu(box, p + "sync_to", "Sync to", others, names)
		_menu(box, p + "ring_from", "Ring from", others, names)
	if has_ops or bool(_show_ops.get(i, false)):
		_op_section(box, i)


## An oscillator's operator fields (phase 2 and 4): its own envelopes, frequency, FM list,
## feedback, velocity and key scaling, and a DX7 operator's raw frequency.
func _op_section(box: VBoxContainer, i: int) -> void:
	var p := "oscillators.%d." % i
	var o: Dictionary = patch.oscillators[i]
	var sep := Label.new()
	sep.text = "Operator"
	sep.modulate = Color(1, 1, 1, 0.6)
	box.add_child(sep)
	var env_items := [0]
	var env_names := ["none"]
	for k in env_count():
		env_items.append(k + 1)
		env_names.append("env%d%s" % [k + 1, " (amp)" if k == 0 else ""])
	_menu(box, p + "level_env", "Level env", env_items, env_names)
	_menu(box, p + "shape_env", "Shape env", env_items, env_names).tooltip_text = "Added to pd amount or position"
	_menu(box, p + "pitch_env", "Pitch env", env_items, env_names).tooltip_text = "Added to the pitch, in semitones"
	_slider(box, p + "ratio", "op_ratio", RANGES, "Ratio")
	_slider(box, p + "fixed_hz", "fixed_hz")
	_slider(box, p + "feedback", "op_feedback", RANGES, "Feedback")
	_slider(box, p + "velocity_sens", "velocity_sens")
	var fm: Array = o.get("fm", [])
	var srcs := []
	var src_names := []
	for j in patch.oscillators.size():
		srcs.append(j + 1)
		src_names.append("osc %d%s" % [j + 1, " (self)" if j == i else ""])
	for m in fm.size():
		var row := HBoxContainer.new()
		box.add_child(row)
		_menu(row, p + "fm.%d.from" % m, "FM %d from" % (m + 1), srcs, src_names)
		var s := _slider(row, p + "fm.%d.index" % m, "fm_index", RANGES, "index")
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var x := Button.new()
		x.text = "x"
		x.flat = true
		x.tooltip_text = "Remove this modulator"
		var mm := m
		x.pressed.connect(func() -> void:
			var a: Array = (patch.oscillators[i].get("fm", []) as Array).duplicate(true)
			a.remove_at(mm)
			set_param(p + "fm", a))
		row.add_child(x)
	var add := Button.new()
	add.text = "+ FM modulator"
	add.pressed.connect(func() -> void:
		var a: Array = (patch.oscillators[i].get("fm", []) as Array).duplicate(true)
		a.append({from = (i + 2) if i + 1 < patch.oscillators.size() else 1, index = 1.0})
		set_param(p + "fm", a))
	box.add_child(add)
	if o.get("key_scaling") is Dictionary:
		_slider(box, p + "key_scaling.break_key", "break_key")
		_slider(box, p + "key_scaling.left_db_oct", "db_oct", RANGES, "Left dB/oct")
		_slider(box, p + "key_scaling.right_db_oct", "db_oct", RANGES, "Right dB/oct")
		_menu(box, p + "key_scaling.left_curve", "Left curve", ["lin", "exp"])
		_menu(box, p + "key_scaling.right_curve", "Right curve", ["lin", "exp"])
	else:
		var ks := Button.new()
		ks.text = "+ Key scaling"
		ks.pressed.connect(func() -> void: set_param(p + "key_scaling", {break_key = 60, left_db_oct = 0.0, right_db_oct = 0.0}))
		box.add_child(ks)
	if o.get("dx7_freq") is Dictionary:
		_menu(box, p + "dx7_freq.mode", "DX7 mode", [0, 1], ["ratio", "fixed"])
		for k in ["coarse", "fine", "detune"]:
			_slider(box, p + "dx7_freq." + k, "dx7_" + k, RANGES, "DX7 " + k)


## A sample oscillator's (or a sample-sourced grains oscillator's) sound: its name and **Pick…**,
## which opens the sound browser (the kit-made library and the project's sounds) or a file dialog.
func _sample_row(box: VBoxContainer, i: int) -> void:
	var path := "oscillators.%d.sample" % i
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := Label.new()
	l.text = "Sound"
	l.custom_minimum_size.x = 100
	row.add_child(l)
	var v: Variant = get_param(path)
	var shown := Label.new()
	shown.text = sample_label(v)
	shown.tooltip_text = v if v is String else shown.text
	shown.clip_text = true
	shown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(shown)
	var b := Button.new()
	b.text = "Pick…"
	b.name = path.replace(".", "_")
	b.set_meta(&"path", path)
	b.tooltip_text = "A sound from the library or the project, or any .wav, .aif, .ogg, AKSample or AKRecipe file"
	b.pressed.connect(func() -> void: _open_sample_picker(i))
	row.add_child(b)


## How a sample oscillator's `sample` reads in its panel.
static func sample_label(v: Variant) -> String:
	if v is String and v != "":
		return (v as String).get_file()
	if v is Resource and (v as Resource).resource_path != "":
		return (v as Resource).resource_path.get_file()
	if v is AKRecipe:
		return "(recipe)"
	if v is AKSample:
		return "(sample)"
	return "(none)"


## Give oscillator `i` the sound at `path` (a library or project sound, a file, a .tres).
func pick_sample(i: int, path: String) -> void:
	if path != "":
		set_param("oscillators.%d.sample" % i, path)


func _open_sample_picker(i: int) -> void:
	var dlg := AcceptDialog.new()
	dlg.title = "Sound for oscillator %d" % (i + 1)
	dlg.ok_button_text = "Use"
	var vb := VBoxContainer.new()
	dlg.add_child(vb)
	var br := AKSoundBrowser.new()
	br.audition_on_click = false
	br.custom_minimum_size = AKUiScale.px(420, 360)
	vb.add_child(br)
	var other := Button.new()
	other.text = "Other file… (.wav, .aif, .ogg, or an AKSample or AKRecipe .tres)"
	vb.add_child(other)
	br.sound_activated.connect(func(path: String) -> void:
		pick_sample(i, path)
		dlg.hide())
	dlg.confirmed.connect(func() -> void: pick_sample(i, br.selected()))
	other.pressed.connect(func() -> void:
		dlg.hide()
		_open_sample_file(i))
	dlg.visibility_changed.connect(func() -> void:
		if not dlg.visible:
			dlg.queue_free())
	add_child(dlg)
	dlg.popup_centered()


func _open_sample_file(i: int) -> void:
	var fd := FileDialog.new()
	fd.access = FileDialog.ACCESS_RESOURCES
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.filters = PackedStringArray(["*.wav, *.aif, *.aiff, *.ogg ; Audio files", "*.tres, *.res ; AKSample or AKRecipe"])
	fd.title = "Sound for oscillator %d" % (i + 1)
	fd.file_selected.connect(func(path: String) -> void: pick_sample(i, path))
	fd.visibility_changed.connect(func() -> void:
		if not fd.visible:
			fd.queue_free())
	add_child(fd)
	fd.popup_centered_ratio(0.6)


## A partials or modal oscillator's bank: the material and what excites it (modal), the partials as
## a count or a list (ratio, level, decay each), and the decay, damping, stretch and hardness.
func _partials_section(box: VBoxContainer, i: int, modal: bool) -> void:
	var p := "oscillators.%d." % i
	var o: Dictionary = patch.oscillators[i]
	if modal:
		_menu(box, p + "material", "Material", AKPatch.MATERIALS.keys())
		var ex := [0]
		var ex_names := ["none (struck)"]
		for j in patch.oscillators.size():
			if j != i:
				ex.append(j + 1)
				ex_names.append("osc %d" % (j + 1))
		_menu(box, p + "excite_from", "Excite from", ex, ex_names).tooltip_text = "Resonate another oscillator (a noise burst, often at level 0) instead of striking at note-on"
	var key := partials_key(o)
	var pv: Variant = o.get(key, null)
	if pv is Array:
		var list: Array = pv
		for k in list.size():
			var e: Variant = list[k]
			var ratio := float(e.get("ratio", 1.0)) if e is Dictionary else float(e)
			var level := float(e.get("level", 1.0)) if e is Dictionary else 1.0
			var row := HBoxContainer.new()
			box.add_child(row)
			var vals := {ratio = ratio, level = level, decay_s = _partial_decay(i, e, ratio)}
			var labels := {ratio = "%d ratio" % (k + 1), level = "lvl", decay_s = "dec"}
			var rk := {ratio = "partial_ratio", level = "partial_level", decay_s = "partial_decay"}
			for field: String in ["ratio", "level", "decay_s"]:
				var r: Array = RANGES[rk[field]]
				var opts: Dictionary = (r[2] as Dictionary).duplicate()
				opts.width = 56 if field == "ratio" else 28
				var sl := AKParamSlider.make(labels[field], r[0], r[1], vals[field], opts)
				sl.name = (p + "%s.%d.%s" % [key, k, field]).replace(".", "_")
				sl.set_meta(&"path", p + "%s.%d.%s" % [key, k, field])
				sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var kk := k
				var ff := field
				sl.changed.connect(func(x: float) -> void:
					_quiet = true
					_set_partial(i, key, kk, ff, x)
					_quiet = false)
				row.add_child(sl)
			var x := Button.new()
			x.text = "x"
			x.flat = true
			x.tooltip_text = "Remove this partial"
			var km := k
			x.pressed.connect(func() -> void:
				var a: Array = (patch.oscillators[i].get(key, []) as Array).duplicate(true)
				a.remove_at(km)
				set_param(p + key, a))
			row.add_child(x)
		var brow := HBoxContainer.new()
		box.add_child(brow)
		if list.size() < AKPatch.MAX_PARTIALS:
			var add := Button.new()
			add.text = "+ partial"
			add.pressed.connect(func() -> void:
				var a: Array = (patch.oscillators[i].get(key, []) as Array).duplicate(true)
				var last: Variant = a.back() if not a.is_empty() else 0.0
				var lr := float(last.get("ratio", 1.0)) if last is Dictionary else float(last)
				a.append({ratio = lr + 1.0, level = 0.5})
				set_param(p + key, a))
			brow.add_child(add)
		var back := Button.new()
		back.text = "Use the material" if modal else "Use a count"
		back.tooltip_text = "Drop the list: the material's modes" if modal else "Drop the list: the harmonic series 1..N"
		back.pressed.connect(func() -> void: erase_param(p + key))
		brow.add_child(back)
	else:
		if not modal or pv != null:
			_slider(box, p + "partials", "partials_n", RANGES, "Partials")
			_slider(box, p + "rolloff", "rolloff")
		var b := Button.new()
		b.text = "Edit modes" if modal else "Edit as a list"
		b.tooltip_text = "Write the partials out (ratio, level, decay each) to edit them one by one"
		b.pressed.connect(func() -> void: set_param(p + "partials", partials_list(i)))
		box.add_child(b)
	_slider(box, p + "decay_s", "mode_decay", RANGES, "Decay")
	_slider(box, p + "damping", "mode_damping", RANGES, "Damping")
	_slider(box, p + "stretch", "stretch")
	_slider(box, p + "hardness", "hardness")
	_slider(box, p + "rise_s", "rise_s", RANGES, "Bloom")
	_strike_sliders(box, p)
	_check(box, p + "normalize", "Normalize levels", "Scale the levels so their root-sum-square is 1")


## What a strike does to a bank of modes: the beater's contact and each hit's own spot.
func _strike_sliders(box: VBoxContainer, p: String) -> void:
	_slider(box, p + "contact_ms", "contact_ms", RANGES, "Contact")
	if float(get_param(p + "contact_ms")) > 0.0:
		_slider(box, p + "contact_velocity", "contact_velocity", RANGES, "Softer, longer")
	_slider(box, p + "vary_db", "vary_db", RANGES, "Vary by hit")


## A cluster oscillator: a ready-made set of bands or a list of them (frequency, level, decay, rise each).
func _cluster_section(box: VBoxContainer, i: int) -> void:
	var p := "oscillators.%d." % i
	var bv: Variant = get_param(p + "bands")
	if bv is Array:
		for k in (bv as Array).size():
			var row := HBoxContainer.new()
			box.add_child(row)
			for f in mini(4, (bv[k] as Array).size()):
				var s := _slider(row, p + "bands.%d.%d" % [k, f], ["band_hz", "band_db", "band_decay", "band_rise"][f], RANGES, ["Band %d" % (k + 1), "dB", "T", "R"][f])
				s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var x := Button.new()
			x.text = "x"
			x.flat = true
			x.tooltip_text = "Remove this band"
			var kk := k
			x.pressed.connect(func() -> void:
				var a: Array = (get_param(p + "bands") as Array).duplicate(true)
				a.remove_at(kk)
				set_param(p + "bands", a))
			row.add_child(x)
		var brow := HBoxContainer.new()
		box.add_child(brow)
		var add := Button.new()
		add.text = "+ band"
		add.pressed.connect(func() -> void:
			var a: Array = (get_param(p + "bands") as Array).duplicate(true)
			var last: Array = a.back() if not a.is_empty() else [200.0, 0.0, 0.5, 0.0]
			a.append([minf(20000.0, float(last[0]) * 2.0), float(last[1]), float(last[2]) if last.size() > 2 else 0.5, float(last[3]) if last.size() > 3 else 0.0])
			set_param(p + "bands", a))
		brow.add_child(add)
		var back := Button.new()
		back.text = "Use a ready-made set"
		back.pressed.connect(func() -> void: set_param(p + "bands", "cymbal"))
		brow.add_child(back)
	else:
		_menu(box, p + "bands", "Bands", AKPatch.CLUSTERS.keys())
		var b := Button.new()
		b.text = "Edit bands"
		b.tooltip_text = "Write the bands out (frequency, level, decay, rise each) to edit them one by one"
		b.pressed.connect(func() -> void: set_param(p + "bands", (AKPatch.CLUSTERS.get(String(bv), AKPatch.CLUSTERS.cymbal) as Array).duplicate(true)))
		box.add_child(b)
	_slider(box, p + "count", "count", RANGES, "Modes")
	_slider(box, p + "spacing", "spacing", RANGES, "Spacing")
	_slider(box, p + "blur", "blur", RANGES, "Blur")
	_slider(box, p + "spread_db", "spread_db", RANGES, "Uneven")
	if float(get_param(p + "spread_db")) > 0.0:
		_slider(box, p + "group_hz", "group_hz", RANGES, "Grouped")
	_slider(box, p + "decay_spread", "decay_spread", RANGES, "Uneven decay")
	_slider(box, p + "track", "track", RANGES, "Key track")
	_slider(box, p + "pan_spread", "pan_spread", RANGES, "Width")
	_slider(box, p + "reverse_s", "reverse_s", RANGES, "Reverse")
	_strike_sliders(box, p)


## The key holding an oscillator's partials list: `partials`, or `modes` when only that is set.
static func partials_key(o: Dictionary) -> String:
	return "modes" if o.has("modes") and not o.has("partials") else "partials"


## Oscillator `i`'s partials written out as [{ratio, level}] (a count's harmonic series, or a modal
## oscillator's material's modes), for editing one by one.
func partials_list(i: int) -> Array:
	var o: Dictionary = patch.oscillators[i]
	var pv: Variant = o.get(partials_key(o), null)
	var out := []
	if pv is Array:
		for e: Variant in pv:
			out.append(e.duplicate() if e is Dictionary else {ratio = float(e), level = 1.0})
		return out
	var modal := String(o.get("shape", "")) == "modal"
	var mat: Dictionary = AKPatch.MATERIALS.get(String(o.get("material", "wood" if modal else "")), {})
	if pv == null and not mat.is_empty():
		for k in (mat.ratios as Array).size():
			out.append({ratio = float(mat.ratios[k]), level = float(mat.levels[k])})
		return out
	var n := clampi(int(pv) if pv != null else 8, 1, AKPatch.MAX_PARTIALS)
	var rolloff := float(o.get("rolloff", 1.0))
	for k in range(1, n + 1):
		out.append({ratio = float(k), level = snappedf(pow(float(k), -rolloff), 0.0001)})
	return out


## A partial's decay as the engine takes it: its own, else the oscillator's decay x ratio^-damping.
func _partial_decay(i: int, e: Variant, ratio: float) -> float:
	if e is Dictionary and (e as Dictionary).has("decay_s") and float(e.decay_s) >= 0.0:
		return float(e.decay_s)
	var dec := float(get_param("oscillators.%d.decay_s" % i))
	var damping := float(get_param("oscillators.%d.damping" % i))
	return dec * pow(maxf(ratio, 1e-3), -damping) if dec > 0.0 else 0.0


func _set_partial(i: int, key: String, k: int, field: String, v: float) -> void:
	var oscs: Array[Dictionary] = _copy(patch.oscillators)
	var a: Array = (oscs[i].get(key, []) as Array)
	for j in a.size():
		if not (a[j] is Dictionary):
			a[j] = {ratio = float(a[j]), level = 1.0}
	a[k][field] = v
	oscs[i][key] = a
	_commit("oscillators", oscs, "oscillators.%d.%s.%d.%s" % [i, key, k, field])


func _voice_panel() -> void:
	var box := _panel("Voice")
	_menu(box, "mode", "Mode", AKPatch.MODES)
	_slider(box, "polyphony", "polyphony")
	if patch.mode != "poly":
		_menu(box, "note_priority", "Priority", AKPatch.NOTE_PRIORITIES, ["last (newest)", "low", "high"])
		_check(box, "retrigger_from_zero", "Retrigger from zero", "A new note restarts the envelopes from zero")
	_slider(box, "unison", "unison")
	_slider(box, "detune_cents", "detune_cents")
	_slider(box, "unison_level", "unison_level")
	if patch.unison > 1:
		_slider(box, "unison_pitch", "unison_pitch", RANGES, "Interval")
	_slider(box, "spread", "spread")
	_slider(box, "glide_s", "glide_s")
	_slider(box, "bend_range", "bend_range")
	_slider(box, "velocity_sens", "velocity_sens")
	_slider(box, "velocity_curve", "velocity_curve")
	_slider(box, "gain_db", "gain_db")
	_slider(box, "pan", "pan")
	var row := HBoxContainer.new()
	box.add_child(row)
	var s := _slider(row, "seed", "seed")
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := Button.new()
	b.text = "New"
	b.tooltip_text = "A new seed: new noise, unison phases and random values"
	b.pressed.connect(func() -> void: set_param("seed", randi() % 10000))
	row.add_child(b)
	_caption(box, "Quality")
	_check(box, "nyquist_clamp", "Nyquist clamp", "Hold every oscillator's pitch under Nyquist instead of folding back as aliasing")
	_check(box, "band_limited_sync", "Band-limited sync", "Smooth each hard-sync reset: sync sweeps alias far less")
	_check(box, "sinc_blep", "Sinc BLEP", "Saw and pulse edges smoothed by a windowed sinc: flatter highs, less aliasing, more CPU")


## Tempo and the arpeggiator: the patch's tempo, and the arp's mode, octaves, rate and gate once on.
func _tempo_panel() -> void:
	var box := _panel("Tempo and arpeggiator")
	_slider(box, "tempo_bpm", "tempo_bpm", RANGES, "Tempo")
	var on := not patch.arp.is_empty() and bool(patch.arp.get("on", true))
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := Label.new()
	l.text = "Arpeggiator"
	l.custom_minimum_size.x = 100
	row.add_child(l)
	var ob := OptionButton.new()
	ob.name = "arp_on"
	ob.set_meta(&"path", "arp.on")
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.add_item("off")
	ob.add_item("on")
	ob.select(1 if on else 0)
	ob.item_selected.connect(func(k: int) -> void: set_arp(k == 1))
	row.add_child(ob)
	if not on:
		return
	_menu(box, "arp.mode", "Mode", AKPatch.ARP_MODES)
	_slider(box, "arp.octaves", "arp_octaves", RANGES, "Octaves")
	_sync_menu(box, "arp.rate", "Rate", false)
	_slider(box, "arp.gate", "arp_gate", RANGES, "Gate")


## Turn the arpeggiator on or off. Off keeps its settings (`on = false`) unless it has none.
func set_arp(on: bool) -> void:
	var a: Dictionary = patch.arp.duplicate(true)
	if on:
		a.erase("on")
		a.erase(&"on")
		if a.is_empty():
			a = {mode = "up"}
	else:
		a.erase("on")
		a.erase(&"on")
		a = {} if a.is_empty() else a.merged({on = false})
	_commit("arp", a, "Arpeggiator " + ("on" if on else "off"))


## A menu of note lengths at `path`; with `unset_label`, a first item that erases the key.
func _sync_menu(box: Control, path: String, text: String, can_unset: bool, unset_label := "") -> OptionButton:
	var items: Array = SYNC_LENGTHS.duplicate()
	var cur: Variant = get_param(path)
	if (cur is String and cur != "" and not items.has(cur)) or cur is float or cur is int:
		items.append(cur)
	var labels := items.map(func(x: Variant) -> String: return str(x) if x is String else "%s beats" % x)
	if can_unset:
		items.push_front("")
		labels.push_front(unset_label)
		return _menu_unset(box, path, text, items, labels)
	return _menu(box, path, text, items, labels)


## Analogue character: drift, the voice slots' slop and pan, and a level by key.
func _analogue_panel() -> void:
	var box := _panel("Analogue and keys")
	_caption(box, "Drift (keeps moving while a note holds)")
	_slider(box, "drift.cents", "drift_cents", RANGES, "Drift")
	if not patch.drift.is_empty():
		_slider(box, "drift.rate_hz", "drift_rate", RANGES, "Drift rate")
	_caption(box, "Slop (fixed per voice slot)")
	_slider(box, "slop.pitch_cents", "slop_cents", RANGES, "Pitch")
	_slider(box, "slop.cutoff_octaves", "slop_cutoff", RANGES, "Cutoff")
	_slider(box, "slop.env_time", "slop_env", RANGES, "Env times")
	_slider(box, "slop.level_db", "slop_level", RANGES, "Level")
	_caption(box, "Voice slot pan (round robin)")
	for k in patch.voice_pan.size():
		var row := HBoxContainer.new()
		box.add_child(row)
		var sl := _slider(row, "voice_pan.%d" % k, "pan", RANGES, "Slot %d" % (k + 1))
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_row_remove(row, "voice_pan", k, "Remove this slot")
	if patch.voice_pan.size() < AKPatch.MAX_SLOTS:
		var add := Button.new()
		add.text = "+ slot"
		add.pressed.connect(func() -> void:
			var a: Array = patch.voice_pan.duplicate()
			a.append(0.0)
			_commit("voice_pan", a, "Add voice slot"))
		box.add_child(add)
	_caption(box, "Level by key (dB, joined by lines)")
	for k in patch.key_levels.size():
		var row := HBoxContainer.new()
		box.add_child(row)
		var ks := _slider(row, "key_levels.%d.0" % k, "key", RANGES, "Key")
		ks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ds := _slider(row, "key_levels.%d.1" % k, "key_db", RANGES, "dB")
		ds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_row_remove(row, "key_levels", k, "Remove this point")
	var addk := Button.new()
	addk.text = "+ key point"
	addk.pressed.connect(func() -> void:
		var a: Array = patch.key_levels.duplicate(true)
		var last := int(a.back()[0]) if not a.is_empty() else 36
		a.append([mini(127, last + 12) if not a.is_empty() else 36, 0.0])
		_commit("key_levels", a, "Add key level"))
	box.add_child(addk)


## An "x" at the end of `row` that removes item `k` of the patch array `prop`.
func _row_remove(row: HBoxContainer, prop: String, k: int, tip: String) -> void:
	var x := Button.new()
	x.text = "x"
	x.flat = true
	x.tooltip_text = tip
	x.pressed.connect(func() -> void:
		var a: Array = (patch.get(prop) as Array).duplicate(true)
		a.remove_at(k)
		_commit(prop, a, "Remove from " + prop))
	row.add_child(x)


func _filter_panel() -> void:
	var box := _panel("Filter")
	var t := String(get_param("filter.type"))
	_menu(box, "filter.type", "Type", AKPatch.FILTERS)
	if t == "off":
		return
	_filter_controls(box, "filter", t)
	if t in ["lowpass", "highpass", "bandpass", "notch", "mix"]:
		_check(box, "filter.diode", "Diode", "OB-Xf's diode-pair damping: loud resonant signals held back")
		if bool(get_param("filter.diode")):
			_opt_slider(box, "filter.damping", "damping", float(get_param("filter.damping")), RANGES, "Damping")
	_slider(box, "filter_feedback", "filter_feedback", RANGES, "Loop gain")
	_caption(box, "Saturation and pre-filter")
	_opt_slider(box, "filter.sat_gain_db", "sat_gain_db", 12.0, RANGES, "Saturation")
	if has_param("filter.sat_gain_db"):
		_slider(box, "filter.sat_ceiling", "sat_ceiling", RANGES, "Ceiling")
		_menu(box, "filter.sat_curve", "Curve", ["exp", "tanh"], ["exp (Synth1)", "tanh (softer knee)"])
	_opt_slider(box, "pre_filter.lowpass_hz", "pre_lp_hz", 8000.0, RANGES, "Low-pass")
	_opt_slider(box, "pre_filter.highpass_hz", "pre_hp_hz", 80.0, RANGES, "High-pass")


## The comb tuned to the note (`comb`, before the pre-filter): off until turned on.
func _comb_panel() -> void:
	var box := _panel("Comb (tuned to the note)")
	var on := not patch.comb.is_empty()
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := Label.new()
	l.text = "Comb"
	l.custom_minimum_size.x = 100
	row.add_child(l)
	var ob := OptionButton.new()
	ob.name = "comb_on"
	ob.set_meta(&"path", "comb#on")
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.add_item("off")
	ob.add_item("on")
	ob.select(1 if on else 0)
	ob.item_selected.connect(func(k: int) -> void:
		if k == 1 and not on:
			_commit("comb", {feedback = 0.9}, "Comb on")
		elif k == 0 and on:
			_commit("comb", {}, "Comb off"))
	row.add_child(ob)
	if not on:
		_caption(box, "A string's or a tube's ring at the note's harmonics")
		return
	_slider(box, "comb.semitones", "comb_semis", RANGES, "Semitones")
	_slider(box, "comb.cents", "cents")
	_slider(box, "comb.feedback", "comb_fb", RANGES, "Feedback")
	_opt_slider(box, "comb.damp_hz", "comb_damp_hz", 4000.0, RANGES, "Damping")
	if has_param("comb.damp_hz"):
		_slider(box, "comb.damp_track", "damp_track", RANGES, "Damp track")
	_menu_unset(box, "comb.interp", "Read", ["linear", "allpass"], ["Linear (highs fade)", "Allpass (highs ring)"]).tooltip_text = \
		"How the loop reads between samples: a straight line dulls the highs on every pass, an allpass keeps them"


func _filter_controls(box: VBoxContainer, prop: String, t: String) -> void:
	if t == "formant":
		_slider(box, prop + ".vowel", "vowel", RANGES, "Vowel")
		_menu(box, prop + ".formant_set", "Voice", AKPatch.FORMANT_SETS)
		_slider(box, prop + ".formant_shift", "formant_shift", RANGES, "Shift")
		_slider(box, prop + ".formant_q", "formant_q", RANGES, "Formant Q")
		return
	_slider(box, prop + ".cutoff_hz", "cutoff_hz")
	if t == "ladder":
		_slider(box, prop + ".resonance", "resonance")
		_slider(box, prop + ".drive", "drive")
		_slider(box, prop + ".poles", "poles")
	else:
		_slider(box, prop + ".q", "q")
		_menu(box, prop + ".slope_db", "Slope", [12.0, 24.0], ["12 dB/oct", "24 dB/oct"])
	if t == "mix":
		for k in ["low", "band", "high"]:
			_slider(box, prop + "." + k, "mix_" + k, RANGES, k.capitalize())
	if t.ends_with("shelf"):
		_slider(box, prop + ".gain_db", "shelf_db", RANGES, "Gain")
	if t == "comb":
		_slider(box, prop + ".comb_feedback", "comb_fb", RANGES, "Feedback")
		_opt_slider(box, prop + ".comb_damp_hz", "comb_damp_hz", 4000.0, RANGES, "Damping")
		_menu_unset(box, prop + ".comb_interp", "Read", ["linear", "allpass"], ["Linear (highs fade)", "Allpass (highs ring)"]).tooltip_text = \
			"How the loop reads between samples: a straight line dulls the highs on every pass, an allpass keeps them"


## Filter 2 (phase 3): off (empty), or the main filter's types, in series after filter 1 or
## in parallel with it.
func _filter2_panel() -> void:
	var box := _panel("Filter 2")
	var on := not patch.filter2.is_empty()
	var types: Array = AKPatch.FILTERS.duplicate()
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := Label.new()
	l.text = "Type"
	l.custom_minimum_size.x = 100
	row.add_child(l)
	var ob := OptionButton.new()
	ob.name = "filter2_type"
	ob.set_meta(&"path", "filter2.type")
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cur := String(patch.filter2.get("type", "lowpass")) if on else "off"
	for k in types.size():
		ob.add_item(types[k])
		if types[k] == cur:
			ob.select(k)
	ob.item_selected.connect(func(k: int) -> void:
		if types[k] == "off":
			_commit("filter2", {}, "Filter 2 off")
		elif not on:
			_commit("filter2", {type = types[k], cutoff_hz = 2000.0, q = 0.707}, "Filter 2 on")
		else:
			set_param("filter2.type", types[k]))
	row.add_child(ob)
	if not on:
		return
	_menu(box, "filter_routing", "Routing", ["series", "parallel"], ["series (1, then 2)", "parallel"])
	_filter_controls(box, "filter2", cur)


## The patch's four macros (sources macro1 .. macro4), 0..1, under their names when the patch
## names them (AKPatch.macro_names: Flavor's saved sounds do).
func _macros_panel() -> void:
	var box := _panel("Macros")
	var names := AKPatch.macro_names(patch)
	for k in 4:
		var v := float(patch.macros[k]) if k < patch.macros.size() else 0.0
		var s := AKParamSlider.make(names[k] if names[k] != "" else "Macro %d" % (k + 1), 0.0, 1.0, v,
			{tip = "Macro %d%s" % [k + 1, (": " + names[k]) if names[k] != "" else ""], width = 130})
		s.name = "macros_%d" % k
		s.set_meta(&"path", "macros.%d" % k)
		var kk := k
		s.changed.connect(func(x: float) -> void:
			var m: Array = patch.macros.duplicate()
			while m.size() < 4:
				m.append(0.0)
			m[kk] = x
			_quiet = true
			_commit("macros", m, "Macro %d" % (kk + 1))
			_quiet = false)
		box.add_child(s)


## How many envelopes the patch has (amp_env, env2, env3, then `envelopes`).
func env_count() -> int:
	return 3 + patch.envelopes.size()


## An envelope's mode: adsr, stages, dx7, dx7_pitch or cz.
static func env_mode(e: Dictionary) -> String:
	var m := String(e.get("mode", ""))
	if m in ["dx7", "dx7_pitch", "cz"]:
		return m
	return "stages" if e.has("stages") else "adsr"


func _env_panel(prop: String, title: String, removable := -1) -> void:
	var box := _panel(title)
	if removable >= 0:
		_head_button(box, "x", "Remove this envelope (and what uses it)", func() -> void: remove_envelope(removable))
	var e: Dictionary = get_param(prop) if get_param(prop) is Dictionary else {}
	var mode := env_mode(e)
	var mrow := HBoxContainer.new()
	box.add_child(mrow)
	var ml := Label.new()
	ml.text = "Mode"
	ml.custom_minimum_size.x = 100
	mrow.add_child(ml)
	var mob := OptionButton.new()
	mob.name = prop.replace(".", "_") + "_mode"
	mob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ENV_MODES.size():
		mob.add_item(ENV_MODES[k])
		if ENV_MODES[k] == mode:
			mob.select(k)
	mob.item_selected.connect(func(k: int) -> void: set_env_mode(prop, ENV_MODES[k]))
	mrow.add_child(mob)
	if mode == "adsr" or mode == "stages":
		_menu_unset(box, prop + ".trigger", "Trigger", ["", "release"], ["key down", "key up (a release layer)"]).tooltip_text = \
			"Key up: held at 0 while the key is down, then runs once from the release"
	var view := AKEnvView.new()
	box.add_child(view)
	var redraw := func() -> void:
		var cur: Dictionary = get_param(prop)
		view.env = cur
		view.curve = PackedFloat32Array() if env_mode(cur) == "adsr" else env_curve(cur)
		view.queue_redraw()
	redraw.call()
	var watch := func(s: Control) -> void:
		if s is AKParamSlider:
			(s as AKParamSlider).changed.connect(func(_x: float) -> void: redraw.call())
	match mode:
		"adsr":
			for k in ["attack_s", "decay_s", "sustain", "release_s"]:
				watch.call(_slider(box, prop + "." + k, k))
			_menu(box, prop + ".curve", "Decay curve", ["linear", "exp"], ["linear", "exponential"])
		"stages":
			var st: Array = e.get("stages", [])
			for k in st.size():
				var row := HBoxContainer.new()
				box.add_child(row)
				var t := _slider(row, prop + ".stages.%d.time_s" % k, "time_s", RANGES, "%d time" % (k + 1))
				t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				watch.call(t)
				var lv := _slider(row, prop + ".stages.%d.level" % k, "stage_level", RANGES, "level")
				lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				watch.call(lv)
				_menu(box, prop + ".stages.%d.curve" % k, "  curve", AKPatch.CURVES)
			var sus_items := [-1]
			var sus_names := ["none (one-shot)"]
			for k in st.size():
				sus_items.append(k)
				sus_names.append("stage %d" % (k + 1))
			_menu(box, prop + ".sustain", "Sustain at", sus_items, sus_names)
			_list_buttons(box, prop + ".stages", st, {time_s = 0.2, level = 0.0}, AKPatch.MAX_STAGES, "stage")
		"dx7", "dx7_pitch":
			for k in 4:
				var row := HBoxContainer.new()
				box.add_child(row)
				var r := _slider(row, prop + ".rates.%d" % k, "dx7_99", RANGES, "R%d" % (k + 1))
				r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				watch.call(r)
				var lv := _slider(row, prop + ".levels.%d" % k, "dx7_99", RANGES, "L%d" % (k + 1))
				lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				watch.call(lv)
			if mode == "dx7":
				watch.call(_slider(box, prop + ".output_level", "dx7_99", RANGES, "Output level"))
				_slider(box, prop + ".rate_scaling", "dx7_7", RANGES, "Rate scaling")
				_slider(box, prop + ".velocity_sens", "dx7_7", RANGES, "Velocity")
		"cz":
			_menu(box, prop + ".kind", "Drives", AKPatch.CZ_KINDS, ["level (DCA)", "pd amount (DCW)", "pitch (DCO)"])
			var steps: Array = e.get("steps", [])
			for k in steps.size():
				var row := HBoxContainer.new()
				box.add_child(row)
				var r := _slider(row, prop + ".steps.%d.0" % k, "cz_127", RANGES, "%d rate" % (k + 1))
				r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				watch.call(r)
				var lv := _slider(row, prop + ".steps.%d.1" % k, "cz_127", RANGES, "level")
				lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				watch.call(lv)
			var items := [-1]
			var labels := ["none"]
			var ends := []
			var end_labels := []
			for k in steps.size():
				items.append(k)
				labels.append("step %d" % (k + 1))
				ends.append(k)
				end_labels.append("step %d" % (k + 1))
			_menu(box, prop + ".sustain", "Sustain at", items, labels)
			if not ends.is_empty():
				_menu(box, prop + ".end", "End at", ends, end_labels)
			_list_buttons(box, prop + ".steps", steps, [60, 0], 8, "step")


## + / - buttons for a list inside the patch (stages, cz steps).
func _list_buttons(box: VBoxContainer, path: String, list: Array, item: Variant, most: int, what: String) -> void:
	var row := HBoxContainer.new()
	box.add_child(row)
	if list.size() < most:
		var a := Button.new()
		a.text = "+ " + what
		a.pressed.connect(func() -> void:
			var l: Array = (get_param(path) as Array).duplicate(true)
			l.append(item.duplicate() if (item is Dictionary or item is Array) else item)
			set_param(path, l))
		row.add_child(a)
	if list.size() > 1:
		var r := Button.new()
		r.text = "- " + what
		r.pressed.connect(func() -> void:
			var l: Array = (get_param(path) as Array).duplicate(true)
			l.remove_at(l.size() - 1)
			set_param(path, l))
		row.add_child(r)


## Switch the envelope at `prop` to `mode`, starting from that mode's template.
func set_env_mode(prop: String, mode: String) -> void:
	var cur: Variant = get_param(prop)
	if cur is Dictionary and env_mode(cur) == mode:
		return
	set_param(prop, (ENV_TEMPLATES[mode] as Dictionary).duplicate(true))


## Add an envelope (env4 .. env8), an ADSR unless `e` says otherwise.
func add_envelope(e := {}) -> void:
	if patch == null or env_count() >= AKPatch.MAX_ENV:
		return
	var a: Array[Dictionary] = _copy(patch.envelopes)
	a.append(e if not e.is_empty() else (ENV_TEMPLATES.adsr as Dictionary).duplicate(true))
	_commit("envelopes", a, "Add envelope")


## Remove extra envelope `i` (0-based in `envelopes`: env4 is 0). Oscillators following it
## follow nothing; matrix rows reading it or moving its times go; later ones are renumbered.
func remove_envelope(i: int) -> void:
	if patch == null or i < 0 or i >= patch.envelopes.size():
		return
	var a: Array[Dictionary] = _copy(patch.envelopes)
	a.remove_at(i)
	var gone := i + 4
	var oscs: Array[Dictionary] = _copy(patch.oscillators)
	for o in oscs:
		for k in ["level_env", "shape_env", "pitch_env"]:
			var n := int(o.get(k, 0))
			if n == gone:
				o.erase(k)
			elif n > gone:
				o[k] = n - 1
	var renum := func(name: String) -> String:
		if not name.begins_with("env"):
			return name
		var dot := name.find(".")
		var n := (name.substr(3) if dot < 0 else name.substr(3, dot - 3)).to_int()
		if n == gone:
			return ""
		if n > gone:
			return "env%d%s" % [n - 1, "" if dot < 0 else name.substr(dot)]
		return name
	var m: Array[Dictionary] = []
	for row in patch.mods:
		var r: Dictionary = row.duplicate()
		var s: String = renum.call(String(row.get("source", "")))
		var d: String = renum.call(String(row.get("dest", "")))
		var v: String = renum.call(String(row.get("via", ""))) if row.has("via") else "-"
		if s == "" or d == "" or v == "":
			continue
		r.source = s
		r.dest = d
		if row.has("via"):
			r.via = v
		m.append(r)
	_commit_many({envelopes = a, oscillators = oscs, mods = m}, "Remove envelope")


## The envelope's levels over time (a note held 1 s, then released), as the engine runs it:
## for the picture of modes the ADSR drawing doesn't cover. Scaled to its own peak, so a quiet
## envelope (a CZ level 72 is 2% of full) still shows its shape.
func env_curve(e: Dictionary, points := 160) -> PackedFloat32Array:
	var p := AKPatch.new()
	# A pulse this slow stays high: its output is the envelope (centred, so 1/sqrt(2)).
	p.oscillators = [{shape = "pulse", width = 0.99, fixed_hz = 0.01, level = 1.0, filtered = false}]
	p.filter = {type = "off"}
	p.velocity_sens = 0.0
	p.amp_env = e
	var sr := 2000
	var ev := AKSynth.events_for([{time_s = 0.0, note = 60, velocity = 1.0, length_s = 1.0}], sr)
	var b := AKSynth.render_events(p.compile(), ev, roundi(sr * 2.5), sr)
	var out := PackedFloat32Array()
	out.resize(points)
	var top := 1e-9
	var per := floori(b.l.size() / float(points))
	for k in points:
		var m := 0.0
		for j in range(k * per, (k + 1) * per):
			m = maxf(m, absf(b.l[j]))
		out[k] = m
		top = maxf(top, m)
	for k in points:
		out[k] /= top
	return out


func _lfo_panel(prop: String, title: String) -> VBoxContainer:
	var box := _panel(title)
	_menu(box, prop + ".shape", "Shape", AKPatch.LFO_SHAPES)
	var synced := AKPatch.sync_beats(get_param(prop + ".rate_sync")) > 0.0
	_sync_menu(box, prop + ".rate_sync", "Sync", true, "off (Hz)").tooltip_text = "A note length per cycle at the tempo, instead of the rate"
	if not synced:
		_slider(box, prop + ".rate_hz", "rate_hz")
	_slider(box, prop + ".delay_s", "delay_s")
	_slider(box, prop + ".phase", "lfo_phase", RANGES, "Phase")
	_check(box, prop + ".free", "Free-running", "Runs from the start of playback instead of restarting with each note")
	var shape := String(get_param(prop + ".shape"))
	if shape == "square":
		_slider(box, prop + ".width", "width")
	if shape == "custom":
		_points_section(box, prop)
	return box


## A custom LFO's drawn shape: a strip to draw on (one undoable edit per stroke), the number of
## points, joined or stepped, and once (a drawn envelope).
func _points_section(box: VBoxContainer, prop: String) -> void:
	var pts: Array = get_param(prop + ".points") if get_param(prop + ".points") is Array else []
	var strip := AKPointsStrip.new()
	strip.name = prop.replace(".", "_") + "_points"
	strip.set_meta(&"path", prop + ".points")
	var shown := PackedFloat32Array()
	for v: Variant in pts:
		shown.append(clampf(float(v), -1.0, 1.0))
	while shown.size() < 2:
		shown.append(0.0)
	strip.points = shown
	strip.step = String(get_param(prop + ".interp")) == "step"
	strip.edited.connect(func(a: Array) -> void: set_param(prop + ".points", a))
	box.add_child(strip)
	var count := AKParamSlider.make("Points", 2.0, 64.0, float(shown.size()), (RANGES.points as Array)[2])
	count.name = prop.replace(".", "_") + "_points_count"
	count.set_meta(&"path", prop + ".points#count")
	count.changed.connect(func(x: float) -> void:
		_quiet = true
		var a := AKPointsStrip.resample(strip.points, clampi(int(x), 2, AKPatch.MAX_POINTS))
		set_param(prop + ".points", a, prop + ".points#count")
		_quiet = false
		strip.points = PackedFloat32Array(a)
		strip.queue_redraw())
	box.add_child(count)
	_menu(box, prop + ".interp", "Between", ["linear", "step"], ["joined", "stepped"])
	_check(box, prop + ".once", "Once (a drawn envelope)", "From the first point to the last in one cycle, then the last held")


## Destinations as the matrix menu offers them: the global ones, then each
## oscillator's own (osc1.pitch ...), then all oscillators (osc.pitch ...).
func mod_destinations() -> Array:
	var out := ["pitch", "cutoff", "q", "amp", "pan", "lfo1.rate", "lfo2.rate"]
	for i in patch.lfos.size():
		out.append("lfo%d.rate" % (i + 3))
	if not patch.comb.is_empty():
		out.append_array(["comb.feedback", "comb.pitch", "comb.damp"])
	if not patch.filter2.is_empty():
		out.append_array(["cutoff2", "q2"])
	if String(patch.filter.get("type", "")) == "formant":
		out.append("vowel")
	if String(patch.filter2.get("type", "")) == "formant":
		out.append("vowel2")
	out.append("feedback")
	for k in env_count():
		var e: Variant = get_param(["amp_env", "env2", "env3"][k] if k < 3 else "envelopes.%d" % (k - 3))
		if e is Dictionary and env_mode(e) == "stages":
			for part in ["time", "attack", "decay", "release"]:
				out.append("env%d.%s" % [k + 1, part])
	for i in patch.oscillators.size():
		for k in ["pitch", "level", "fm", "width", "position"]:
			out.append("osc%d.%s" % [i + 1, k])
	for k in ["pitch", "level", "fm", "width", "position"]:
		out.append("osc." + k)
	# fxN.key: the settings each effect lets the matrix move.
	for i in patch.effects.size():
		var keys := AKStreamFx.mod_keys(String(patch.effects[i].get("type", ""))).keys()
		keys.sort()
		for k: String in keys:
			out.append("fx%d.%s" % [i + 1, k])
	return out


## An fxN.key row's amount range (4 octaves for a log setting, else the setting's span); 0 if it isn't one.
func _fx_mod_range(dest: String) -> float:
	if not dest.begins_with("fx") or dest.find(".") < 3:
		return 0.0
	var n := dest.substr(2, dest.find(".") - 2).to_int() - 1
	if n < 0 or n >= patch.effects.size():
		return 0.0
	var r: Variant = AKStreamFx.mod_keys(String(patch.effects[n].get("type", ""))).get(dest.substr(dest.find(".") + 1))
	if r == null:
		return 0.0
	return 4.0 if bool(r[2]) else float(r[1]) - float(r[0])


func _matrix_panel() -> void:
	var box := _panel("Modulation matrix", true)
	if patch.mods.size() < AKPatch.MAX_MODS:
		_head_button(box, "+ Row", "Add a modulation row", func() -> void: add_mod())
	if patch.mods.is_empty():
		var l := Label.new()
		l.text = "Each row adds amount × source to a destination."
		l.modulate = Color(1, 1, 1, 0.6)
		box.add_child(l)
	var dests := mod_destinations()
	for i in patch.mods.size():
		var p := "mods.%d." % i
		var row := HBoxContainer.new()
		box.add_child(row)
		var src := OptionButton.new()
		src.name = "mods_%d_source" % i
		src.set_meta(&"path", p + "source")
		for s in AKPatch.SOURCES:
			src.add_item(s)
		src.select(AKPatch.SOURCES.find(String(get_param(p + "source"))))
		src.item_selected.connect(func(k: int) -> void: set_param(p + "source", AKPatch.SOURCES[k]))
		row.add_child(src)
		var arrow := Label.new()
		arrow.text = "→"
		row.add_child(arrow)
		var dst := OptionButton.new()
		dst.name = "mods_%d_dest" % i
		dst.set_meta(&"path", p + "dest")
		var cur := String(get_param(p + "dest"))
		var list := dests.duplicate()
		if not list.has(cur):
			list.append(cur)
		for d in list:
			dst.add_item(d)
		dst.select(list.find(cur))
		dst.item_selected.connect(func(k: int) -> void: set_param(p + "dest", list[k]))
		row.add_child(dst)
		var generic := cur
		if cur.begins_with("osc") and cur.find(".") > 0:
			generic = "osc" + cur.substr(cur.find("."))
		elif cur.begins_with("lfo") and cur.ends_with(".rate"):
			generic = "lfo1.rate"
		elif cur.begins_with("env") and cur.find(".") > 0:
			generic = "env1.time"
		if cur == "feedback":
			generic = "feedback"
		var fx_rng := _fx_mod_range(cur)
		var via := OptionButton.new()
		via.name = "mods_%d_via" % i
		via.set_meta(&"path", p + "via")
		via.tooltip_text = "A second source multiplying this row"
		var vias: Array = [""]
		vias.append_array(AKPatch.SOURCES)
		var cv := String(patch.mods[i].get("via", ""))
		for k in vias.size():
			via.add_item("×" + vias[k] if vias[k] != "" else "× 1")
			if vias[k] == cv:
				via.select(k)
		via.item_selected.connect(func(k: int) -> void:
			var m: Array[Dictionary] = _copy(patch.mods)
			if vias[k] == "":
				m[i].erase("via")
			else:
				m[i].via = vias[k]
			if vias[k] == "":
				m[i].erase("via2")
			_commit("mods", m, "Matrix via"))
		row.add_child(via)
		if cv != "":
			var via2 := OptionButton.new()
			via2.name = "mods_%d_via2" % i
			via2.set_meta(&"path", p + "via2")
			via2.tooltip_text = "A third source multiplying this row"
			var cv2 := String(patch.mods[i].get("via2", ""))
			for k in vias.size():
				via2.add_item("×" + vias[k] if vias[k] != "" else "× 1")
				if vias[k] == cv2:
					via2.select(k)
			via2.item_selected.connect(func(k: int) -> void:
				var m: Array[Dictionary] = _copy(patch.mods)
				if vias[k] == "":
					m[i].erase("via2")
				else:
					m[i].via2 = vias[k]
				_commit("mods", m, "Matrix via2"))
			row.add_child(via2)
		var rng := fx_rng if fx_rng > 0.0 else float(MOD_RANGES.get(generic, 1.0))
		var amt := _slider(row, p + "amount", "amount", {amount = [-rng, rng, {width = 34}]}, "Amt")
		amt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var x := Button.new()
		x.text = "x"
		x.flat = true
		x.tooltip_text = "Remove this row"
		x.pressed.connect(func() -> void: remove_mod(i))
		row.add_child(x)


func _effects_panel() -> void:
	for i in patch.effects.size():
		var e: Dictionary = patch.effects[i]
		var t := String(e.get("type", ""))
		var box := _panel("Effect %d: %s" % [i + 1, t])
		if i > 0:
			_head_button(box, "↑", "Earlier in the chain", func() -> void: move_effect(i, -1))
		if i < patch.effects.size() - 1:
			_head_button(box, "↓", "Later in the chain", func() -> void: move_effect(i, 1))
		_head_button(box, "x", "Remove this effect", func() -> void: remove_effect(i))
		var ranges: Dictionary = FX_TYPE_RANGES.get(t, {}).duplicate()
		ranges.merge(FX_RANGES)
		ranges.merge(RANGES)
		var synced := t == "delay" and AKPatch.sync_beats(e.get("time_sync", "")) > 0.0
		for k in AKStreamFx.DEFAULTS.get(t, {}):
			if t == "flanger" and k == "voices":
				continue
			if (k == "time_ms" and synced) or (t == "stutter" and AKPatch.sync_beats(e.get(k.replace("_hz", "_sync"), "")) > 0.0):
				continue
			_slider(box, "effects.%d.%s" % [i, k], k, ranges)
		var fx := "effects.%d." % i
		if t == "delay":
			_sync_menu(box, fx + "time_sync", "Sync", true, "off (ms)").tooltip_text = "A note length at the tempo, instead of the time"
			_menu(box, fx + "mode", "Mode", ["stereo", "cross", "pingpong"], ["stereo", "cross", "ping-pong"])
			_slider(box, fx + "spread_ms", "spread_ms", ranges, "Spread")
		if t == "stutter":
			_sync_menu(box, fx + "rate_sync", "Rate sync", true, "off (Hz)").tooltip_text = "Repeats a note length long, at the tempo"
			_sync_menu(box, fx + "resample_sync", "Resample sync", true, "off (Hz)").tooltip_text = "A new slice every note length, at the tempo"
		if (AKStreamFx.DEFAULTS.get(t, {}) as Dictionary).has("mix"):
			var drow := HBoxContainer.new()
			box.add_child(drow)
			for k in ["dry", "wet"]:
				var sl := _slider(drow, fx + k, k, ranges, k.capitalize())
				sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if not e.has(k):
					sl.modulate.a = 0.55
					sl.tooltip_text = "From mix until you move it; then a gain of its own"
			if e.has("dry") or e.has("wet"):
				var back := Button.new()
				back.text = "mix"
				back.flat = true
				back.tooltip_text = "Go back to the mix knob (forget dry and wet)"
				back.pressed.connect(func() -> void:
					var fxs: Array[Dictionary] = _copy(patch.effects)
					for k in ["dry", "wet"]:
						fxs[i].erase(k)
						fxs[i].erase(StringName(k))
					_commit("effects", fxs, "Effect %d: back to mix" % (i + 1)))
				drow.add_child(back)
	var add := _panel("Add effect")
	var row := HFlowContainer.new()
	add.add_child(row)
	for t in AKStreamFx.DEFAULTS:
		var b := Button.new()
		b.text = t
		b.name = "add_" + t
		var tt: String = t
		b.pressed.connect(func() -> void: add_effect(tt))
		row.add_child(b)


## Every control bound to a patch path, by path (for tests and tools).
func controls() -> Dictionary:
	var out := {}
	_collect(_flow, out)
	return out


func _collect(n: Node, out: Dictionary) -> void:
	for c in n.get_children():
		if c.has_meta(&"path"):
			out[String(c.get_meta(&"path"))] = c
		_collect(c, out)
