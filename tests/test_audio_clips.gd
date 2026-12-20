# SPDX-License-Identifier: Apache-2.0
# Sequencer v2, phase 1: audio clips. A sound (a .wav, or an AKSample) as a
# timeline clip or a scene cell: it plays as recorded from the clip's start,
# is cut where the clip ends, takes a gain, fades and a start offset, repeats
# when asked, stops under a clip placed over it and carries on across
# markers; live playback matches the bake; and the Sequencer tab places and
# edits one through its own controls.
extends RefCounted

const OUT := "user://test_audio_clips/"
const SR := 48000
const AMP := 0.5


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A sine of `secs` at `hz`, saved as a WAV under OUT/samples/. Returns its path.
func _wav(name: String, secs: float, hz := 440.0) -> String:
	DirAccess.make_dir_recursive_absolute(OUT + "samples/")
	var n := roundi(secs * SR)
	var buf := AKBuffer.new(n, SR)
	for i in n:
		var v := AMP * sin(TAU * hz * i / SR)
		buf.l[i] = v
		buf.r[i] = v
	var path := OUT + "samples/%s.wav" % name
	AK.save_wav(buf, path)
	return path


## 120 bpm (a bar is 2 s), one track, no master effects, `clips` on the timeline.
func _arr(clips: Array) -> AKArrangement:
	var a := AKArrangement.new()
	a.tempo = AKTempoMap.make(120.0)
	a.tracks = [{name = "voice"}]
	a.master_fx = []
	var tl: Array[Dictionary] = []
	for c: Dictionary in clips:
		var d := c.duplicate()
		d["track"] = "voice"
		tl.append(d)
	a.timeline = tl
	return a


func _rms(buf: AKBuffer, from_s: float, to_s: float) -> float:
	var a := clampi(roundi(from_s * SR), 0, buf.frames())
	var b := clampi(roundi(to_s * SR), a, buf.frames())
	if b <= a:
		return 0.0
	var ss := 0.0
	for i in range(a, b):
		ss += buf.l[i] * buf.l[i]
	return sqrt(ss / (b - a))


func _mix(a: AKArrangement, mode := "timeline") -> AKBuffer:
	AKArrangement.clear_cache()
	return a.to_song(mode).render().mix


func test_a_sound_plays_from_the_clip_start() -> String:
	var wav := _wav("tone", 1.5)
	if not AKArrangement.is_audio(wav) or AKArrangement.loop_of(wav) != null:
		return "a .wav should be a sound, not a loop"
	var a := _arr([{loop = wav, bar = 1.0, bars = 2.0}])
	var m := _mix(a)
	var on := _rms(m, 2.1, 3.4)
	if _rms(m, 0.0, 1.99) > 1e-4:
		return "silent before the clip: %f" % _rms(m, 0.0, 1.99)
	if on < 0.1:
		return "the sound from 2 s: rms %f" % on
	if _rms(m, 3.55, 6.0) > 1e-4:
		return "silent after the sound's own end: %f" % _rms(m, 3.55, 6.0)
	# As recorded: 440 Hz, so 660 upward zero crossings in 1.5 s.
	var ups := 0
	for i in range(roundi(2.0 * SR) + 1, roundi(3.5 * SR)):
		if m.l[i - 1] < 0.0 and m.l[i] >= 0.0:
			ups += 1
	if absi(ups - 660) > 3:
		return "played at its own pitch: %d cycles, want 660" % ups
	return ""


func test_the_clip_end_cuts_the_sound() -> String:
	var wav := _wav("tone", 1.5)
	var m := _mix(_arr([{loop = wav, bar = 1.0, bars = 0.5}]))
	if _rms(m, 2.1, 2.9) < 0.1:
		return "sounding inside the clip: %f" % _rms(m, 2.1, 2.9)
	if _rms(m, 3.01, 4.0) > 1e-4:
		return "cut at the clip's end (3 s): %f" % _rms(m, 3.01, 4.0)
	# A short fade, not a click: the last 10 ms are quieter than the middle.
	if _rms(m, 2.992, 3.0) > 0.6 * _rms(m, 2.4, 2.6):
		return "a fade at the cut"
	return ""


