# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Voice output (text-to-speech) and voice input (speech-to-text). Fully offline.
##
## Speaking, best first:
##   0. Built-in recordings: every fixed line in the game is pre-rendered with
##      Piper by tools/build_voice_pack.py into assets/voice/<lang>/ and ships
##      inside the app, so natural voices work on every device with no download.
##   1. Piper (MIT) neural voices: natural sounding; speed changes keep the pitch.
##      Install from View > Install natural voices (one click on Linux).
##   2. The operating system's voice (speech-dispatcher/espeak-ng on Linux,
##      SAPI on Windows, AVSpeech on macOS/iOS, Android TTS).
## Male and female voices:
##   Every speaker has a "voice" = {gender: "m"/"f", pitch: 0.9..1.1, id: a name or id}. The built-in
##   recordings have ten Kokoro Swedish voices, six male and four female. Each speaker keeps the same one,
##   chosen by a hash of its id, so a character always sounds the same.
##   Without them, female speakers use the female Piper model if one is installed.
##   Otherwise the male voice is rendered a bit slower and played back faster (like
##   a tape), which raises the pitch cleanly, without the metallic sound of a digital
##   pitch-shifter. The pitch-shifter is only used when you change the speed.
## Listening:
##   whisper.cpp (MIT) runs on your computer. The recording never leaves it.
extends Node

signal speaking_started
signal speaking_finished
signal transcription_ready(text: String, ok: bool, message: String)

const VOICE_BUS := "Voice"
## Female lines in voice packs are rendered this much slower, then played back
## this much faster: higher voice, normal speed.
const FEMALE_STRETCH := 1.25
const USER_PACK := "user://voice_pack_v2"   # v2: sentences end with punctuation (no trailing "a")
## The built-in voices (tools/build_voice_pack.py). Keep these lists in step with that script.
const MALE_VOICES := ["viktor", "bjorn", "lars", "nils", "anton", "oskar"]
const FEMALE_VOICES := ["alice", "elsa", "ebba", "stina"]

var engine_name := "none"
var stt_name := "none"
var recording := false
var speaking := false
var _player: AudioStreamPlayer
var _pitch_fx: AudioEffectPitchShift
var _system_voice := ""
var _record_effect: AudioEffectRecord
var _mic: AudioStreamPlayer
var _tts_thread: Thread
var _stt_thread: Thread
var _warned_no_voice := false
var _pending_pitch := 1.0
var _pending_text := ""
var _pending_rate := 1.0
var _speech_id := 0          # goes up with each speech and each stop: what Piper made for an earlier number is not played
var _piper_next: Array = []  # the speech Piper makes when it is done with the one it is on (the arguments of _piper_job)
var _listen_id := 0          # the same for listening: an answer to an earlier number is not reported
var _gain := 1.0            # how loud this speech is, 0 to 1 (an announcement from far away is quieter)
var library_count := 0
var _lib_cache := {}


func setup() -> void:
	_setup_voice_bus()
	_player = AudioStreamPlayer.new()
	_player.bus = VOICE_BUS
	add_child(_player)
	_player.finished.connect(_on_finished)
	_setup_recording()
	setup_engines()


## (Re)detects the voice and speech-recognition engines. Safe to call again
## after the paths in Settings change.
func setup_engines() -> void:
	_system_voice = ""
	var lang: String = Content.lang
	library_count = _count_library()
	if library_count > 0:
		Log.ok("Voice: %d built-in natural recordings for %s." % [library_count, lang])
	else:
		Log.info("Voice: no built-in recordings yet (run tools/build_voice_pack.py to add them).")
	if piper_ready():
		engine_name = "Piper (%s%s)" % [String(Settings.get_value("piper_model")).get_file(),
			", female: " + String(Settings.get_value("piper_model_female")).get_file() if _female_model() != "" else ", female = pitch-shifted"]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://tts_cache"))
		Log.ok("Voice: " + engine_name)
	else:
		var voices := DisplayServer.tts_get_voices_for_language(lang.split("-")[0])
		if voices.size() > 0:
			_system_voice = voices[0]
			engine_name = "System voice (%s)" % _system_voice
			Log.ok("Voice: " + engine_name + ". For a natural voice use View > Install natural voices.")
			DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, _on_utterance_end)
		else:
			engine_name = "none"
			Log.warn("Voice: no voice found for '%s'. Text will still be shown. Use View > Install natural voices." % lang)

	if stt_ready():
		stt_name = "whisper.cpp (%s)" % String(Settings.get_value("whisper_model")).get_file()
		Log.ok("Speech recognition: " + stt_name)
	else:
		stt_name = "not set up (type your answers)"
		Log.warn("Speech recognition: not set up. You can type answers. See Help > Voice setup to enable speaking.")


