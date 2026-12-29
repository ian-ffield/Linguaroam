## The local model that ships with the game (0.9.87): llama.cpp's llama-server (CPU build, MIT) and the llama3.2 model,
## in a folder "llm" next to the game's executable. The game starts the server on the first talk, on localhost only, and
## stops it when the game closes. Without those files the game uses its rules alone, as before.
extends RefCounted

const FOLDER: String = "llm"
const MODEL_FILE: String = "llama3.2.gguf"

## A test or a development run can point at another folder, or another port (the Settings llm_url must match the port)
static var folder_override: String = ""
static var port: int = 8091
static var pid: int = -1


static func url() -> String:
	return "http://127.0.0.1:" + str(port)


static func folder() -> String:
	if folder_override != "":
		return folder_override
	return OS.get_executable_path().get_base_dir().path_join(FOLDER)


static func runner() -> String:
	return folder().path_join("llama-server")


static func model_file() -> String:
	return folder().path_join(MODEL_FILE)


## True when the server program and the model are both in the folder
static func available() -> bool:
	return FileAccess.file_exists(runner()) and FileAccess.file_exists(model_file())


## Starts the server unless it runs already. Returns false when the files are missing or the server did not start.
static func start() -> bool:
	if pid > 0:
		return true
	if not available():
		return false
	var threads: int = maxi(1, OS.get_processor_count() - 2)
	pid = OS.create_process(runner(), ["-m", model_file(), "--host", "127.0.0.1", "--port", str(port), "-c", "2048", "-t", str(threads)])
	return pid > 0


static func stop() -> void:
	if pid > 0:
		OS.kill(pid)
	pid = -1


## The reply text in a llama.cpp /v1/chat/completions body, or "" when the body holds no reply.
static func reply_text(body: PackedByteArray) -> String:
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if parsed is Dictionary:
		var choices = parsed.get("choices", [])
		if choices is Array and choices.size() > 0 and choices[0] is Dictionary:
			var msg = choices[0].get("message", {})
			if msg is Dictionary:
				return String(msg.get("content", "")).strip_edges()
	return ""
