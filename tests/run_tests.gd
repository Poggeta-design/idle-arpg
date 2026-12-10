extends SceneTree
## Automated checks for the stat engine, data files, builds and simulation.
## Run: godot --headless --script res://tests/run_tests.gd
## Exits with code 1 if anything fails.

var passed := 0
var failed: Array[String] = []


func _initialize() -> void:
	for method in get_method_list():
		var n: String = method["name"]
		if n.begins_with("test_"):
			call(n)
	print("\n%d passed, %d failed" % [passed, failed.size()])
	for f in failed:
		print("  FAIL " + f)
	quit(0 if failed.is_empty() else 1)


func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed.append(label)


func near(a: float, b: float, label: String, tolerance := 0.001) -> void:
	check(absf(a - b) <= tolerance, "%s (got %s, expected %s)" % [label, a, b])


# --- Stat engine ------------------------------------------------------------

func test_stat_formula() -> void:
	var s := StatBlock.new()
	s.set_base("damage", 10)
	s.add(Modifier.create("damage", Modifier.Kind.FLAT, 5))
	s.add(Modifier.create("damage", Modifier.Kind.INCREASED, 50))
	s.add(Modifier.create("damage", Modifier.Kind.INCREASED, 50))
	s.add(Modifier.create("damage", Modifier.Kind.MORE, 20))
	s.add(Modifier.create("damage", Modifier.Kind.MORE, 10))
	# (10 + 5) * (1 + 0.5 + 0.5) * 1.2 * 1.1 = 39.6
	near(s.compute("damage"), 39.6, "flat, increased and more combine correctly")


func test_increased_adds_but_more_multiplies() -> void:
	var inc := StatBlock.new()
	inc.set_base("x", 100)
	inc.add(Modifier.create("x", Modifier.Kind.INCREASED, 50))
	inc.add(Modifier.create("x", Modifier.Kind.INCREASED, 50))
	var more := StatBlock.new()
	more.set_base("x", 100)
	more.add(Modifier.create("x", Modifier.Kind.MORE, 50))
	more.add(Modifier.create("x", Modifier.Kind.MORE, 50))
	near(inc.compute("x"), 200.0, "two 50% increased give 200")
	near(more.compute("x"), 225.0, "two 50% more give 225")


func test_tags_filter_modifiers() -> void:
	var s := StatBlock.new()
	s.add(Modifier.create("damage", Modifier.Kind.INCREASED, 100, ["Fire"]))
	near(s.compute("damage", ["Spell", "Fire"], 10), 20.0, "fire bonus applies to fire")
	near(s.compute("damage", ["Spell", "Cold"], 10), 10.0, "fire bonus skips cold")


func test_parent_block() -> void:
	var parent := StatBlock.new()
	parent.set_base("life", 100)
	parent.add(Modifier.create("life", Modifier.Kind.FLAT, 20))
	var child := StatBlock.new(parent)
	child.add(Modifier.create("life", Modifier.Kind.MORE, 50))
	near(child.compute("life"), 180.0, "child sees parent's base and modifiers")
	near(parent.compute("life"), 120.0, "parent doesn't see child's modifiers")


func test_negative_increased_floors_at_zero() -> void:
	var s := StatBlock.new()
	s.set_base("x", 10)
	s.add(Modifier.create("x", Modifier.Kind.INCREASED, -150))
	near(s.compute("x"), 0.0, "heavy reductions floor at zero")


func test_modifier_from_dict() -> void:
	var m := Modifier.from_dict({"stat": "speed", "kind": "increased", "value": 10, "tags": "Attack|Melee"})
	check(m.kind == Modifier.Kind.INCREASED, "kind parsed from text")
	check(m.tags == ["Attack", "Melee"], "tags parsed from a spreadsheet cell")


# --- Data and builds --------------------------------------------------------

func test_data_loads_cleanly() -> void:
	var data := GameData.get_shared()
	check(data.errors.is_empty(), "data files load without errors: %s" % ", ".join(data.errors))
	check(data.skills.size() >= 5, "at least 5 skills")
	check(data.affixes.size() >= 30, "affix table loaded from CSV")
	check(data.monsters.has("ghoul"), "monster table loaded from CSV")


