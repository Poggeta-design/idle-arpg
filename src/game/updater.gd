class_name Updater
extends Node
## Keeps the Windows game up to date. It checks the "latest" release on GitHub
## at startup and every 10 minutes. When a newer build exists it downloads it
## next to the game, checks the size against what GitHub promised, and the
## battle screen installs it between runs.
##
## Installing: Windows keeps the running game's file locked, so the game never
## replaces itself. It writes a small helper script, starts it and quits. The
## helper waits until the game has closed, swaps the new file in (retrying
## while antivirus scans it) and starts the game again.
##
## Everything it does is written to user://updater.log for troubleshooting.

signal status_changed(text: String)

const REPO := "Poggeta-design/idle-arpg"
const CHECK_EVERY := 600.0
const RETRY_AFTER := 90.0
const MIN_EXE_SIZE := 50_000_000
const LOG_PATH := "user://updater.log"

var local_build := 0
var remote_build := 0
var state := "idle"  # idle, checking, downloading, ready, disabled
var http := HTTPRequest.new()
var exe_dir := ""
var part_path := ""
var update_path := ""
var expected_size := -1
var timer := Timer.new()
var failures := 0


func _ready() -> void:
	local_build = read_local_build()
	if not OS.has_feature("windows") or not OS.has_feature("template"):
		state = "disabled"
		return
	exe_dir = OS.get_executable_path().get_base_dir()
	update_path = exe_dir.path_join("IdleARPG.update.exe")
	part_path = exe_dir.path_join("IdleARPG.download.part")
	_log("started, build %d, exe %s" % [local_build, OS.get_executable_path()])
	# Clean up what earlier updates left behind. Failures here are harmless.
	for leftover in ["IdleARPG.old.exe", "IdleARPG.update.exe", "IdleARPG.download.part", "update_helper.cmd"]:
		var p := exe_dir.path_join(leftover)
		if FileAccess.file_exists(p):
			var err := DirAccess.remove_absolute(p)
			_log("removed leftover %s: %s" % [leftover, error_string(err)])
	http.timeout = 0.0  # no overall limit; a slow connection just takes longer
	http.use_threads = true
	http.download_chunk_size = 1 << 20
	http.request_completed.connect(_on_request_completed)
	add_child(http)
	timer.one_shot = true
	timer.timeout.connect(check)
	add_child(timer)
	check()


static func read_local_build() -> int:
	if not FileAccess.file_exists("res://build_info.json"):
		return 0
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://build_info.json"))
	return int(parsed.get("build", 0)) if parsed is Dictionary else 0


func _url(file: String) -> String:
	return "https://github.com/%s/releases/download/latest/%s" % [REPO, file]


func _schedule(seconds: float) -> void:
	timer.start(seconds)


func check() -> void:
	if state != "idle":
		return
	state = "checking"
	http.download_file = ""
	var err := http.request(_url("version.json") + "?t=%d" % int(Time.get_unix_time_from_system()))
	if err != OK:
		_log("version check could not start: %s" % error_string(err))
		state = "idle"
		_schedule(RETRY_AFTER)


func _on_request_completed(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if state == "checking":
		state = "idle"
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			_log("version check failed: result %d, HTTP %d" % [result, code])
			_schedule(RETRY_AFTER)
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		_schedule(CHECK_EVERY)
		if not parsed is Dictionary:
			return
		remote_build = int(parsed.get("build", 0))
		expected_size = int(parsed.get("size", -1))
		if remote_build > local_build:
			_start_download()
	elif state == "downloading":
		_finish_download(result, code, headers)


func _start_download() -> void:
	timer.stop()
	DirAccess.remove_absolute(part_path)
	state = "downloading"
	status_changed.emit("Downloading update (build %d)..." % remote_build)
	_log("downloading build %d (expected size %d)" % [remote_build, expected_size])
	http.download_file = part_path
	var err := http.request(_url("IdleARPG.exe") + "?b=%d" % remote_build)
	if err != OK:
		_fail("could not start the download (%s)" % error_string(err))


func _finish_download(result: int, code: int, headers: PackedStringArray) -> void:
	var size := 0
	if FileAccess.file_exists(part_path):
		var f := FileAccess.open(part_path, FileAccess.READ)
		if f != null:
			size = f.get_length()
			f.close()
	var promised := expected_size
	for h in headers:
		if h.to_lower().begins_with("content-length:"):
			promised = int(h.split(":", true, 1)[1].strip_edges())
	_log("download done: result %d, HTTP %d, %d bytes, expected %d" % [result, code, size, promised])
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("error %d, HTTP %d" % [result, code])
		return
	if size < MIN_EXE_SIZE or (promised > 0 and size != promised):
		_fail("got %d of %d bytes" % [size, promised])
		return
	DirAccess.remove_absolute(update_path)
	var err := DirAccess.rename_absolute(part_path, update_path)
	if err != OK:
		_fail("could not save the file (%s)" % error_string(err))
		return
	failures = 0
	state = "ready"
	status_changed.emit("Update ready (build %d). Installs after this run." % remote_build)


func _fail(reason: String) -> void:
	failures += 1
	_log("download failed: " + reason)
	DirAccess.remove_absolute(part_path)
	state = "idle"
	var wait := RETRY_AFTER * mini(failures, 6)
	status_changed.emit("Update download failed (%s). Trying again in %d min." % [reason, ceili(wait / 60.0)])
	_schedule(wait)


## Starts the helper that swaps in the new build after the game closes, then
## quits. Returns false if it couldn't start.
func apply_and_restart() -> bool:
	if state != "ready":
		return false
	var exe := OS.get_executable_path()
	var helper := exe_dir.path_join("update_helper.cmd")
	var script := "\r\n".join([
		"@echo off",
		"set PID=%d" % OS.get_process_id(),
		":wait",
		"tasklist /FI \"PID eq %PID%\" 2>nul | find \"%PID%\" >nul && (ping -n 2 127.0.0.1 >nul & goto wait)",
		"set TRIES=0",
		":swap",
		"move /Y \"%s\" \"%s\" >nul 2>&1 && goto start" % [update_path.replace("/", "\\"), exe.replace("/", "\\")],
		"set /A TRIES+=1",
		"if %TRIES% GEQ 60 goto start",
		"ping -n 2 127.0.0.1 >nul",
		"goto swap",
		":start",
		"start \"\" \"%s\"" % exe.replace("/", "\\"),
		"(goto) 2>nul & del \"%~f0\"",
		"",
	])
	var f := FileAccess.open(helper, FileAccess.WRITE)
	if f == null:
		_log("could not write the helper: %s" % error_string(FileAccess.get_open_error()))
		status_changed.emit("Couldn't install the update. Will try again later.")
		state = "idle"
		_schedule(RETRY_AFTER)
		return false
	f.store_string(script)
	f.close()
	var pid := OS.create_process("cmd.exe", ["/c", helper.replace("/", "\\")])
	_log("helper started: pid %d" % pid)
	if pid <= 0:
		status_changed.emit("Couldn't install the update. Will try again later.")
		state = "idle"
		_schedule(RETRY_AFTER)
		return false
	get_tree().quit()
	return true


func _log(line: String) -> void:
	var f: FileAccess
	if FileAccess.file_exists(LOG_PATH):
		f = FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
		if f != null:
			if f.get_length() > 200_000:
				f.close()
				f = FileAccess.open(LOG_PATH, FileAccess.WRITE)
			else:
				f.seek_end()
	else:
		f = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_line("%s  %s" % [Time.get_datetime_string_from_system(), line])
	f.close()