func _setup_voice_bus() -> void:
	var idx := AudioServer.get_bus_index(VOICE_BUS)
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, VOICE_BUS)
		AudioServer.set_bus_send(idx, "Master")
		var fx := AudioEffectPitchShift.new()
		fx.oversampling = 4
		fx.fft_size = AudioEffectPitchShift.FFT_SIZE_2048
		AudioServer.add_bus_effect(idx, fx)
		# A megaphone: only the middle of the voice gets through, with a little crackle. Off unless
		# an announcement asks for it (speak with {"megaphone": true}).
		var band := AudioEffectBandPassFilter.new()
		band.cutoff_hz = 1300.0
		band.resonance = 0.6
		AudioServer.add_bus_effect(idx, band)
		var crackle := AudioEffectDistortion.new()
		crackle.mode = AudioEffectDistortion.MODE_ATAN
		crackle.drive = 0.3
		AudioServer.add_bus_effect(idx, crackle)
		AudioServer.set_bus_effect_enabled(idx, 1, false)
		AudioServer.set_bus_effect_enabled(idx, 2, false)
		# Tone shaping (0.9.52), last in the chain so the megaphone's effect numbers do not move:
		# less boxiness and rumble, a little more presence and air, so the voice sounds less flat.
		var eq := AudioEffectEQ6.new()
		eq.set_band_gain_db(0, -6.0)   # 32 Hz: rumble
		eq.set_band_gain_db(1, -2.0)   # 100 Hz
		eq.set_band_gain_db(2, -2.0)   # 320 Hz: boxy
		eq.set_band_gain_db(3, 0.0)    # 1 kHz
		eq.set_band_gain_db(4, 2.5)    # 3.2 kHz: presence, clear consonants
		eq.set_band_gain_db(5, 1.5)    # 10 kHz: air
		AudioServer.add_bus_effect(idx, eq)
	_pitch_fx = AudioServer.get_bus_effect(idx, 0) as AudioEffectPitchShift


## Switches the megaphone filter on or off (effects 1 and 2 of the voice bus).
func _set_megaphone(on: bool) -> void:
	var idx := AudioServer.get_bus_index(VOICE_BUS)
	if idx < 0 or AudioServer.get_bus_effect_count(idx) < 3:
		return
	AudioServer.set_bus_effect_enabled(idx, 1, on)
	AudioServer.set_bus_effect_enabled(idx, 2, on)


## The digital pitch-shifter is only switched on when it is really needed.
func _set_shift(amount: float) -> void:
	var idx := AudioServer.get_bus_index(VOICE_BUS)
	var on := absf(amount - 1.0) > 0.01
	AudioServer.set_bus_effect_enabled(idx, 0, on)
	_pitch_fx.pitch_scale = amount if on else 1.0


func _on_utterance_end(_id: int) -> void:
	_on_finished()


func _on_finished() -> void:
	speaking = false
	speaking_finished.emit()


func piper_ready() -> bool:
	if OS.has_feature("windows") or OS.has_feature("mobile"):
		return false
	if not ClassDB.class_has_method("AudioStreamWAV", "load_from_file"):
		return false
	if String(Settings.get_value("piper_path")) == "":
		return false
	return FileAccess.file_exists(String(Settings.get_value("piper_path"))) and FileAccess.file_exists(String(Settings.get_value("piper_model")))


