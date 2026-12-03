# SPDX-License-Identifier: Apache-2.0
@tool
## Plays patches from a MIDI keyboard (or from code): MIDI in, sound out.
##
##   var r := AKMidiRouter.new()
##   r.patch = load("res://addons/audio_kit/patches/saw_lead.tres")
##   add_child(r)                 # opens the MIDI inputs and starts listening
##   r.note_on(60, 0.8)           # or play it from code / an on-screen keyboard
##
## Every channel gets its own AKSynthStream on an AudioStreamPlayer (on
## `bus`), so the sound goes through Godot's mixer like any other. Notes,
## velocity, pitch bend, the mod wheel (CC 1), the sustain pedal (CC 64),
## channel pressure and all-notes-off (CC 120/123) reach the engine.
## Program changes pick the bank's patch for the program when `bank` is set.
## Channel 10 plays the bank's drum recipes, rendered once: with the native core
## through an AKHitStream (each hit at the next mix, to the sample, with no added
## latency; a choke group's hit fades the group's ringing hits over
## AK.CHOKE_FADE_S, as a bake does), without it through an AudioStreamPolyphonic
## (a choke stops the group's hits without the bake's fade). Melodic channels
## need the native core.
class_name AKMidiRouter
extends Node

signal note_started(channel: int, note: int, velocity: float)
signal note_stopped(channel: int, note: int)
signal controller_changed(channel: int, number: int, value: int)

## The patch every melodic channel plays unless `channel_patches` names one.
@export var patch: AKPatch:
	set(v):
		patch = v
		for ch in _synths:
			if not channel_patches.has(ch + 1):
				_apply_patch(ch)
## Channel (1-16) -> AKPatch or path, overriding `patch`.
@export var channel_patches: Dictionary = {}
## For program changes and channel 10 drums. Empty: the shipped GM bank.
@export var bank: AKBank
## Follow program changes (pick the bank's patch for the program).
@export var follow_program_changes := true
## Ignore the channel: every note plays `patch` on one synth.
@export var omni := true
## Godot bus the sound goes to.
@export var bus: StringName = &"Master"
@export var volume_db := 0.0
## Call OS.open_midi_inputs() when added to the tree.
@export var open_inputs := true
## Velocity response: 1 linear, below 1 lifts soft playing, above 1 needs more force.
@export_range(0.2, 3.0) var velocity_curve := 1.0
## Listen to InputEventMIDI (off: only note_on()/note_off() from code).
@export var listen := true
## Channel 10's hits sounding at once; past it the oldest fades out (natively) or is dropped.
@export_range(1, 128) var drum_polyphony := 32

var _synths := {}   # channel (0-15) -> AKSynthStream
var _players := {}  # channel -> AudioStreamPlayer
var _drums: AudioStreamPlayer
## Channel 10's AKHitStream (with the native core, once a drum has played), else null.
var drum_stream: Object
## Channel 10: how many strengths each drum is rendered at (drums whose recipe binds intensity; the level follows
## the velocity between them) and how many takes of each, so quick hits don't repeat.
const DRUM_STRENGTHS := 5
const DRUM_TAKES := 2
## Without the native core a hit takes a second or more to render, so there are fewer: two strengths, one take.
const DRUM_STRENGTHS_GDSCRIPT := 2
var _drum_cache := {}  # [recipe, strength, take] -> its buffer id in drum_stream, or its baked AudioStreamWAV
var _drum_last := {}   # recipe -> the take it last played
var _choke_groups := {}  # choke group name -> its number in drum_stream (from 1)
## Fallback: choke group -> the AudioStreamPolyphonic stream ids its last hit plays on.
var _choke_ids := {}
var _sounding := {}  # "ch:note" -> true


func _ready() -> void:
	if open_inputs and listen:
		OS.open_midi_inputs()
	set_process_input(listen)


func _exit_tree() -> void:
	for ch in _synths:
		_synths[ch].call(&"panic")


## The MIDI inputs the OS reports.
static func devices() -> PackedStringArray:
	return OS.get_connected_midi_inputs()


func _input(event: InputEvent) -> void:
	if listen and event is InputEventMIDI:
		handle(event as InputEventMIDI)


## Handle one MIDI event (what _input does; call it with your own events).
func handle(e: InputEventMIDI) -> void:
	var ch := e.channel
	match e.message:
		MIDI_MESSAGE_NOTE_ON:
			if e.velocity > 0:
				note_on(e.pitch, float(e.velocity) / 127.0, ch + 1)
			else:
				note_off(e.pitch, ch + 1)
		MIDI_MESSAGE_NOTE_OFF:
			note_off(e.pitch, ch + 1)
		MIDI_MESSAGE_PITCH_BEND:
			# Godot puts the 14-bit bend value (0..16383, 8192 = centre) in `pitch`.
			_synth_call(ch, &"set_bend", [clampf((e.pitch - 8192) / 8192.0, -1.0, 1.0)])
		MIDI_MESSAGE_CHANNEL_PRESSURE:
			_synth_call(ch, &"set_aftertouch", [e.pressure / 127.0])
		MIDI_MESSAGE_CONTROL_CHANGE:
			controller(e.controller_number, e.controller_value, ch + 1)
		MIDI_MESSAGE_PROGRAM_CHANGE:
			program_change(e.instrument, ch + 1)