func test_example_builds_are_valid() -> void:
	for f in DirAccess.get_files_at("res://builds/"):
		if f.ends_with(".json"):
			var b := CharacterBuild.load_file("res://builds/" + f)
			check(b.is_valid(), "%s is valid: %s" % [f, ", ".join(b.errors)])


func test_build_catches_disconnected_passive() -> void:
	var b := CharacterBuild.from_dict({"class": "revenant", "level": 10, "passives": ["a1", "a_key"]})
	check(not b.is_valid(), "a keystone with no path to it is rejected")


func test_build_catches_wrong_support() -> void:
	var b := CharacterBuild.from_dict({"class": "revenant", "level": 5, "skills": [{"id": "strike", "supports": ["multiple_projectiles"]}]})
	check(not b.is_valid(), "a projectile support on a melee skill is rejected")


func test_keystone_flag() -> void:
	var b := CharacterBuild.from_dict({"class": "revenant", "level": 10, "passives": ["a1", "a2", "a_notable", "a3", "a4", "a_key"], "skills": [{"id": "strike", "supports": ["critical_edge"]}]})
	near(b.get_skill("strike").crit_chance(), 0.0, "Measured Hand stops crits")


func test_support_only_affects_its_skill() -> void:
	var b := CharacterBuild.from_dict({"class": "revenant", "level": 1, "skills": [{"id": "strike", "supports": ["brutal_force"]}, {"id": "cleave", "supports": []}]})
	var strike := b.get_skill("strike")
	var bare := CharacterBuild.from_dict({"class": "revenant", "level": 1, "skills": [{"id": "strike"}, {"id": "cleave"}]})
	near(strike.average_hit()["total"], bare.get_skill("strike").average_hit()["total"] * 1.3, "Butchery adds 30% more to Strike", 0.01)
	near(b.get_skill("cleave").average_hit()["total"], bare.get_skill("cleave").average_hit()["total"], "Butchery doesn't touch Cleave")


func test_item_generator() -> void:
	var data := GameData.get_shared()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 200:
		var item := ItemGenerator.roll(data, rng, "amulet", 40, "rare")
		var groups := {}
		var prefixes := 0
		for a in item["affixes"]:
			var row: Dictionary = data.affixes[a["id"]]
			check(not groups.has(row["group"]), "no duplicate affix groups")
			groups[row["group"]] = true
			if row["affix"] == "prefix":
				prefixes += 1
			check(a["value"] >= row["min"] and a["value"] <= row["max"], "rolled value in range")
		check(prefixes <= 3, "at most 3 prefixes")
		var b := CharacterBuild.from_dict({"class": "revenant", "level": 1, "items": [item]})
		check(b.is_valid(), "generated item is accepted by a build")


# --- Simulation -------------------------------------------------------------

func test_sim_is_deterministic() -> void:
	var b := CharacterBuild.load_file("res://builds/butcher.json")
	var r1 := CombatSim.new(b, "ashen_road", 7).run()
	var r2 := CombatSim.new(b, "ashen_road", 7).run()
	check(r1["time"] == r2["time"] and r1["damage_dealt"] == r2["damage_dealt"], "same seed, same result")


func test_example_build_clears_starter_zone() -> void:
	var b := CharacterBuild.load_file("res://builds/butcher.json")
	var r := CombatSim.new(b, "ashen_road", 1).run()
	check(r["cleared"], "Butcher clears the Ashen Road")


func test_stronger_build_clears_faster() -> void:
	var weak := {"name": "Weak", "class": "revenant", "level": 12, "skills": [{"id": "strike"}], "rules": [{"if": "always", "do": "skill", "skill": "strike"}]}
	var strong := weak.duplicate(true)
	strong["name"] = "Strong"
	strong["skills"] = [{"id": "strike", "supports": ["brutal_force", "swift_assault"]}]
	var rw := CombatSim.new(CharacterBuild.from_dict(weak), "ashen_road", 3).run()
	var rs := CombatSim.new(CharacterBuild.from_dict(strong), "ashen_road", 3).run()
	check(rs["dps"] > rw["dps"], "supports raise real DPS (%.1f vs %.1f)" % [rs["dps"], rw["dps"]])


