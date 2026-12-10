extends SceneTree
## Runs builds through a zone from the command line and prints the results.
##
## Usage (from the project folder):
##   godot --headless --script res://tools/simulate.gd -- --zone bone_orchard --runs 5
##   godot --headless --script res://tools/simulate.gd -- --build res://builds/butcher.json --csv
## Without --build it runs every build in res://builds/.


func _initialize() -> void:
	var args := _parse(OS.get_cmdline_user_args())
	var zone: String = args.get("zone", "bone_orchard")
	var runs := int(args.get("runs", "3"))
	var csv := args.has("csv")
	var paths: Array[String] = []
	if args.has("build"):
		paths.append(args["build"])
	else:
		for f in DirAccess.get_files_at("res://builds/"):
			if f.ends_with(".json"):
				paths.append("res://builds/" + f)

	var data := GameData.get_shared()
	if not data.errors.is_empty():
		quit(1)
		return
	if csv:
		print(SimReport.csv_header())
	for path in paths:
		var b := CharacterBuild.load_file(path, data)
		if not csv:
			print(SimReport.build_sheet(b))
		for i in runs:
			var r := CombatSim.new(b, zone, i + 1, data).run()
			print(SimReport.csv_row(r) if csv else SimReport.text(r))
		if not csv:
			print("")
	quit(0)


func _parse(raw: PackedStringArray) -> Dictionary:
	var out := {}
	var i := 0
	while i < raw.size():
		var key := raw[i].trim_prefix("--")
		if i + 1 < raw.size() and not raw[i + 1].begins_with("--"):
			out[key] = raw[i + 1]
			i += 2
		else:
			out[key] = "true"
			i += 1
	return out
