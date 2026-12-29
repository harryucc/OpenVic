extends Node

## Runs a language model on the player's own computer and passes messages to it.
##
## The model isn't part of the game. If [constant FOLDER] contains llama-server (from the llama.cpp project)
## and a model file ending in .gguf, the server is started in the background the first time it is needed and
## stopped when the game closes. Nothing is sent over the internet: the server only listens to this computer.

## [param text] is empty if the model couldn't answer.
signal answered(request_id: int, text: String)

enum State { STOPPED, STARTING, READY, FAILED }

const FOLDER: String = "user://ai_chat"
const SETTINGS_FILE: String = "user://ai_chat/settings.cfg"
## How to reach the running server, see [method _stop_leftover_server]
const RUNNING_FILE: String = "user://ai_chat/running.cfg"
const MAX_FOLDER_DEPTH: int = 4

const START_TIMEOUT_MSEC: int = 90_000
const ANSWER_TIMEOUT_SECONDS: float = 60.0
const POLL_SECONDS: float = 0.5
## The server frees the model's memory after this long without a message, and loads it again when needed
const IDLE_SECONDS: int = 300
const CONTEXT_TOKENS: int = 4096
const MAX_ANSWER_TOKENS: int = 120
## Gemma repeats placeholders such as <unused49> when its calculations go wrong
const BROKEN_TEXT: String = "<unused"

var _state: State = State.STOPPED
var _pid: int = -1
var _port: int
var _key: String
var _started_at: int
var _next_request_id: int = 1
var _is_busy: bool = false
# Array of { id: int, messages: Array }
var _queue: Array[Dictionary]
# The longest time between two frames while the model was writing, to see whether it makes the map stutter
var _longest_frame: float = 0.0

var _health_request: HTTPRequest
var _answer_request: HTTPRequest


## The server shared by everything in the game, or null if no model is installed.
static func find() -> Node:
	var tree: SceneTree = Engine.get_main_loop()
	var server: Node = tree.root.get_node_or_null(^"ChatModelServer")
	if server:
		return server
	if _find_file(FOLDER, _is_program).is_empty() or _find_file(FOLDER, _is_model).is_empty():
		return null
	server = new()
	server.name = "ChatModelServer"
	# The tree can be busy adding the menus that are asking for this
	tree.root.add_child.call_deferred(server)
	return server


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_health_request = HTTPRequest.new()
	_health_request.timeout = 5.0
	_health_request.request_completed.connect(_on_health_received)
	add_child(_health_request)
	_answer_request = HTTPRequest.new()
	_answer_request.timeout = ANSWER_TIMEOUT_SECONDS
	_answer_request.use_threads = true
	_answer_request.request_completed.connect(_on_answer_received)
	add_child(_answer_request)


func _process(delta: float) -> void:
	if _is_busy:
		_longest_frame = maxf(_longest_frame, delta)


func _exit_tree() -> void:
	_stop()


## Loading the model takes a few seconds, so call this as soon as the player might start talking.
func start() -> void:
	if _state != State.STOPPED:
		return
	if not is_inside_tree():
		start.call_deferred()
		return
	_state = State.STARTING
	_stop_leftover_server()