func test_gain_fades_and_start() -> String:
	var wav := _wav("tone", 1.5)
	var plain := _rms(_mix(_arr([{loop = wav, bar = 0.0, bars = 2.0}])), 0.5, 1.0)
	var quiet := _rms(_mix(_arr([{loop = wav, bar = 0.0, bars = 2.0, gain_db = -6.0}])), 0.5, 1.0)
	if absf(quiet / plain - 0.5012) > 0.01:
		return "-6 dB halves it: %f" % (quiet / plain)
	var faded := _mix(_arr([{loop = wav, bar = 0.0, bars = 2.0, fade_in_s = 0.5, fade_out_s = 0.5}]))
	if _rms(faded, 0.0, 0.1) > 0.25 * plain or absf(_rms(faded, 0.6, 0.9) / plain - 1.0) > 0.02 or _rms(faded, 1.4, 1.5) > 0.25 * plain:
		return "fades: start %f, middle %f, end %f of %f" % [_rms(faded, 0.0, 0.1), _rms(faded, 0.6, 0.9), _rms(faded, 1.4, 1.5), plain]
	var late := _mix(_arr([{loop = wav, bar = 0.0, bars = 2.0, start_s = 0.5}]))
	if _rms(late, 0.1, 0.9) < 0.1 or _rms(late, 1.05, 2.0) > 1e-4:
		return "start_s skips into the sound: a second is left"
	# Dragging the clip's left edge in by half a bar skips a second of it.
	var trimmed := _mix(_arr([{loop = wav, bar = 0.5, bars = 1.5, offset_bars = 0.5}]))
	if _rms(trimmed, 0.0, 0.99) > 1e-4 or _rms(trimmed, 1.05, 1.45) < 0.1 or _rms(trimmed, 1.55, 3.0) > 1e-4:
		return "a left-trimmed clip plays what was under it"
	return ""


func test_repeat() -> String:
	var wav := _wav("tone", 1.5)
	var a := _arr([{loop = wav, bar = 0.0, bars = 4.0, repeat = true}])
	var m := _mix(a)
	for k in 4:
		var t := k * 2.0
		if _rms(m, t + 0.1, t + 1.4) < 0.1 or _rms(m, t + 1.55, t + 1.95) > 1e-4:
			return "pass %d: on %f, gap %f" % [k, _rms(m, t + 0.1, t + 1.4), _rms(m, t + 1.55, t + 1.95)]
	if a.audio_loop(wav, {repeat = true}, 4.0).bars != 1:
		return "a 1.5 s sound repeats every bar at 120 bpm"
	return ""


func test_scene_cells_and_painting() -> String:
	var wav := _wav("long", 3.0)
	var a := _arr([])
	a.scenes = [{name = "s", bars = 0.0, clips = {"voice": wav}}]
	if a.scene_bars(0) != 2.0:
		return "a 3 s sound makes a 2-bar scene, got %s" % a.scene_bars(0)
	var m := _mix(a, "scenes")
	if _rms(m, 0.1, 2.9) < 0.1 or _rms(m, 3.05, 3.9) > 1e-4:
		return "the scene plays the sound"
	a.timeline = a.painted(0, 0.0, 4.0)
	if a.timeline.size() != 1 or not bool(a.timeline[0].get("repeat", false)) or String(a.timeline[0].loop) != wav:
		return "painted: %s" % [a.timeline]
	m = _mix(a)
	if _rms(m, 4.1, 6.9) < 0.1:
		return "painted over four bars, the sound plays twice"
	return ""