## Start a note (velocity 0..1) on `channel` 1-16.
func note_on(note: int, velocity := 0.8, channel := 1) -> void:
	var ch := clampi(channel, 1, 16) - 1
	var v := pow(clampf(velocity, 0.0, 1.0), velocity_curve)
	_sounding["%d:%d" % [ch, note]] = true
	note_started.emit(ch + 1, note, v)
	if ch == 9 and not omni:
		_drum(note, v)
		return
	_synth_call(ch, &"note_on", [float(note), v])


func note_off(note: int, channel := 1) -> void:
	var ch := clampi(channel, 1, 16) - 1
	_sounding.erase("%d:%d" % [ch, note])
	note_stopped.emit(ch + 1, note)
	if ch == 9 and not omni:
		return
	_synth_call(ch, &"note_off", [float(note)])


## A control change: 1 mod wheel, 64 sustain, 120/123 all notes off, 7 volume.
func controller(number: int, value: int, channel := 1) -> void:
	var ch := clampi(channel, 1, 16) - 1
	controller_changed.emit(ch + 1, number, value)
	match number:
		1: _synth_call(ch, &"set_mod_wheel", [value / 127.0])
		64: _synth_call(ch, &"set_sustain", [value >= 64])
		120, 123: _synth_call(ch, &"all_notes_off", [])
		7:
			var p: AudioStreamPlayer = _players.get(_key(ch))
			if p:
				p.volume_db = volume_db + (40.0 * log(maxf(1.0, value) / 127.0) / log(10.0) if value < 127 else 0.0)


func program_change(program: int, channel := 1) -> void:
	if not follow_program_changes:
		return
	var ch := clampi(channel, 1, 16) - 1
	var b := _bank()
	if b == null or ch == 9:
		return
	var p := b.patch_for(program)
	if p:
		channel_patches[_key(ch) + 1] = p
		_apply_patch(_key(ch))


func set_sustain(down: bool, channel := 1) -> void:
	controller(64, 127 if down else 0, channel)


func all_notes_off() -> void:
	for ch in _synths:
		_synths[ch].call(&"all_notes_off")
	# Tell listeners (an on-screen keyboard's lit keys) that these stopped.
	var held := _sounding.keys()
	_sounding.clear()
	for k: String in held:
		var parts := k.split(":")
		note_stopped.emit(parts[0].to_int() + 1, parts[1].to_int())


## Notes held now, as "channel:note" keys.
func sounding() -> Array:
	return _sounding.keys()


## The live synth for `channel` (1-16; with omni, channel 1's), made on first use.
func synth(channel := 1) -> Object:
	return _ensure(_key(clampi(channel, 1, 16) - 1))


# ------------------------------------------------------------------ inside

func _key(ch: int) -> int:
	return 0 if omni else ch


func _synth_call(ch: int, method: StringName, args: Array) -> void:
	var s := _ensure(_key(ch))
	if s:
		s.callv(method, args)


func _ensure(ch: int) -> Object:
	if _synths.has(ch):
		return _synths[ch]
	if not AKSynth.available():
		push_warning("AKMidiRouter: playing patches live needs the native core (native/README.md)")
		return null
	var s: Object = ClassDB.instantiate(&"AKSynthStream")
	_synths[ch] = s
	_apply_patch(ch)
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = bus
	p.volume_db = volume_db
	add_child(p)
	_players[ch] = p
	if p.is_inside_tree():
		p.play()
	return s


func _apply_patch(ch: int) -> void:
	var s: Object = _synths.get(ch)
	if s == null:
		return
	var v: Variant = channel_patches.get(ch + 1, patch)
	var pt: AKPatch = v if v is AKPatch else (load(String(v)) if (v is String and ResourceLoader.exists(v)) else patch)
	if pt == null:
		pt = AKPatch.new()
	s.set(&"patch", pt)


func _bank() -> AKBank:
	if bank == null:
		bank = AKGeneralMidi.default_bank()
	return bank


## Whether channel 10 plays through the native AKHitStream (exact choke fades), decided when the
## first drum plays: the native core is built and AKDsp.native_enabled.
static func native_drums_available() -> bool:
	return AKDsp.native_enabled and ClassDB.class_exists(&"AKHitStream")


