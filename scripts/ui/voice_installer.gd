# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## One-click install of natural offline voices (Piper + the Swedish voice).
## Downloads once (about 90 MB), then everything works without internet.
## Files go to the app's user data folder; nothing is installed system-wide.
extends "res://scripts/ui/ui_window.gd"

signal installed

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const PIPER_RELEASE := "https://github.com/rhasspy/piper/releases/download/2023.11.14-2/"
const VOICE_BASE := "https://huggingface.co/rhasspy/piper-voices/resolve/main/"
const USER_PACK := "user://voice_pack_v2"  # same as in voice.gd
const FEMALE_STRETCH := 1.25               # same as in voice.gd
## Voices per language: [path inside piper-voices, file name, gender]
const VOICES := {
	"sv": [["sv/sv_SE/nst/medium/", "sv_SE-nst-medium", "m"]],
}

var _info: RichTextLabel
var _bar: ProgressBar
var _status: Label
var _start: Button
var _http: HTTPRequest
var _queue: Array = []
var _current: Dictionary = {}
var _dir := ""
var _pack_thread: Thread
var _pack_total := 0
var _pack_dir := ""


func _init() -> void:
	super("Install natural voices", Vector2i(700, 420))
	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.fit_content = true
	_info.text = ("This downloads [b]Piper[/b], a free software voice engine, and a natural Swedish voice " +
		"(about 90 MB, one time only), then records every sentence of the game once (a few minutes). " +
		"After that, voices work instantly and completely offline, and they stay installed when you update the game.\n\n" +
		"• Male characters use the voice as recorded.\n" +
		"• Female characters use the same voice with a higher pitch (no official female Swedish Piper voice exists yet). " +
		"If you have a female Swedish Piper voice (.onnx), you can choose it in View > Settings.\n" +
		"• Files are saved in the app's own folder. Nothing is installed on your system.")
	body.add_child(_info)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 24)
	body.add_child(_bar)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	_start = Button.new()
	_start.text = "Download and install"
	_start.tooltip_text = "Needs an internet connection this one time."
	_start.pressed.connect(_begin)
	body.add_child(_start)
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.max_redirects = 10
	_http.request_completed.connect(_on_done)
	add_child(_http)


static func supported() -> bool:
	return OS.get_name() == "Linux" and (Engine.get_architecture_name() in ["x86_64", "arm64"])


func start() -> void:
	_bar.value = 0
	if not supported():
		_status.text = "One-click install currently works on Linux (x86_64 and ARM64). On other systems, see README.md."
		_start.disabled = true
	else:
		_status.text = "Status now: " + Voice.engine_name
		_start.disabled = false
	open()


func _begin() -> void:
	_start.disabled = true
	_dir = ProjectSettings.globalize_path("user://voices")
	DirAccess.make_dir_recursive_absolute(_dir)
	var existing: Array = VOICES.get(Content.lang.split("-")[0], [])
	if FileAccess.file_exists(_dir + "/piper/piper") and existing.size() > 0 and FileAccess.file_exists(_dir + "/" + existing[0][1] + ".onnx"):
		Log.info("Voice install: Piper and the voice are already downloaded; skipping the download.")
		_queue = []
		_finish()
		return
	var arch := "x86_64" if Engine.get_architecture_name() == "x86_64" else "aarch64"
	_queue = [{"url": PIPER_RELEASE + "piper_linux_%s.tar.gz" % arch, "file": _dir + "/piper.tar.gz", "label": "Piper voice engine", "extract": true}]
	for v in VOICES.get(Content.lang.split("-")[0], []):
		_queue.append({"url": VOICE_BASE + v[0] + v[1] + ".onnx", "file": _dir + "/" + v[1] + ".onnx", "label": "Voice %s" % v[1]})
		_queue.append({"url": VOICE_BASE + v[0] + v[1] + ".onnx.json", "file": _dir + "/" + v[1] + ".onnx.json", "label": "Voice settings"})
	_next()


func _next() -> void:
	if _queue.is_empty():
		_finish()
		return
	_current = _queue.pop_front()
	_status.text = "Downloading: %s..." % _current.label
	Log.info("Voice install: downloading " + _current.url)
	_http.download_file = _current.file
	var err := _http.request(_current.url)
	if err != OK:
		_fail("Could not start the download (error %d)." % err)


func _process(_delta: float) -> void:
	if visible and _pack_thread != null and _pack_thread.is_alive() and _pack_total > 0 and Engine.get_process_frames() % 30 == 0:
		var d := DirAccess.open(_pack_dir)
		if d:
			_bar.value = 100.0 * d.get_files().size() / _pack_total
	if visible and not _current.is_empty() and _http.get_http_client_status() == HTTPClient.STATUS_BODY:
		var total := _http.get_body_size()
		if total > 0:
			_bar.value = 100.0 * _http.get_downloaded_bytes() / total