func test_level_1_dies_in_hard_zone() -> void:
	var b := CharacterBuild.from_dict({"name": "Fresh", "class": "revenant", "level": 1, "skills": [{"id": "strike"}], "rules": [{"if": "always", "do": "skill", "skill": "strike"}]})
	var r := CombatSim.new(b, "bone_orchard", 1).run()
	check(r["died"] and r["killer"] != "", "an underpowered character dies and the killer is recorded")


# --- Save game --------------------------------------------------------------

func _fresh_profile() -> Profile:
	var p := Profile.load_or_create(GameData.get_shared(), "user://test_profile_does_not_exist.json")
	p.d = p.new_character()
	return p


func test_new_character_is_valid() -> void:
	var p := _fresh_profile()
	check(p.build().is_valid(), "a new character's build is valid: %s" % ", ".join(p.build().errors))
	check(p.passive_points_free() == 0, "level 1 has no passive points")


func test_leveling_gives_points() -> void:
	var p := _fresh_profile()
	var gained := p.add_xp(Profile.xp_to_next(1) + Profile.xp_to_next(2))
	check(gained == 2 and p.level() == 3, "XP raises the level")
	check(p.passive_points_free() == 2, "each level gives a passive point")
	check(p.allocate("a1"), "can take a node next to the start")
	check(not p.allocate("a_key"), "can't take a node that isn't connected")
	check(p.allocate("a2"), "can take the next node along")
	check(not p.can_refund("a1"), "can't refund a node others depend on")
	check(p.refund("a2") and p.refund("a1"), "can refund from the end of the path")


func test_run_rewards_and_unlocks() -> void:
	var p := _fresh_profile()
	p.d["level"] = 15
	p.set_loot_filter("all")
	var data := GameData.get_shared()
	var sim := CombatSim.new(CharacterBuild.load_file("res://builds/butcher.json"), "ashen_road", 5, data)
	sim.loot_enabled = true
	var r := sim.run()
	check(r["cleared"], "Butcher clears the first zone")
	check(not r["loot"].is_empty(), "the boss drops items")
	var s := p.apply_run(r)
	check(p.inventory().size() == r["loot"].size(), "loot goes to the inventory")
	check(p.d["unlocked_zones"].has(data.zone_order()[1]), "clearing a zone unlocks the next")
	check(s["moved_to"] == data.zone_order()[1], "push forward moves to the next zone")
	var item: Dictionary = p.inventory()[0]
	p.equip(int(item["uid"]))
	check(p.d["equipped"][item["slot"]]["uid"] == item["uid"], "equipping moves the item to its slot")
	check(p.build().is_valid(), "the build stays valid with dropped gear")


func test_loot_does_not_change_the_fight() -> void:
	var data := GameData.get_shared()
	var b := CharacterBuild.load_file("res://builds/butcher.json")
	var plain := CombatSim.new(b, "ashen_road", 9, data).run()
	var with_loot := CombatSim.new(b, "ashen_road", 9, data)
	with_loot.loot_enabled = true
	var r := with_loot.run()
	check(plain["time"] == r["time"] and plain["kills"] == r["kills"], "loot rolls don't change the fight's outcome")


func test_skill_and_rule_editing() -> void:
	var p := _fresh_profile()
	p.d["level"] = 10
	p.d["owned_supports"] = ["brutal_force"]
	p.set_skills([{"id": "cleave", "supports": ["brutal_force"]}, {"id": "fireball", "supports": []}])
	check(p.build().is_valid(), "chosen skills and supports make a valid build: %s" % ", ".join(p.build().errors))
	check(not p.d["rules"].any(func(r): return r.get("skill", "") == "strike"), "rules for removed skills are dropped")
	check(p.d["rules"].any(func(r): return r.get("do", "") == "skill"), "there is always at least one skill rule")