func stt_ready() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		return false
	return FileAccess.file_exists(String(Settings.get_value("whisper_path"))) and FileAccess.file_exists(String(Settings.get_value("whisper_model")))


func has_voice() -> bool:
	return engine_name != "none" or library_count > 0


func _count_library() -> int:
	_lib_cache.clear()
	var n := 0
	var d := DirAccess.open("res://assets/voice/%s" % Content.lang)
	if d:
		for f in d.get_files():
			if f.ends_with(".wav.import") or f.ends_with(".ogg.import"):
				n += 1
	var u := DirAccess.open("%s/%s" % [USER_PACK, Content.lang])
	if u:
		for f in u.get_files():
			if f.ends_with(".wav"):
				n += 1
	return n


## Built-in recording for this exact text and voice, or null. voice_id is one of MALE_VOICES or FEMALE_VOICES.
## If that voice has no recording for this text, another voice of the same gender is used.
func _library_stream(text: String, gender: String, voice_id: String = "") -> AudioStream:
	if library_count == 0:
		return null
	var key := text.strip_edges().md5_text()
	var base := "res://assets/voice/%s/%s" % [Content.lang, key]
	var ck: String = key + "__" + voice_id
	if _lib_cache.has(ck):
		_library_had_female = gender == "f"
		return _lib_cache[ck]
	var candidates: Array = [voice_id] + (FEMALE_VOICES if gender == "f" else MALE_VOICES)
	for vid in candidates:
		for ext in [".ogg", ".wav"]:
			var path := "%s__%s%s" % [base, vid, ext]
			if ResourceLoader.exists(path):
				var st: AudioStream = load(path)
				_lib_cache[ck] = st
				_library_had_female = gender == "f"
				return st
	return _user_library(text, gender)


## Recordings the player made earlier in the user folder (user://voice_pack_v2, from the old Piper route).
## A "_f" file there is used only when a real female voice model is set, as before.
func _user_library(text: String, gender: String) -> AudioStream:
	var key := text.strip_edges().md5_text()
	var user_base := ProjectSettings.globalize_path("%s/%s/%s" % [USER_PACK, Content.lang, key])
	for suffix in (["_f", ""] if gender == "f" else [""]):
		if suffix == "_f" and _female_model() == "":
			continue
		if not FileAccess.file_exists(user_base + suffix + ".wav"):
			continue
		_library_had_female = suffix == "_f"
		return AudioStreamWAV.load_from_file(user_base + suffix + ".wav")
	return null


var _library_had_female := false


func _female_model() -> String:
	var p := String(Settings.get_value("piper_model_female"))
	return p if p != "" and FileAccess.file_exists(p) else ""


## The learner's own voice (used for "correct answer", shadowing, reviews).
func player_voice() -> Dictionary:
	var look: Dictionary = Storage.get_doc("character")
	return {"gender": look.get("voice", "f"), "pitch": 1.0, "id": "player"}


## The built-in voice this speaker always uses: one of its gender's voices, picked by a hash of its id.
## A speaker with no id gets the same default voice every time.
func _voice_id(voice: Dictionary, gender: String) -> String:
	var list: Array = FEMALE_VOICES if gender == "f" else MALE_VOICES
	var seed_text := String(voice.get("id", ""))
	if seed_text == "":
		seed_text = "default"
	return String(list[absi(seed_text.hash()) % list.size()])


## Final playback pitch for a voice.
func _pitch_for(voice: Dictionary, real_female: bool = false) -> float:
	# Up to 1.5, so a child's voice (see traffic.gd KID_VOICE) is higher than a grown-up's
	var variation := clampf(float(voice.get("pitch", 1.0)), 0.8, 1.5)
	if voice.get("gender", "f") == "f":
		# A real female voice (a female recording or model) plays at its own pitch; otherwise the male voice is raised.
		var base := 1.0 if (real_female or _female_model() != "") else float(Settings.get_value("female_pitch"))
		return base * variation
	# Men: the built-in male voice (nst) is already male, so the male pitch setting only adjusts it slightly.
	# Small variation only, so a deep voice stays a man's voice (0.9.44).
	return float(Settings.get_value("male_pitch")) * clampf(variation, 0.9, 1.1)


