# SPDX-License-Identifier: Apache-2.0
# Render drum patterns to WAVs, to hear them without the editor:
#
#   godot --headless --path . -s res://addons/audio_kit/tools/patterns_listen.gd -- \
#       [--pattern "Boom bap"] [--style breaks] [--kits punch,boom] \
#       [--root D:/12_library/gak/processed_drums --machine "Roland TR-808"] [--bars 4] [--out out/patterns]
#
# Every pattern matching --pattern (words in its name, style or tags) and --style is rendered
# on each kit: the shipped kits named by --kits (default punch), and with --root every kit of
# the drum library whose name or machine contains --machine (at most --max, default 4). Each
# plays --bars bars (default 4) at its own tempo. A line per render says what was left out.
extends SceneTree


func _init() -> void:
	var a := _args()
	var out := String(a.get("out", "out/patterns"))
	DirAccess.make_dir_recursive_absolute(out)
	var lib := AKDrumPatterns.new()
	lib.load_all()
	for p in lib.problems:
		print("problem: ", p)
	var kits: Array[AKKit] = []
	for k in String(a.get("kits", "punch")).split(",", false):
		kits.append(AKLibrary.kit(k.strip_edges()))
	if a.has("root"):
		var drums := AKDrumLibrary.new()
		drums.roots = PackedStringArray([String(a.root)])
		drums.user_path = "user://patterns_listen_user.json"
		drums.load_all()
		var found := drums.filter({type = "kit", query = String(a.get("machine", ""))})
		for e: Dictionary in found.slice(0, int(a.get("max", 4))):
			kits.append(drums.kit(e))
	var bars := int(a.get("bars", 4))
	var n := 0
	for p in lib.filter(String(a.get("pattern", "")), String(a.get("style", ""))):
		for kit in kits:
			if kit == null:
				continue
			var loop := p.to_loop(kit)
			var song := AKSong.new()
			song.tempo = AKTempoMap.make(p.bpm if p.bpm > 0.0 else 120.0, p.beats_per_bar)
			var total := maxi(bars, p.bars)
			song.sections = [{name = "a", bars = total, patterns = [loop.to_pattern(float(total * p.beats_per_bar))]}]
			song.master_fx = [{type = &"dcblock"}, {type = &"limit", ceiling_db = -1.0}]
			var buf: AKBuffer = song.render().mix
			var file := "%s/%s__%s.wav" % [out, p.file_name(), String(kit.resource_name).validate_filename().replace(" ", "_")]
			buf.save_wav(file)
			var lacks := p.missing(kit)
			print("%s  %d notes, peak %.2f%s" % [file, loop.notes.size(), buf.peak(), "  (no %s)" % ", ".join(lacks) if not lacks.is_empty() else ""])
			n += 1
	print("%d renders in %s" % [n, out])
	quit()


func _args() -> Dictionary:
	var out := {}
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if args[i].begins_with("--") and i + 1 < args.size():
			out[args[i].substr(2)] = args[i + 1]
			i += 1
		i += 1
	return out