# --- Combat mechanics and the new tree ------------------------------------------

func _mech_build(stat: String, value: float, skill := "strike", level := 20) -> CharacterBuild:
	var b := CharacterBuild.from_dict({"name": "Mech", "class": "revenant", "level": level, "skills": [{"id": skill}], "rules": [{"if": "always", "do": "skill", "skill": skill}]})
	if stat != "":
		b.stats.add(Modifier.create(stat, Modifier.Kind.FLAT, value))
	return b


func test_old_passive_ids_still_exist() -> void:
	var data := GameData.get_shared()
	for id in ["a1", "a2", "a_notable", "a_key", "b_key", "c_key", "a_c0_0", "a_c1_4", "c_c8_4", "ring0_0", "ring2_1"]:
		check(data.passives.has(id), "old passive %s still exists, so saves keep working" % id)
	check(data.passives.size() >= 140, "the tree is bigger (%d nodes)" % data.passives.size())
	var keystones := data.passives.values().filter(func(n): return n["type"] == "keystone").size()
	check(keystones >= 7, "at least 7 keystones (%d)" % keystones)


func test_every_passive_is_reachable() -> void:
	var data := GameData.get_shared()
	var reached := {"start_revenant": true}
	var frontier: Array = ["start_revenant"]
	while not frontier.is_empty():
		var cur = frontier.pop_back()
		for l in data.passives[cur]["links"]:
			if not reached.has(l):
				reached[l] = true
				frontier.append(l)
	check(reached.size() == data.passives.size(), "every passive connects to the start (%d of %d)" % [reached.size(), data.passives.size()])
	for id in data.passives:
		for md in data.passives[id].get("modifiers", []):
			check(TextFormat.modifier(Modifier.from_dict(md)) != "", "passive %s has readable text" % id)


func test_new_mechanics_do_nothing_by_default() -> void:
	var r := CombatSim.new(_mech_build("", 0), "rat_warrens", 4).run()
	check(r["blocks"] == 0 and r["culls"] == 0 and r["ignites"] == 0 and r["leeched"] == 0.0, "no mechanics without stats")


func test_life_leech_heals() -> void:
	var r := CombatSim.new(_mech_build("life_leech", 5), "rat_warrens", 4).run()
	check(r["leeched"] > 0.0, "leech heals the character (%.1f)" % r["leeched"])


func test_block_stops_hits() -> void:
	var plain := CombatSim.new(_mech_build("", 0), "rat_warrens", 4).run()
	var blocky := CombatSim.new(_mech_build("block_chance", 60), "rat_warrens", 4).run()
	check(blocky["blocks"] > 0, "block chance blocks hits (%d)" % blocky["blocks"])
	check(blocky["damage_taken"] < plain["damage_taken"], "blocking means less damage taken")


func test_block_is_capped() -> void:
	var sim := CombatSim.new(_mech_build("block_chance", 200), "rat_warrens", 4)
	near(sim.ps["block_chance"], 75.0, "block chance caps at 75%")


func test_culling_strike() -> void:
	var r := CombatSim.new(_mech_build("cull", 30), "rat_warrens", 4).run()
	check(r["culls"] > 0, "culling strike finishes off weakened monsters (%d)" % r["culls"])


func test_ignite_burns() -> void:
	var r := CombatSim.new(_mech_build("ignite_chance", 100, "fireball", 15), "rat_warrens", 4).run()
	check(r["ignites"] > 0, "fire hits ignite (%d)" % r["ignites"])


func test_chill_and_shock() -> void:
	var b := _mech_build("chill_chance", 100)
	var sim := CombatSim.new(b, "rat_warrens", 4)
	var m: Fighter = sim.enemies[0]
	var h := {}
	sim._apply_ailments(m, {"cold": 10.0, "lightning": 10.0}, 20.0, "strike", h)
	check(m.chill_timer > 0.0 and h.get("chill", false), "cold damage chills")
	check(m.shock_timer == 0.0, "no shock without shock chance")
	m.shock_timer = 1.0
	var before := m.life
	m.take_damage({"fire": 10.0})
	near(before - m.life, 10.0 * (1.0 + Fighter.SHOCK_EFFECT) * (1.0 - m.resists["fire"] / 100.0), "shocked monsters take more damage", 0.01)