func _on_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code >= 400:
		_fail("Download failed (%s, HTTP %d). Check your internet connection and try again." % [_current.label, code])
		return
	if _current.get("extract", false):
		var out: Array = []
		var rc := OS.execute("tar", ["-xzf", _current.file, "-C", _dir], out, true)
		if rc != 0:
			_fail("Could not unpack Piper: " + " ".join(out))
			return
		DirAccess.remove_absolute(_current.file)
	_bar.value = 100
	_current = {}
	_next()


func _finish() -> void:
	Settings.values.piper_path = _dir + "/piper/piper"
	var v: Array = VOICES.get(Content.lang.split("-")[0], [])
	if v.size() > 0:
		Settings.values.piper_model = _dir + "/" + v[0][1] + ".onnx"
	Settings.save()
	# Test Piper once and show the real error if it can't run.
	_status.text = "Testing the voice engine..."
	var err := _test_piper()
	if err != "":
		_fail(err)
		return
	_build_pack()


## Returns "" if Piper works, otherwise a plain-language explanation.
func _test_piper() -> String:
	var out_wav := _dir + "/test.wav"
	DirAccess.remove_absolute(out_wav)
	var r: Dictionary = Voice.run_piper(["Hej"], String(Settings.values.piper_model), 1.0, [out_wav])
	if r.ok:
		Log.ok("Voice install: Piper test passed.")
		return ""
	var msg := "Piper could not run on this computer (code %d).\n%s" % [r.code, r.log]
	if r.log.to_lower().contains("illegal instruction") or not _cpu_has_avx():
		msg += ("\n\nLikely cause: your CPU (or virtual machine) doesn't offer AVX instructions, which the voice engine needs. " +
			"In VirtualBox/VMware, set the VM's CPU to 'host' / pass through CPU features, or run the game outside the VM.")
	Log.warn("Voice install: " + msg.replace("\n", " "))
	return msg


func _cpu_has_avx() -> bool:
	var out: Array = []
	if OS.execute("grep", ["-c", " avx ", "/proc/cpuinfo"], out) != 0:
		return false
	return out.size() > 0 and String(out[0]).strip_edges().to_int() > 0


## Records every sentence once into the user folder (survives game updates).
var _jobs_m: Array = []
var _jobs_f: Array = []


func _build_pack() -> void:
	var lines := Content.all_spoken_lines()
	_pack_dir = ProjectSettings.globalize_path("%s/%s" % [USER_PACK, Content.lang])
	DirAccess.make_dir_recursive_absolute(_pack_dir)
	_jobs_m = [[], []]
	_jobs_f = [[], []]
	for t in lines:
		var key := String(t).strip_edges().md5_text()
		if not FileAccess.file_exists(_pack_dir + "/" + key + ".wav"):
			_jobs_m[0].append(String(t))
			_jobs_m[1].append(_pack_dir + "/" + key + ".wav")
		if not FileAccess.file_exists(_pack_dir + "/" + key + "_f.wav"):
			_jobs_f[0].append(String(t))
			_jobs_f[1].append(_pack_dir + "/" + key + "_f.wav")
	_pack_total = lines.size() * 2
	if _jobs_m[0].is_empty() and _jobs_f[0].is_empty():
		_pack_done()
		return
	_status.text = "Recording %d sentences with the natural voice (male and female)... this takes a few minutes. You can keep playing." % lines.size()
	_pack_thread = Thread.new()
	_pack_thread.start(_pack_job)


func _pack_job() -> void:
	var model := String(Settings.values.piper_model)
	if not _jobs_m[0].is_empty():
		Voice.run_piper(_jobs_m[0], model, 1.0, _jobs_m[1], 3600.0)
	if not _jobs_f[0].is_empty():
		Voice.run_piper(_jobs_f[0], model, FEMALE_STRETCH, _jobs_f[1], 3600.0)
	call_deferred("_pack_done")


func _pack_done() -> void:
	if _pack_thread != null and _pack_thread.is_started():
		_pack_thread.wait_to_finish()
	Voice.setup_engines()
	_status.text = "Done! %d natural recordings are ready. They work offline and stay installed when you update the game." % Voice.library_count
	_bar.value = 100
	Log.ok("Voice install finished: %d recordings." % Voice.library_count)
	Voice.speak("Hej! Välkommen till Solberga.", -1.0, {"gender": "f", "pitch": 1.0})
	installed.emit()


func _fail(msg: String) -> void:
	_status.text = msg
	Log.warn("Voice install: " + msg)
	_start.disabled = false
	_current = {}