# ---------------------------------------------------------------- speaking

## voice: {"gender": "m"/"f", "pitch": 0.9..1.1}. Empty = the learner's voice.
## opts: {"megaphone": true} plays it through a station or vehicle speaker (band-limited, a little
## crackle); {"gain": 0..1} makes it quieter (a speaker that is far away).
func speak(text: String, rate: float = -1.0, voice: Dictionary = {}, opts: Dictionary = {}) -> void:
	if rate <= 0.0:
		rate = float(Settings.get_value("voice_rate"))
	if voice.is_empty():
		voice = player_voice()
	stop()
	_gain = clampf(float(opts.get("gain", 1.0)), 0.0, 1.0)
	_set_megaphone(bool(opts.get("megaphone", false)))
	var volume := float(Settings.get_value("voice_volume")) * _gain
	var gender := String(voice.get("gender", "f"))
	var lib := _library_stream(text, gender, _voice_id(voice, gender))
	var pitch := _pitch_for(voice, lib != null and _library_had_female)
	if lib != null:
		# Tape-style pitch (clean). If the speed slider isn't 1.0, the
		# pitch-shifter undoes the pitch change that the speed causes.
		_player.stream = lib
		_player.pitch_scale = pitch * rate
		_set_shift(1.0 / rate)
		_player.volume_db = Settings.db(volume)
		_player.play()
		speaking = true
		speaking_started.emit()
		return
	_pending_text = text
	_pending_rate = rate
	if piper_ready():
		var model := String(Settings.get_value("piper_model"))
		if voice.get("gender", "f") == "f" and _female_model() != "":
			model = _female_model()
		# Render slower by `pitch`, play faster by `pitch`: same speed, clean higher/lower voice.
		_pending_pitch = pitch
		_piper_next = [text, rate / pitch, model, _speech_id]
		_start_piper()
		speaking = true
		speaking_started.emit()
		return
	if _speak_system(text, rate, pitch):
		return
	if not _warned_no_voice:
		_warned_no_voice = true
		Log.warn("Cannot speak: no voice installed.")


func _speak_system(text: String, rate: float, pitch: float) -> bool:
	if _system_voice == "":
		var voices := DisplayServer.tts_get_voices_for_language(Content.lang.split("-")[0])
		if voices.size() == 0:
			return false
		_system_voice = voices[0]
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, _on_utterance_end)
	DisplayServer.tts_speak(speakable(text), _system_voice, int(float(Settings.get_value("voice_volume")) * _gain * 100.0), clampf(pitch, 0.0, 2.0), rate)
	speaking = true
	speaking_started.emit()
	return true


func stop() -> void:
	_speech_id += 1
	_piper_next = []
	if _player and _player.playing:
		_player.stop()
	if _system_voice != "" and DisplayServer.tts_is_speaking():
		DisplayServer.tts_stop()
	speaking = false


## Starts Piper on the speech that is waiting, unless it is still busy: then _piper_done starts it.
func _start_piper() -> void:
	if _piper_next.is_empty() or (_tts_thread != null and _tts_thread.is_started()):
		return
	_tts_thread = Thread.new()
	_tts_thread.start(_piper_job.bindv(_piper_next))
	_piper_next = []


func _piper_job(text: String, rate: float, model: String, id: int) -> void:
	var length_scale := snappedf(1.0 / clampf(rate, 0.3, 2.5), 0.01)
	var key := ("v2|%s|%s|%.2f" % [model, text, length_scale]).md5_text()
	var out_path := ProjectSettings.globalize_path("user://tts_cache/%s.wav" % key)
	if not FileAccess.file_exists(out_path):
		var r := run_piper([text], model, length_scale, [out_path])
		if not r.ok:
			_piper_done.call_deferred("", "Piper failed (code %d). %s" % [r.code, r.log], id)
			return
	_piper_done.call_deferred(out_path, "", id)


## Piper is done: plays what it made, unless you have left or something else is to be said by now.
func _piper_done(path: String, problem: String, id: int) -> void:
	_tts_thread.wait_to_finish()
	_start_piper()
	if id != _speech_id:
		return
	if problem != "":
		_tts_failed(problem)
	else:
		_play_file(path)


