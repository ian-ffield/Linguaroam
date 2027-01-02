# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Tests of speaking and listening (scripts/autoload/voice.gd) with stand-ins for Piper and whisper.cpp: two small shell
## scripts, so neither program, a speaker nor a microphone is needed. Run by tools/test_voice.py, which gives it a
## temporary folder:
##   godot --headless --path . --script res://tests/voice_test.gd -- --dir=/abs/folder/
extends SceneTree

const SLOW := 0.4          # seconds the stand-ins take
var passed := 0
var failed := 0
var dir := ""
var voice: Node
var settings: Node
var heard: Array = []       # what transcription_ready reported
var finished := 0


func _initialize() -> void:
	await process_frame      # the autoloads exist from the first frame
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		print("FAIL: --dir is missing")
		quit(1)
		return
	voice = root.get_node("Voice")
	settings = root.get_node("Settings")
	root.get_node("Content").load_language("sv")
	root.get_node("Learner").load_state()
	_make_stand_ins()
	voice.setup()
	voice.transcription_ready.connect(func(text, ok, _m): heard.append([text, ok]))
	voice.speaking_finished.connect(func(): finished += 1)
	_test_wav()
	_test_who_speaks()
	_test_volume()
	await _test_piper()
	await _test_whisper()
	await _test_windows()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: " + what)


