class_name Updater
extends Node
## Keeps the Windows game up to date. It checks the "latest" release on GitHub
## at startup and every 10 minutes. When a newer build exists it downloads it
## next to the game, and the battle screen swaps it in between runs.

signal status_changed(text: String)

const REPO := "Poggeta-design/idle-arpg"
const CHECK_EVERY := 600.0
const MIN_EXE_SIZE := 50_000_000

var local_build := 0
var remote_build := 0
var state := "idle"  # idle, checking, downloading, ready, disabled
var http := HTTPRequest.new()
var exe_dir := ""
var update_path := ""


func _ready() -> void:
	local_build = read_local_build()
	if not OS.has_feature("windows") or not OS.has_feature("template"):
		state = "disabled"
		return
	exe_dir = OS.get_executable_path().get_base_dir()
	update_path = exe_dir.path_join("IdleARPG.update.exe")
	# Clean up what the last update left behind.
	DirAccess.remove_absolute(exe_dir.path_join("IdleARPG.old.exe"))
	DirAccess.remove_absolute(update_path)
	http.timeout = 900.0
	http.request_completed.connect(_on_request_completed)
	add_child(http)
	var timer := Timer.new()
	timer.wait_time = CHECK_EVERY
	timer.autostart = true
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


func check() -> void:
	if state != "idle":
		return
	state = "checking"
	http.download_file = ""
	if http.request(_url("version.json") + "?t=%d" % int(Time.get_unix_time_from_system())) != OK:
		state = "idle"


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if state == "checking":
		state = "idle"
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if not parsed is Dictionary:
			return
		remote_build = int(parsed.get("build", 0))
		if remote_build > local_build:
			state = "downloading"
			status_changed.emit("Downloading update (build %d)..." % remote_build)
			http.download_file = update_path
			if http.request(_url("IdleARPG.exe")) != OK:
				state = "idle"
	elif state == "downloading":
		var f := FileAccess.open(update_path, FileAccess.READ)
		var size := f.get_length() if f != null else 0
		f = null
		if result == HTTPRequest.RESULT_SUCCESS and code == 200 and size > MIN_EXE_SIZE:
			state = "ready"
			status_changed.emit("Update ready (build %d). Installs after this run." % remote_build)
		else:
			state = "idle"
			DirAccess.remove_absolute(update_path)
			status_changed.emit("Update download failed. Will try again later.")


## Swaps the new exe in and restarts the game. Returns false if it couldn't.
func apply_and_restart() -> bool:
	if state != "ready":
		return false
	var current := OS.get_executable_path()
	var old := exe_dir.path_join("IdleARPG.old.exe")
	DirAccess.remove_absolute(old)
	if DirAccess.rename_absolute(current, old) != OK:
		status_changed.emit("Couldn't install the update. Will try again later.")
		state = "idle"
		return false
	if DirAccess.rename_absolute(update_path, current) != OK:
		DirAccess.rename_absolute(old, current)
		status_changed.emit("Couldn't install the update. Will try again later.")
		state = "idle"
		return false
	OS.create_process(current, [])
	get_tree().quit()
	return true