## Piper adds a vowel sound ("tacka") to words that don't end a sentence.
## Ending every text with punctuation makes it stop cleanly.
static func speakable(text: String) -> String:
	var t := text.strip_edges()
	if t == "":
		return t
	var last: String = t[t.length() - 1]
	if not ".!?".contains(last):
		t += "."
	return t


## Runs Piper directly (no shell): sends the sentences on its input and waits.
## texts/outs: one output file per sentence. Returns {ok, code, log}.
## Safe to call from a thread.
func run_piper(texts: Array, model: String, length_scale: float, outs: Array, timeout_s: float = 30.0) -> Dictionary:
	var piper := String(Settings.get_value("piper_path"))
	var lines := PackedStringArray()
	for i in texts.size():
		lines.append(JSON.stringify({"text": speakable(String(texts[i])), "output_file": outs[i]}))
	var args := PackedStringArray(["--model", model, "--length_scale", str(length_scale), "--json-input"])
	var proc: Dictionary = OS.execute_with_pipe(piper, args)
	if proc.is_empty():
		return {"ok": false, "code": -1, "log": "Could not start %s (is it executable?)." % piper}
	var stdio: FileAccess = proc.stdio
	stdio.store_string("\n".join(lines) + "\n")
	stdio.flush()
	stdio.close()          # end of input: Piper finishes and exits
	var pid: int = proc.pid
	var waited := 0.0
	while OS.is_process_running(pid) and waited < timeout_s:
		OS.delay_msec(20)
		waited += 0.02
	var log_text := ""
	var err: FileAccess = proc.stderr
	if err:
		while not err.eof_reached() and log_text.length() < 4000:
			log_text += err.get_line() + " "
		err.close()
	var code := 0
	if OS.has_method("get_process_exit_code"):
		code = OS.call("get_process_exit_code", pid)
	var ok := true
	for o in outs:
		if not FileAccess.file_exists(o):
			ok = false
	if not ok:
		log_text = _shell_diagnosis(piper, model) + " | " + log_text.strip_edges().right(600)
	return {"ok": ok, "code": code, "log": log_text.strip_edges()}


## If Piper fails, ask the shell for the full error text (stdout + stderr).
func _shell_diagnosis(piper: String, model: String) -> String:
	var out: Array = []
	var test_out := ProjectSettings.globalize_path("user://piper_diag.wav")
	var cmd := "echo Hej | \"$1\" --model \"$2\" --output_file \"$3\" 2>&1; echo EXIT=$?"
	OS.execute("sh", ["-c", cmd, "sh", piper, model, test_out], out, true)
	var t := " ".join(out).replace("\n", " ").strip_edges()
	return "Diagnosis: " + t.right(700)


func _play_file(path: String) -> void:
	var stream = AudioStreamWAV.load_from_file(path)
	if stream == null:
		_tts_failed("Could not read the generated voice file.")
		return
	_set_shift(1.0)
	_player.pitch_scale = _pending_pitch
	_player.stream = stream
	_player.volume_db = Settings.db(float(Settings.get_value("voice_volume")) * _gain)
	_player.play()


func _tts_failed(msg: String) -> void:
	Log.warn("Voice: " + msg + " Using the system voice instead.")
	if not _speak_system(_pending_text, _pending_rate, _pending_pitch):
		_on_finished()


# --------------------------------------------------------------- listening

func _setup_recording() -> void:
	var idx := AudioServer.get_bus_index("Record")
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "Record")
		AudioServer.add_bus_effect(idx, AudioEffectRecord.new())
		AudioServer.set_bus_mute(idx, true)   # don't play your own voice back
	_record_effect = AudioServer.get_bus_effect(idx, 0) as AudioEffectRecord
	_mic = AudioStreamPlayer.new()
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = "Record"
	add_child(_mic)


func start_recording() -> bool:
	if not stt_ready():
		return false
	if OS.has_feature("android"):
		OS.request_permissions()
	stop()
	if not _mic.playing:
		_mic.play()
	_record_effect.set_recording_active(true)
	recording = true
	return true