func test_corpse_explosion() -> void:
	var sim := CombatSim.new(_mech_build("corpse_explode", 50), "rat_warrens", 4)
	var r := sim.run()
	check(r["cleared"] or r["died"] or r["time"] > 0.0, "a run with exploding corpses finishes")


func test_damage_reduction() -> void:
	var sim := CombatSim.new(_mech_build("damage_reduction", 40), "rat_warrens", 4)
	var before := sim.player.life
	sim.player.take_damage({"chaos": 100.0})
	near(before - sim.player.life, 60.0, "40% less damage taken")


func test_item_judging_and_filter() -> void:
	var p := _fresh_profile()
	var helm := {"slot": "helmet", "name": "Test Helm", "rarity": "magic", "item_level": 1, "affixes": [{"id": "life_1", "value": 15}]}
	check(p.evaluate_item(helm)["upgrade"], "anything in an empty slot is an upgrade")
	var worse := {"slot": "weapon", "name": "Bad Blade", "rarity": "magic", "item_level": 1, "affixes": [{"id": "life_regen_1", "value": 1}]}
	check(not p.evaluate_item(worse)["upgrade"], "a weaker weapon is not an upgrade")
	p.set_loot_filter("upgrades")
	check(not p.keeps(worse, false) and p.keeps(helm, true), "upgrades-only filter keeps only upgrades")
	p.set_loot_filter("smart")
	check(p.keeps({"rarity": "rare"}, false), "smart filter keeps rares")
	var r := {"zone": "ashen_road", "kills": 3, "died": false, "cleared": false, "xp": 1.0, "loot": [worse.duplicate(true), helm.duplicate(true)], "gems": []}
	var s := p.apply_run(r)
	check(s["filtered"] == 1 and s["items"] == 1 and s["upgrades"] == 1, "the filter salvages the weak item and keeps the upgrade")
	check(p.new_item_count() == 1 and p.upgrade_item_count() == 1, "new items are counted for the Gear button")
	p.mark_items_seen()
	check(p.new_item_count() == 0, "opening the gear window marks items seen")


func test_drop_rates_are_low() -> void:
	var data := GameData.get_shared()
	var b := CharacterBuild.load_file("res://builds/butcher.json")
	var total := 0
	for seed in 10:
		var sim := CombatSim.new(b, "ashen_road", seed + 1, data)
		sim.loot_enabled = true
		total += sim.run()["loot"].size()
	check(total / 10.0 <= 6.0, "a starter run drops a handful of items, not dozens (%.1f per run)" % (total / 10.0))


# --- Interface ---------------------------------------------------------------

func test_ui_assets_load() -> void:
	check(UiTheme.get_theme() != null, "the interface theme builds")
	check(UiTheme.font("title") != ThemeDB.fallback_font, "the title font loads")
	for name in ["click", "equip", "discard", "loot_magic", "loot_rare", "loot_gem", "upgrade", "levelup", "passive", "refund", "boss", "clear", "death"]:
		check(ResourceLoader.exists("res://assets/sfx/%s.wav" % name), "sound %s exists" % name)
	for id in GameData.get_shared().monsters:
		check(Art.monster(id) != null, "monster %s has a sprite" % id)
	for z in GameData.get_shared().zones:
		check(not Art.floors(z).is_empty(), "zone %s has floor tiles" % z)


func test_item_card_shows_ranges() -> void:
	var data := GameData.get_shared()
	var card := TextFormat.item_card({"slot": "helmet", "name": "Test", "rarity": "rare", "item_level": 10, "affixes": [{"id": "life_1", "value": 15}]}, data, "Equipped")
	check(card["body"].contains("10-19") and card["body"].contains("T3"), "item cards show roll range and tier: %s" % card["body"])
	check(card["tag"] == "Equipped" and card["kind"] == "rare", "item cards carry the tag and rarity")