func put(name_: String, text: String) -> String:
	var f := FileAccess.open(dir + name_, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	OS.execute("chmod", ["+x", dir + name_])
	return dir + name_


func said() -> String:
	return FileAccess.get_file_as_string(dir + "said.txt")


func tone(rate: int, stereo: bool, seconds: float) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = stereo
	var pcm := PackedByteArray()
	pcm.resize(int(rate * seconds) * (4 if stereo else 2))
	for i in pcm.size() / 2:
		pcm.encode_s16(i * 2, (3000 if i % 2 == 0 else 1000) if stereo else 2000)
	wav.data = pcm
	return wav


func _make_stand_ins() -> void:
	var f := FileAccess.open(dir + "sample.wav", FileAccess.WRITE)
	f.store_buffer(voice.to_wav_16k_mono(tone(16000, false, 2.0)))
	f.close()
	settings.set_value("piper_path", put("piper", """#!/bin/sh
here=$(dirname "$0")
while read -r line; do
	out=$(printf '%%s' "$line" | sed 's/.*"output_file":"\\([^"]*\\)".*/\\1/')
	sleep %.1f
	echo "$line" >> "$here/said.txt"
	case "$line" in *broken*) ;; *) cp "$here/sample.wav" "$out" ;; esac
done
""" % SLOW))
	settings.set_value("piper_model", put("model.onnx", ""))
	settings.set_value("whisper_path", put("whisper", "#!/bin/sh\nsleep %.1f\ncat \"$(dirname \"$0\")/reply.txt\"\nexit $(cat \"$(dirname \"$0\")/code.txt\")\n" % SLOW))
	settings.set_value("whisper_model", put("model.bin", ""))
	put("code.txt", "0")
	put("reply.txt", " Hej på dig! [BLANK_AUDIO]\n")


func _test_wav() -> void:
	for c in [[44100, true], [48000, true], [48000, false], [16000, false]]:
		var wav: PackedByteArray = voice.to_wav_16k_mono(tone(c[0], c[1], 0.5))
		var what := "%d Hz %s" % [c[0], "stereo" if c[1] else "mono"]
		check(wav.slice(0, 4).get_string_from_ascii() == "RIFF" and wav.slice(8, 15).get_string_from_ascii() == "WAVEfmt", what + ": it is a WAV file")
		check(wav.decode_u16(22) == 1 and wav.decode_u32(24) == 16000 and wav.decode_u16(34) == 16, what + ": one channel, 16 kHz, 16 bits")
		check(wav.decode_u32(4) == wav.size() - 8 and wav.decode_u32(40) == wav.size() - 44, what + ": the sizes in the header are right")
		check(absi(wav.size() - 44 - 16000) <= 4, what + ": half a second stays half a second")
		check(wav.decode_s16(44) == 2000 and wav.decode_s16(wav.size() - 2) == 2000, what + ": the two channels are averaged")


func _test_who_speaks() -> void:
	check(voice.speakable(" Hej ") == "Hej." and voice.speakable("Hej!") == "Hej!" and voice.speakable("") == "", "a sentence ends with a full stop")
	var used := {}
	for id in ["astrid", "maja", "linnea", "sanna", "karin", "eva", "elsa", "fatima", "ingrid", "annika"]:
		var v: String = voice._voice_id({"id": id}, "f")
		check(v in voice.FEMALE_VOICES and v == voice._voice_id({"id": id}, "f"), id + " always has the same female voice")
		used[v] = true
	check(used.size() > 1, "the women do not all sound the same")
	check(voice._voice_id({}, "m") in voice.MALE_VOICES, "a man without an id has a male voice")
	check(voice._pitch_for({"gender": "m", "pitch": 5.0}) <= 1.1 * float(settings.get_value("male_pitch")) + 0.001, "a man's voice stays a man's voice")


func _test_volume() -> void:
	check(settings.db(1.0) == 0.0 and settings.db(0.0) <= -80.0, "full volume is 0 dB, and volume 0 is silence")
	settings.set_value("voice_volume", 0.0)
	voice._play_file(dir + "sample.wav")
	check(voice._player.volume_db <= -80.0, "no voice is heard at volume 0 (%.0f dB)" % voice._player.volume_db)
	settings.set_value("voice_volume", 1.0)
	voice.stop()


func wait_until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if done.call():
			return true
		await process_frame
	return done.call()


func _test_piper() -> void:
	check(voice.piper_ready(), "the stand-in for Piper is found")
	voice._player.stream = null
	voice.speak("En mening utan inspelning")
	check(voice.speaking, "the voice speaks")
	check(await wait_until(func(): return voice._player.playing, 5.0), "what Piper made is played")
	check(said().contains("En mening utan inspelning."), "Piper gets the sentence, with a full stop")
	# a new sentence while Piper works on the last one: the game goes on, and only the new one is heard
	voice.stop()
	voice._player.stream = null
	voice.speak("Den första meningen")
	await process_frame
	var t := Time.get_ticks_msec()
	voice.speak("Den andra meningen")
	check(Time.get_ticks_msec() - t < 100, "a new sentence does not stop the game (%d ms)" % (Time.get_ticks_msec() - t))
	var at_second := [false]
	check(await wait_until(func():
		at_second[0] = said().contains("andra")
		return voice._player.playing, 5.0), "the new sentence is played")
	check(at_second[0], "the old sentence is not played first")
	# leaving the talk while Piper works
	voice.stop()
	voice._player.stream = null
	voice.speak("Ett svar du aldrig hör")
	await process_frame
	voice.stop()
	await create_timer(SLOW + 0.5).timeout
	check(not voice._player.playing and not voice.speaking, "nothing is said after you have left")
	finished = 0
	voice.speak("broken")
	check(await wait_until(func(): return finished > 0, 5.0) and not voice.speaking, "when Piper fails the talk goes on")


func _test_whisper() -> void:
	check(voice.stt_ready(), "the stand-in for whisper.cpp is found")
	heard.clear()
	_listen()
	check(await wait_until(func(): return not heard.is_empty(), 5.0) and heard[0] == ["Hej på dig!", true], "what you say is written down: %s" % [heard])
	heard.clear()
	put("code.txt", "3")
	_listen()
	check(await wait_until(func(): return not heard.is_empty(), 5.0) and heard[0][1] == false, "a failure is reported")
	put("code.txt", "0")
	heard.clear()
	_listen()
	await process_frame
	voice.cancel_recording()
	await create_timer(SLOW + 0.5).timeout
	check(heard.is_empty(), "what you said before leaving is not sent to the next person")
	check(voice.start_recording() and voice.recording, "the microphone starts")
	voice.cancel_recording()
	check(not voice.recording and not voice._mic.playing, "the microphone stops")


## As stop_and_transcribe does once it has a recording.
func _listen() -> void:
	voice.transcribe(tone(48000, true, 0.5))


## The microphone is off when the window you spoke in is closed.
func _test_windows() -> void:
	for file in ["review_window", "classroom_window", "conversation_panel"]:
		var ui: Node = load("res://scripts/ui/%s.gd" % file).new()
		root.add_child(ui)
		ui.visible = true
		await process_frame
		var button: Button = ui.get("_speak") if ui.get("_speak") != null else ui.get("_speak_btn")
		var before := button.text
		button.pressed.emit()
		check(voice.recording and button.text != before, file + ": the button starts the microphone")
		if file == "conversation_panel":
			ui._close()
		else:
			var esc := InputEventAction.new()
			esc.action = "ui_cancel"
			esc.pressed = true
			ui._input(esc)
		check(not ui.visible and not voice.recording, file + ": closing it stops the microphone")
		check(button.text == before and not button.disabled, file + ": the button is ready for next time (it says «%s»)" % button.text)
		voice.cancel_recording()
		ui.queue_free()
		await process_frame
