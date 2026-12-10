extends SceneTree
## Plays a fresh character for many runs with simple automatic choices
## (take the passive that adds the most DPS and life, equip upgrades, add
## new skills and supports) to check that progression feels sensible.
## Usage: godot --headless --script res://tools/progression_check.gd -- --runs 80

func _initialize() -> void:
	var runs := 80
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2 and args[0] == "--runs":
		runs = int(args[1])
	var data := GameData.get_shared()
	var p := Profile.load_or_create(data, "user://progression_check.json")
	p.d = p.new_character()
	for i in runs:
		_auto_build(p)
		var sim := CombatSim.new(p.build(), p.zone(), i + 1, data)
		sim.loot_enabled = true
		sim.owned_supports = p.d["owned_supports"]
		var r := sim.run()
		var zone_before := p.zone()
		var s := p.apply_run(r)
		var nums := TextFormat.key_numbers(p.build())
		print("run %3d  lvl %2d  %-18s %-8s %5.0fs  kills %3d/%3d  dps %6.1f  life %4d  items %2d  gems %d %s" % [i + 1, p.level(), zone_before, "CLEAR" if r["cleared"] else ("DIED" if r["died"] else "TIME"), r["time"], r["kills"], r["monsters"], nums["DPS"], nums["Life"], p.inventory().size(), p.d["owned_supports"].size(), ("-> " + s["moved_to"]) if s["moved_to"] != "" else ""])
	quit()


func _score(b: CharacterBuild) -> float:
	var n := TextFormat.key_numbers(b)
	var res: float = (n["Fire res"] + n["Cold res"] + n["Lightning res"]) / 3.0
	return n["DPS"] * 2.0 + n["Life"] + n["Armour"] * 0.3 + res * 3.0


func _auto_build(p: Profile) -> void:
	# Skills: use the best two unlocked skills, with supports.
	var unlocked := p.unlocked_skills()
	var best_skills: Array = []
	for id in unlocked:
		var trial := CharacterBuild.from_dict({"class": "revenant", "level": p.level(), "skills": [{"id": id}]}, p.data)
		best_skills.append([trial.get_skill(id).tooltip_dps(), id])
	best_skills.sort_custom(func(a, b): return a[0] > b[0])
	var skills: Array = []
	for pair in best_skills.slice(0, 2):
		var id: String = pair[1]
		var sups: Array = []
		for sup in p.d["owned_supports"]:
			var req: Array = p.data.supports[sup].get("requires", [])
			if (req.is_empty() or req.any(func(t): return p.data.skills[id]["tags"].has(t))) and sups.size() < int(p.data.skills[id]["support_slots"]):
				sups.append(sup)
		skills.append({"id": id, "supports": sups})
	p.d["skills"] = skills
	p.d["rules"] = [{"if": "life_below", "value": 45, "do": "flask"}, {"if": "always", "do": "skill", "skill": skills[0]["id"]}]
	if skills.size() > 1:
		p.d["rules"].insert(1, {"if": "target_rarity", "value": ["rare", "boss"], "do": "skill", "skill": skills[1]["id"]})
	# Gear: equip anything that scores better.
	var improved := true
	while improved:
		improved = false
		var base := _score(p.build())
		for item in p.inventory().duplicate():
			var items: Dictionary = p.d["equipped"].duplicate()
			items[item["slot"]] = item
			if _score(p.build_with({"items": items.values()})) > base + 1.0:
				p.equip(int(item["uid"]))
				improved = true
				break
	# Passives: greedy best node.
	while p.passive_points_free() > 0:
		var best := ""
		var best_score := -INF
		for id in p.data.passives:
			if p.can_allocate(id):
				var with: Array = p.d["passives"].duplicate()
				with.append(id)
				var sc := _score(p.build_with({"passives": with}))
				if sc > best_score:
					best_score = sc
					best = id
		if best == "":
			break
		p.d["passives"].append(best)
	# Keep the inventory from filling up.
	if p.inventory().size() > 40:
		p.discard_all("magic")