func test_a_clip_over_it_and_markers() -> String:
	var long := _wav("long6", 6.0)
	var blip := _wav("blip", 0.2, 880.0)
	# The blip's clip covers bar 2 (2 s to 4 s) of the long sound's.
	var a := _arr([{loop = long, bar = 0.0, bars = 4.0}, {loop = blip, bar = 1.0, bars = 1.0}])
	var m := _mix(a)
	if _rms(m, 0.1, 1.9) < 0.1:
		return "the long sound before the cover"
	if _rms(m, 2.3, 3.9) > 1e-3:
		return "stopped under the clip over it: %f" % _rms(m, 2.3, 3.9)
	if _rms(m, 4.1, 5.9) < 0.1 or _rms(m, 6.05, 8.0) > 1e-4:
		return "resumed after it, where it would have been: %f" % _rms(m, 4.1, 5.9)
	# A marker in the middle of a clip doesn't restart or break the sound.
	var b := _arr([{loop = long, bar = 0.0, bars = 3.0}])
	var whole := _mix(b)
	b.markers = [{name = "a", bar = 0.0}, {name = "b", bar = 1.0}, {name = "c", bar = 2.0}]
	var cut := _mix(b)
	var worst := 0.0
	for i in mini(whole.frames(), cut.frames()):
		worst = maxf(worst, absf(whole.l[i] - cut.l[i]))
	if worst > 1e-5 or absi(whole.frames() - cut.frames()) > 1:
		return "markers shouldn't change an audio clip: differs by %f" % worst
	return ""


func test_the_song_follows_clip_edits_and_saves() -> String:
	var wav := _wav("tone", 1.5)
	var a := _arr([{loop = wav, bar = 0.0, bars = 2.0}])
	var k := a.key()
	a.timeline[0]["gain_db"] = -3.0
	if a.key() == k:
		return "a clip's gain should change the arrangement's key"
	DirAccess.make_dir_recursive_absolute(OUT + "arrangements/")
	var path := OUT + "arrangements/a.tres"
	if ResourceSaver.save(a, path) != OK:
		return "saving"
	var back := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AKArrangement
	if back == null or String(back.timeline[0].loop) != wav or float(back.timeline[0].gain_db) != -3.0:
		return "loaded back: %s" % [back.timeline if back else null]
	if _rms(_mix(back), 0.2, 1.3) < 0.1:
		return "the saved arrangement plays the sound"
	# An AKSample resource works where a path does.
	var s := AKArrangement.sample_of(wav)
	if s == null or absf(s.seconds() - 1.5) > 0.001:
		return "sample_of a .wav"
	var c := _arr([{loop = s, bar = 0.0, bars = 2.0}])
	if _rms(_mix(c), 0.2, 1.3) < 0.1:
		return "an AKSample as a clip"
	return ""


func test_live_matches_the_bake() -> String:
	if not AKLive.available():
		return ""
	var long := _wav("long6", 6.0)
	var tone := _wav("tone", 1.5)
	var a := _arr([{loop = long, bar = 0.0, bars = 2.0, fade_in_s = 0.2, gain_db = -3.0}, {loop = tone, bar = 2.0, bars = 4.0, repeat = true}])
	a.tracks = [{name = "voice", send = 0.2, fx = [{type = "eq", low_db = 3.0, mid_db = 0.0, mid_hz = 700.0, high_db = -2.0}]}]
	a.markers = [{name = "a", bar = 0.0}, {name = "b", bar = 1.0}]
	a.master_fx = [{type = &"dcblock"}, {type = &"limit", ceiling_db = -1.0}]
	var lab := AKSequencerLab.new()
	lab.audio_output = false
	_tree().root.add_child(lab)
	lab.set_save_dir(OUT)
	lab.open_arrangement(a)
	lab.play_timeline(0.0)
	var n := roundi(12.0 * SR)
	var live := lab.live.render_playing(n)
	AKArrangement.clear_cache()
	var baked: AKBuffer = a.to_song("timeline").render().mix
	var se := 0.0
	var ss := 0.0
	for i in mini(n, mini(live.frames(), baked.frames())):
		var e := live.l[i] - baked.l[i]
		se += e * e
		ss += baked.l[i] * baked.l[i]
	var snr := 10.0 * log(ss / maxf(se, 1e-30)) / log(10.0)
	print("        audio clips: timeline live vs baked SNR %.1f dB" % snr)
	lab.stop()
	lab.queue_free()
	if snr < 90.0:
		return "live vs baked: SNR %.1f dB" % snr
	return ""