## A server from an earlier game is still there if that game crashed or was stopped from the Godot editor.
## Process ids are used again by other programs, so only stop it if it knows the key that it was started with.
func _stop_leftover_server() -> void:
	var running := ConfigFile.new()
	if running.load(RUNNING_FILE) != OK:
		_launch()
		return
	DirAccess.remove_absolute(RUNNING_FILE)
	var request := HTTPRequest.new()
	request.timeout = 3.0
	add_child(request)
	request.request_completed.connect(
		func(_result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
			if code == 200:
				OS.kill(running.get_value("server", "pid"))
			request.queue_free()
			_launch()
	)
	var error: Error = request.request(
		"http://127.0.0.1:%d/props" % running.get_value("server", "port"),
		["Authorization: Bearer %s" % running.get_value("server", "key")]
	)
	if error != OK:
		request.queue_free()
		_launch()


func _launch() -> void:
	var program: String = ProjectSettings.globalize_path(_find_file(FOLDER, _is_program))
	var model: String = ProjectSettings.globalize_path(_find_file(FOLDER, _is_model))
	_key = Crypto.new().generate_random_bytes(16).hex_encode()
	_port = randi_range(20_000, 40_000)
	_pid = OS.create_process(program, _get_arguments(model))
	if _pid <= 0:
		_fail("could not start %s" % program)
		return
	var running := ConfigFile.new()
	running.set_value("server", "pid", _pid)
	running.set_value("server", "port", _port)
	running.set_value("server", "key", _key)
	running.save(RUNNING_FILE)
	_started_at = Time.get_ticks_msec()
	print("AI chat: loading ", model.get_file())
	_poll_health()


## [param messages] is an Array of { role: String, content: String }. Returns the id for [signal answered].
func ask(messages: Array) -> int:
	var request_id: int = _next_request_id
	_next_request_id += 1
	_queue.push_back({ "id": request_id, "messages": messages })
	if _state == State.FAILED:
		_give_up.call_deferred()
	else:
		start()
		_ask_next.call_deferred()
	return request_id


func _get_arguments(model: String) -> PackedStringArray:
	var arguments: PackedStringArray = [
		"--model", model, "--host", "127.0.0.1", "--port", str(_port), "--api-key", _key,
		"--ctx-size", str(CONTEXT_TOKENS), "--parallel", "1", "--reasoning", "off", "--no-ui", "--offline",
		"--sleep-idle-seconds", str(IDLE_SECONDS), "--prio", "-1",
		"--log-file", ProjectSettings.globalize_path(FOLDER.path_join("server.log")),
	]
	var settings := ConfigFile.new()
	settings.load(SETTINGS_FILE)
	# Off unless asked for: Gemma 4 wrote only broken text on an Intel Arc 140T after the first answer
	if settings.get_value("chat", "use_graphics_card", false):
		print("AI chat: using the graphics card")
		arguments.append_array(["--gpu-layers", "99"])
	else:
		# Leave most of the processor to the game
		@warning_ignore("integer_division")
		var threads: int = clampi(OS.get_processor_count() / 3, 1, 8)
		print("AI chat: using %d processor threads" % threads)
		arguments.append_array(["--device", "none", "--threads", str(threads)])
	return arguments


func _poll_health() -> void:
	if _state != State.STARTING:
		return
	if not OS.is_process_running(_pid):
		_fail("the server stopped by itself, see server.log in %s" % ProjectSettings.globalize_path(FOLDER))
	elif Time.get_ticks_msec() - _started_at > START_TIMEOUT_MSEC:
		_fail("the model took too long to load")
	elif _health_request.request("http://127.0.0.1:%d/health" % _port) != OK:
		_poll_health_later()


func _poll_health_later() -> void:
	get_tree().create_timer(POLL_SECONDS).timeout.connect(_poll_health)


func _on_health_received(
	_result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray
) -> void:
	if _state != State.STARTING:
		return
	if response_code != 200:
		_poll_health_later()
		return
	_state = State.READY
	print("AI chat: ready after %.1f s" % ((Time.get_ticks_msec() - _started_at) / 1000.0))
	_ask_next()


func _ask_next() -> void:
	if _state != State.READY or _is_busy or _queue.is_empty():
		return
	if not OS.is_process_running(_pid):
		_fail("the server stopped by itself")
		return
	_is_busy = true
	_longest_frame = 0.0
	var body: Dictionary = {
		"messages": _queue[0]["messages"], "max_tokens": MAX_ANSWER_TOKENS, "temperature": 0.8, "top_p": 0.95,
		"min_p": 0.05, "cache_prompt": true,
	}
	var headers: PackedStringArray = ["Content-Type: application/json", "Authorization: Bearer " + _key]
	var error: Error = _answer_request.request(
		"http://127.0.0.1:%d/v1/chat/completions" % _port, headers, HTTPClient.METHOD_POST, JSON.stringify(body)
	)
	if error != OK:
		_finish_request("")


func _on_answer_received(
	result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray
) -> void:
	if not _is_busy:
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		push_warning("AI chat: no answer (result %d, response %d)" % [result, response_code])
		_finish_request("")
		return
	_finish_request(_read_answer(body.get_string_from_utf8()))


func _read_answer(json: String) -> String:
	var response: Variant = JSON.parse_string(json)
	if response is not Dictionary or response.get("choices", []).is_empty():
		return ""
	var timings: Dictionary = response.get("timings", {})
	print("AI chat: read %d words in %.1f s, wrote %d in %.1f s, longest frame %d ms" % [
		timings.get("prompt_n", 0), timings.get("prompt_ms", 0.0) / 1000.0,
		timings.get("predicted_n", 0), timings.get("predicted_ms", 0.0) / 1000.0, roundi(_longest_frame * 1000.0),
	])
	var content: Variant = response["choices"][0].get("message", {}).get("content")
	if content is not String:
		return ""
	if content.contains(BROKEN_TEXT):
		push_warning("AI chat: the model wrote broken text")
		return ""
	return content


func _finish_request(text: String) -> void:
	_is_busy = false
	var request: Dictionary = _queue.pop_front()
	answered.emit(request["id"], text)
	_ask_next()


func _fail(reason: String) -> void:
	push_warning("AI chat: ", reason)
	_stop()
	_state = State.FAILED
	_give_up()


func _give_up() -> void:
	_answer_request.cancel_request()
	_is_busy = false
	while not _queue.is_empty():
		answered.emit(_queue.pop_front()["id"], "")


func _stop() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
		DirAccess.remove_absolute(RUNNING_FILE)
	_pid = -1
	_state = State.STOPPED


static func _is_program(file_name: String) -> bool:
	return file_name == "llama-server.exe" or file_name == "llama-server"


static func _is_model(file_name: String) -> bool:
	# Files with mmproj in their name only let a model look at pictures
	return file_name.get_extension().to_lower() == "gguf" and not file_name.to_lower().contains("mmproj")


## Zip files are often unpacked into a folder of their own, so this looks into subfolders too.
static func _find_file(folder: String, matches: Callable, depth: int = 0) -> String:
	if not DirAccess.dir_exists_absolute(folder):
		return ""
	for file_name: String in DirAccess.get_files_at(folder):
		if matches.call(file_name):
			return folder.path_join(file_name)
	if depth < MAX_FOLDER_DEPTH:
		for subfolder: String in DirAccess.get_directories_at(folder):
			var path: String = _find_file(folder.path_join(subfolder), matches, depth + 1)
			if not path.is_empty():
				return path
	return ""