## The bake a hit plays: which strength and take, and the gain that makes up the rest of its velocity. A recipe that
## doesn't bind intensity has one bake, scaled.
func _drum_shot(recipe: AKRecipe, vel: float) -> Dictionary:
	vel = maxf(vel, 1e-3)
	if not (recipe.bind.has("intensity") or recipe.bind.has(&"intensity")):
		return {strength = 1.0, take = 0, gain = vel}
	var steps := _drum_strengths()
	var s := ceilf(clampf(vel, 0.0, 1.0) * steps) / steps
	var takes := _drum_takes(recipe)
	var take := (int(_drum_last.get(recipe, -1)) + 1) % takes
	_drum_last[recipe] = take
	return {strength = s, take = take, gain = vel / s}


func _drum_strengths() -> int:
	return DRUM_STRENGTHS if drum_stream != null else DRUM_STRENGTHS_GDSCRIPT


func _drum_takes(recipe: AKRecipe) -> int:
	return mini(DRUM_TAKES, maxi(1, recipe.round_robin)) if drum_stream != null else 1


## A drum's bake, made the first time it is needed.
func _drum_buffer(recipe: AKRecipe, strength: float, take: int) -> Variant:
	var key := [recipe, strength, take]
	if not _drum_cache.has(key):
		if drum_stream != null:
			var buf := AK.render(recipe, strength, {}, take)
			_drum_cache[key] = drum_stream.call(&"add_buffer", buf.l, buf.r)
		else:
			_drum_cache[key] = AK.bake(recipe, strength, {}, take)
	return _drum_cache[key]


## Render drums before they are played, so none is made during a tune: `notes` (empty: the whole GM map) at
## every strength and take. Takes a few seconds for the whole kit; call it while loading.
func prepare_drums(notes: Array = []) -> void:
	var b := _bank()
	if b == null:
		return
	_drum_player()
	for n: int in (notes if not notes.is_empty() else range(35, 82)):
		var r: Variant = b.drum_for(n).get("recipe")
		var recipe: AKRecipe = r if r is AKRecipe else (load(String(r)) if (r is String and ResourceLoader.exists(r)) else null)
		if recipe == null:
			continue
		var bound := recipe.bind.has("intensity") or recipe.bind.has(&"intensity")
		for s in _drum_strengths() if bound else 1:
			for t in _drum_takes(recipe) if bound else 1:
				_drum_buffer(recipe, float(s + 1) / _drum_strengths() if bound else 1.0, t)


## Channel 10's player (made by the first drum), or null.
func drum_player() -> AudioStreamPlayer:
	return _drums


func _drum_player() -> void:
	if _drums != null:
		return
	_drums = AudioStreamPlayer.new()
	if native_drums_available():
		drum_stream = ClassDB.instantiate(&"AKHitStream")
		drum_stream.set(&"sample_rate", AK.sample_rate)
		drum_stream.set(&"voice_limit", drum_polyphony)
		_drums.stream = drum_stream
	else:
		_drums.stream = AudioStreamPolyphonic.new()
		(_drums.stream as AudioStreamPolyphonic).polyphony = drum_polyphony
	_drums.bus = bus
	add_child(_drums)
	if _drums.is_inside_tree():
		_drums.play()


func _drum(note: int, vel: float) -> void:
	var b := _bank()
	if b == null:
		return
	var d := b.drum_for(note)
	var r: Variant = d.get("recipe")
	var recipe: AKRecipe = r if r is AKRecipe else (load(String(r)) if (r is String and ResourceLoader.exists(r)) else null)
	if recipe == null:
		return
	_drum_player()
	var shot := _drum_shot(recipe, vel)
	var gain := db_to_linear(volume_db) * float(shot.gain)
	var g := String(d.get("choke", ""))
	if drum_stream != null:
		var id: Variant = _drum_buffer(recipe, float(shot.strength), int(shot.take))
		var group := 0
		if g != "":
			if not _choke_groups.has(g):
				_choke_groups[g] = _choke_groups.size() + 1
			group = _choke_groups[g]
		# A choke group (the hats ...): this hit fades out the group's hits still ringing.
		drum_stream.call(&"trigger", id, gain, 0.0, group, 0.0)
		return
	var wav: AudioStreamWAV = _drum_buffer(recipe, float(shot.strength), int(shot.take))
	var pb := _drums.get_stream_playback() as AudioStreamPlaybackPolyphonic
	if pb:
		# A choke group: this hit stops the group's sounds still ringing (no fade without the core).
		if g != "":
			for sid: int in _choke_ids.get(g, []):
				pb.stop_stream(sid)
		var sid := pb.play_stream(wav, 0.0, linear_to_db(gain))
		if g != "":
			_choke_ids[g] = [sid]