func test_the_sequencer_places_and_edits_audio_clips() -> String:
	var wav := _wav("placed", 3.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(wav.get_basename() + ".sample.tres"))
	var lab := AKSequencerLab.new()
	lab.audio_output = false
	_tree().root.add_child(lab)
	lab.set_save_dir(OUT)
	lab.arrangement.master_fx = []
	lab.set_tempo(120.0)
	lab.add_track("voice")
	# Dropping the file on the track: a clip as long as the sound in whole bars.
	var ci := lab.place_audio(wav, "voice", 2.0)
	var beside := wav.get_basename() + ".sample.tres"
	var err := ""
	if ci < 0 or lab.arrangement.timeline.size() != 1:
		err = "placing: %s" % [lab.arrangement.timeline]
	elif String(lab.arrangement.timeline[ci].loop) != wav and String(lab.arrangement.timeline[ci].loop) != beside:
		err = "the clip holds the sound: %s" % lab.arrangement.timeline[ci].loop
	elif float(lab.arrangement.timeline[ci].bars) != 2.0 or float(lab.arrangement.timeline[ci].bar) != 2.0:
		err = "3 s at 120 bpm is a 2-bar clip at bar 3: %s" % [lab.arrangement.timeline[ci]]
	if err == "":
		# Picked in the Sounds list, then a click on the track (what the view does).
		lab.pick_sound(wav)
		if lab.timeline_view.pending_loop == "":
			err = "picking a sound arms it for placing"
		else:
			lab.timeline_view.place_clip("voice", lab.timeline_view.pending_loop, 6.0)
			lab.scenes_view.set_cell(0, lab.arrangement.track_index("voice"), lab.scenes_view.pending_loop)
	if err == "":
		lab.timeline_view.selected_clip = 0
		lab.timeline_view.selection_changed.emit()
		if not lab._audio_row.visible:
			err = "the audio controls show for an audio clip"
	if err == "":
		(lab._audio_ctl["gain_db"] as SpinBox).value = -6.0
		(lab._audio_ctl["repeat"] as CheckBox).button_pressed = true
		var c: Dictionary = lab.arrangement.timeline[0]
		if float(c.get("gain_db", 0.0)) != -6.0 or not bool(c.get("repeat", false)):
			err = "the controls edit the clip: %s" % [c]
		lab.undo_last()
		if bool(lab.arrangement.timeline[0].get("repeat", false)):
			err = "undo takes the last edit back"
	if err == "":
		var m: AKBuffer = lab.arrangement.to_song("timeline").render().mix
		if _rms(m, 0.0, 3.9) > 1e-4 or _rms(m, 4.2, 6.8) < 0.05 or _rms(m, 12.2, 14.8) < 0.1:
			err = "the timeline plays both clips: %f %f %f" % [_rms(m, 0.0, 3.9), _rms(m, 4.2, 6.8), _rms(m, 12.2, 14.8)]
		elif absf(_rms(m, 4.2, 6.8) / _rms(m, 12.2, 14.8) - 0.5012) > 0.02:
			err = "the first clip is 6 dB down"
		elif _rms(lab.arrangement.to_song("scenes").render().mix, 0.2, 2.8) < 0.1:
			err = "the scene cell plays the sound"
	if err == "":
		lab.arrangement.resource_name = "audio_clip_test"
		var wavout := lab.bake()
		var f := AKAudioFile.read(wavout)
		if f.error != "" or f.data.size() < 14 * SR:
			err = "bake: %s, %d frames" % [f.error, f.data.size()]
	lab.stop()
	lab.queue_free()
	return err