func stop_and_transcribe() -> void:
	if not recording:
		return
	recording = false
	_record_effect.set_recording_active(false)
	var rec := _record_effect.get_recording()
	_mic.stop()
	if rec == null or rec.data.size() < 3200:
		transcription_ready.emit("", false, "The recording was empty. Check that your microphone is connected and allowed.")
		return
	transcribe(rec)


## Stops listening without an answer: you left. What is being written down by now is not reported either.
func cancel_recording() -> void:
	_listen_id += 1
	if recording:
		recording = false
		_record_effect.set_recording_active(false)
		_mic.stop()


## Writes down what was said, in a thread; transcription_ready brings the text.
func transcribe(rec: AudioStreamWAV) -> void:
	_listen_id += 1
	var wav := to_wav_16k_mono(rec)
	var path := ProjectSettings.globalize_path("user://last_reply.wav")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(wav)
	f.close()
	if _stt_thread != null and _stt_thread.is_started():
		_stt_thread.wait_to_finish()
	_stt_thread = Thread.new()
	_stt_thread.start(_whisper_job.bind(path, _listen_id))


func _whisper_job(path: String, id: int) -> void:
	var lang: String = Content.lang.split("-")[0]
	var output: Array = []
	var code := OS.execute(String(Settings.get_value("whisper_path")),
		["-m", String(Settings.get_value("whisper_model")), "-l", lang, "-nt", "-np", "-f", path], output)
	var text := ""
	if output.size() > 0:
		text = String(output[0]).strip_edges()
	text = text.replace("[BLANK_AUDIO]", "").strip_edges()
	var ok := code == 0
	_emit_transcription.call_deferred(text, ok,
		"" if ok else "Speech recognition failed (code %d). You can type instead." % code, id)


func _emit_transcription(text: String, ok: bool, msg: String, id: int) -> void:
	if id != _listen_id:
		return
	if _stt_thread != null and _stt_thread.is_started():
		_stt_thread.wait_to_finish()
	transcription_ready.emit(text, ok, msg)


## whisper.cpp needs 16 kHz, 16-bit, mono WAV. Downsamples with a box filter.
static func to_wav_16k_mono(rec: AudioStreamWAV) -> PackedByteArray:
	var src := rec.data
	var channels := 2 if rec.stereo else 1
	var rate := float(rec.mix_rate)
	var frames := int(src.size() / (2.0 * channels))
	var step := rate / 16000.0
	var out_frames := int(frames / step)
	var pcm := PackedByteArray()
	pcm.resize(out_frames * 2)
	var window := maxi(1, int(step))
	for i in out_frames:
		var start := int(i * step)
		var sum := 0.0
		var n := 0
		for k in window:
			var fr := start + k
			if fr >= frames:
				break
			for c in channels:
				sum += src.decode_s16((fr * channels + c) * 2)
				n += 1
		var v := int(sum / maxi(1, n))
		pcm.encode_s16(i * 2, clampi(v, -32768, 32767))
	var header := PackedByteArray()
	header.append_array("RIFF".to_ascii_buffer())
	header.append_array(_u32(36 + pcm.size()))
	header.append_array("WAVEfmt ".to_ascii_buffer())
	header.append_array(_u32(16))
	header.append_array(_u16(1))       # PCM
	header.append_array(_u16(1))       # mono
	header.append_array(_u32(16000))
	header.append_array(_u32(32000))   # byte rate
	header.append_array(_u16(2))       # block align
	header.append_array(_u16(16))      # bits
	header.append_array("data".to_ascii_buffer())
	header.append_array(_u32(pcm.size()))
	header.append_array(pcm)
	return header


static func _u32(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, v)
	return b


static func _u16(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(2)
	b.encode_u16(0, v)
	return b


func _exit_tree() -> void:
	if _tts_thread != null and _tts_thread.is_started():
		_tts_thread.wait_to_finish()
	if _stt_thread != null and _stt_thread.is_started():
		_stt_thread.wait_to_finish()
