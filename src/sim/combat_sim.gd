class_name CombatSim
extends RefCounted
## Runs one character through one zone on a fixed tick.
##
## The simulation never touches graphics. The battle view (step 3) will call
## step() once per tick and draw `player`, `enemies` and `events`. Offline
## progress and the build tester call run() to play a whole zone instantly.
## The same seed always gives the same result.

const DT := 0.1
const AGGRO_RANGE := 10.0
const FLASK_MAX_CHARGES := 3
const FLASK_HEAL := 0.5
const FLASK_COOLDOWN := 1.0
const KILLS_PER_FLASK_CHARGE := 4
const RARITY_ORDER := {"normal": 0, "magic": 1, "rare": 2, "boss": 3}

var data: GameData
var build: CharacterBuild
var zone_id: String
var zone: Dictionary
var rng := RandomNumberGenerator.new()
var seed_value: int

var time := 0.0
var player: Fighter
var enemies: Array[Fighter] = []
## What happened during the last tick, for the battle view to animate.
var events: Array = []

var flask_charges := FLASK_MAX_CHARGES
var flask_timer := 0.0
var kills_since_charge := 0

var kills := 0
var xp := 0.0
var damage_dealt := 0.0
var damage_taken := 0.0
var flasks_used := 0
var crits := 0
var hits := 0
var by_skill := {}
var killer := ""
var killing_blow := 0.0
var finished := false
## Items and support gems that dropped this run.
var loot_enabled := false
var owned_supports: Array = []
var loot: Array = []
var gems: Array = []
var loot_rng := RandomNumberGenerator.new()


func _init(p_build: CharacterBuild, p_zone_id: String, p_seed: int = 1, p_data: GameData = null) -> void:
	data = p_data if p_data != null else GameData.get_shared()
	build = p_build
	zone_id = p_zone_id
	zone = data.zones[zone_id]
	seed_value = p_seed
	rng.seed = p_seed
	loot_rng.seed = p_seed * 31 + 7
	_spawn_player()
	_spawn_zone()


func _spawn_player() -> void:
	player = Fighter.new()
	player.is_player = true
	player.name = build.name
	player.max_life = build.max_life()
	player.life = player.max_life
	player.max_mana = build.max_mana()
	player.mana = player.max_mana
	player.life_regen = 0.0 if build.stats.has_flag("flag_no_life_regen") else build.stats.compute("life_regen")
	player.mana_regen = build.stats.compute("mana_regen")
	player.armour = build.stats.compute("armour")
	player.move_speed = build.stats.compute("move_speed")
	for t in player.resists:
		player.resists[t] = build.resistance(t)
	for s in build.skills:
		by_skill[s.id] = {"damage": 0.0, "uses": 0}


func _spawn_zone() -> void:
	var level := int(zone["level"])
	var spacing := float(zone.get("pack_spacing", 14))
	var size_range: Array = zone["pack_size"]
	var pool: Array = zone["monsters"]
	for i in int(zone["packs"]):
		var center := Vector2(spacing * (i + 1), rng.randf_range(-4.0, 4.0))
		for j in rng.randi_range(int(size_range[0]), int(size_range[1])):
			var rarity := "normal"
			var r := rng.randf()
			if r < float(zone.get("rare_chance", 0)):
				rarity = "rare"
			elif r < float(zone.get("rare_chance", 0)) + float(zone.get("magic_chance", 0)):
				rarity = "magic"
			var offset := Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
			enemies.append(_make_monster(pool[rng.randi() % pool.size()], rarity, level, center + offset))
	var boss_id: String = zone.get("boss", "")
	if boss_id != "":
		var boss_pos := Vector2(spacing * (int(zone["packs"]) + 1) + 6.0, 0.0)
		enemies.append(_make_monster(boss_id, "boss", level, boss_pos))


func _make_monster(monster_id: String, rarity: String, level: int, at: Vector2) -> Fighter:
	var row: Dictionary = data.monsters[monster_id]
	var mult: Dictionary = data.rarities[rarity]
	var m := Fighter.new()
	m.monster_id = monster_id
	m.name = String(row["name"])
	m.rarity = rarity
	m.pos = at
	m.max_life = float(row["life"]) * pow(1.075, level - 1) * float(mult["life"])
	m.life = m.max_life
	m.damage = float(row["damage"]) * pow(1.055, level - 1) * float(mult["damage"])
	m.damage_type = String(row["damage_type"])
	m.attack_time = float(row["attack_time"])
	m.attack_range = float(row["range"])
	m.move_speed = float(row["move_speed"])
	m.armour = float(row["armour"]) * pow(1.06, level - 1)
	m.resists["fire"] = float(row["fire_res"])
	m.resists["cold"] = float(row["cold_res"])
	m.resists["lightning"] = float(row["lightning_res"])
	m.xp = float(row["xp"]) * pow(1.12, level - 1) * float(mult["xp"])
	m.action_timer = rng.randf_range(0.0, m.attack_time)
	if rarity == "rare":
		var mods: Dictionary = data.rarities["rare_mods"]
		var keys := mods.keys()
		m.rare_mod = keys[rng.randi() % keys.size()]
		var mod: Dictionary = mods[m.rare_mod]
		m.attack_time /= float(mod.get("attack_speed", 1.0))
		m.move_speed *= float(mod.get("move_speed", 1.0))
		m.armour += float(mod.get("armour_add", 0.0))
		m.damage *= float(mod.get("damage", 1.0))
		for t in ["fire", "cold", "lightning"]:
			m.resists[t] += float(mod.get("res_add", 0.0))
	return m


## Plays the whole zone. Stops when it's cleared, the character dies, or time runs out.
func run(max_time: float = 600.0) -> Dictionary:
	while not finished and time < max_time:
		step()
	return result()


## Advances the simulation by one tick of DT seconds.
func step() -> void:
	if finished:
		return
	events.clear()
	time += DT
	_player_tick()
	for e in enemies:
		if e.is_alive():
			_monster_tick(e)
			if not player.is_alive():
				break
	if not player.is_alive() or _alive_count() == 0:
		finished = true


func _alive_count() -> int:
	var n := 0
	for e in enemies:
		if e.is_alive():
			n += 1
	return n


# --- Player behavior --------------------------------------------------------

func _player_tick() -> void:
	player.life = minf(player.max_life, player.life + player.life_regen * DT)
	player.mana = minf(player.max_mana, player.mana + player.mana_regen * DT)
	flask_timer -= DT
	_check_flask()
	player.action_timer -= DT

	var target := _pick_target()
	if target == null:
		return
	if player.action_timer > 0.0:
		return

	var skill := _choose_skill(target)
	if skill == null:
		# Nothing usable right now. If that's only because of mana, hold
		# position and wait for it to come back instead of walking into melee.
		if not _waiting_on_mana(target):
			player.move_toward_point(target.pos, 1.0, DT)
		return
	if skill.delivery() == "nova":
		if _enemies_within(player.pos, skill.radius()).is_empty():
			player.move_toward_point(target.pos, skill.radius() * 0.6, DT)
			return
	elif player.distance_to(target) > skill.skill_range():
		player.move_toward_point(target.pos, skill.skill_range() * 0.9, DT)
		return
	_use_skill(skill, target)


func _check_flask() -> void:
	if flask_charges <= 0 or flask_timer > 0.0:
		return
	for rule in build.rules:
		if rule.get("do", "") == "flask" and _condition_met(rule, null):
			flask_charges -= 1
			flasks_used += 1
			flask_timer = FLASK_COOLDOWN
			player.life = minf(player.max_life, player.life + player.max_life * FLASK_HEAL)
			events.append({"type": "flask"})
			return


func _choose_skill(target: Fighter) -> SkillInstance:
	for rule in build.rules:
		if rule.get("do", "") != "skill":
			continue
		var skill := build.get_skill(String(rule.get("skill", "")))
		if skill == null or not _can_afford(skill):
			continue
		if _condition_met(rule, target):
			return skill
	return null


func _waiting_on_mana(target: Fighter) -> bool:
	for rule in build.rules:
		if rule.get("do", "") != "skill":
			continue
		var skill := build.get_skill(String(rule.get("skill", "")))
		if skill != null and not _can_afford(skill) and _condition_met(rule, target):
			return true
	return false


func _can_afford(skill: SkillInstance) -> bool:
	if build.stats.has_flag("flag_blood_magic"):
		return player.life > skill.mana_cost() + 1.0
	return player.mana >= skill.mana_cost()


## Rule conditions. Add new ones here and they can be used in any build file.
func _condition_met(rule: Dictionary, target: Fighter) -> bool:
	match String(rule.get("if", "always")):
		"always":
			return true
		"life_below":
			return player.life / player.max_life * 100.0 < float(rule.get("value", 50))
		"mana_above":
			return player.mana / maxf(1.0, player.max_mana) * 100.0 > float(rule.get("value", 50))
		"enemies_within":
			return _enemies_within(player.pos, float(rule.get("radius", 4))).size() >= int(rule.get("count", 3))
		"target_rarity":
			return target != null and rule.get("value", []).has(target.rarity)
	return false


func _pick_target() -> Fighter:
	var best: Fighter = null
	var best_score := INF
	for e in enemies:
		if not e.is_alive():
			continue
		var score := player.distance_to(e)
		match build.target_priority:
			"lowest_life":
				if score < AGGRO_RANGE:
					score = e.life - 100000.0
			"highest_rarity":
				if score < AGGRO_RANGE:
					score -= RARITY_ORDER[e.rarity] * 1000.0
		if score < best_score:
			best_score = score
			best = e
	return best


func _enemies_within(center: Vector2, radius: float) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for e in enemies:
		if e.is_alive() and e.pos.distance_to(center) <= radius:
			out.append(e)
	return out


func _use_skill(skill: SkillInstance, target: Fighter) -> void:
	if build.stats.has_flag("flag_blood_magic"):
		player.life -= skill.mana_cost()
	else:
		player.mana -= skill.mana_cost()
	player.action_timer = skill.use_time()
	by_skill[skill.id]["uses"] += 1

	var struck: Array[Fighter] = []
	if skill.delivery() == "nova":
		struck = _enemies_within(player.pos, skill.radius())
	else:
		var primaries: Array[Fighter] = [target]
		if skill.projectile_count() > 1:
			var others := _enemies_within(player.pos, skill.skill_range())
			others.erase(target)
			others.sort_custom(func(a, b): return player.distance_to(a) < player.distance_to(b))
			for o in others.slice(0, skill.projectile_count() - 1):
				primaries.append(o)
		for p in primaries:
			if not struck.has(p):
				struck.append(p)
			if skill.radius() > 0.0:
				for e in _enemies_within(p.pos, skill.radius()):
					if not struck.has(e):
						struck.append(e)

	var hit := skill.roll_hit(rng)
	if hit["crit"]:
		crits += 1
	hits += 1
	var event := {
		"type": "skill",
		"skill": skill.id,
		"delivery": skill.delivery(),
		"damage_type": skill.main_damage_type(),
		"radius": skill.radius(),
		"from": player.pos,
		"primaries": [],
		"hits": [],
		"crit": hit["crit"],
	}
	if skill.delivery() != "nova":
		event["primaries"] = [target.pos]
		for e in struck:
			if e != target and e.pos.distance_to(player.pos) <= skill.skill_range() and event["primaries"].size() < skill.projectile_count():
				event["primaries"].append(e.pos)
	for e in struck:
		var dealt := e.take_damage(hit["by_type"])
		damage_dealt += dealt
		by_skill[skill.id]["damage"] += dealt
		e.aggro = true
		e.hit_flash = 0.15
		event["hits"].append({"fighter": e, "pos": e.pos, "amount": dealt})
		if not e.is_alive():
			_on_kill(e)
	events.push_front(event)


func _on_kill(e: Fighter) -> void:
	kills += 1
	xp += e.xp
	events.append({"type": "kill", "fighter": e, "pos": e.pos, "rarity": e.rarity})
	if loot_enabled:
		_roll_loot(e)
	kills_since_charge += 1
	if kills_since_charge >= KILLS_PER_FLASK_CHARGE:
		kills_since_charge = 0
		flask_charges = mini(FLASK_MAX_CHARGES, flask_charges + 1)


## Drops use their own random generator so turning loot on doesn't change the fight.
func _roll_loot(e: Fighter) -> void:
	var cfg: Dictionary = data.loot
	if loot_rng.randf() < float(cfg["drop_chance"][e.rarity]):
		for i in int(cfg["drops_per_kill"][e.rarity]):
			var weights: Dictionary = cfg["item_rarity"][e.rarity]
			var rarity := "rare" if loot_rng.randf() * (weights["magic"] + weights["rare"]) >= weights["magic"] else "magic"
			var slots: Array = cfg["slots"]
			var item := ItemGenerator.roll(data, loot_rng, slots[loot_rng.randi() % slots.size()], int(zone["level"]), rarity)
			loot.append(item)
			events.append({"type": "loot", "pos": e.pos + Vector2(loot_rng.randf_range(-0.6, 0.6), loot_rng.randf_range(-0.6, 0.6)), "rarity": rarity, "name": item["name"]})
	if loot_rng.randf() < float(cfg["support_chance"][e.rarity]):
		var missing: Array = []
		for sup in data.supports:
			if not owned_supports.has(sup) and not gems.has(sup):
				missing.append(sup)
		if not missing.is_empty():
			var sup_id: String = missing[loot_rng.randi() % missing.size()]
			gems.append(sup_id)
			events.append({"type": "loot", "pos": e.pos, "rarity": "gem", "name": data.supports[sup_id]["name"]})


# --- Monster behavior -------------------------------------------------------

func _monster_tick(m: Fighter) -> void:
	var dist := m.distance_to(player)
	if not m.aggro and dist <= AGGRO_RANGE:
		m.aggro = true
	if not m.aggro:
		return
	if dist > m.attack_range:
		m.move_toward_point(player.pos, m.attack_range * 0.9, DT)
		return
	m.action_timer -= DT
	if m.action_timer > 0.0:
		return
	m.action_timer = m.attack_time
	var amount := m.damage * rng.randf_range(0.8, 1.2)
	var taken := player.take_damage({m.damage_type: amount})
	damage_taken += taken
	player.hit_flash = 0.15
	events.append({"type": "monster_hit", "from": m.pos, "to": player.pos, "amount": taken, "damage_type": m.damage_type, "ranged": m.attack_range > 2.5})
	if not player.is_alive():
		killer = "%s (%s)" % [m.name, m.rarity]
		killing_blow = taken


# --- Results ----------------------------------------------------------------

func result() -> Dictionary:
	var minutes := maxf(time, DT) / 60.0
	var skill_rows := {}
	for id in by_skill:
		skill_rows[id] = {
			"damage": by_skill[id]["damage"],
			"uses": by_skill[id]["uses"],
			"share": by_skill[id]["damage"] / maxf(1.0, damage_dealt),
		}
	return {
		"build": build.name,
		"zone": zone_id,
		"seed": seed_value,
		"cleared": _alive_count() == 0,
		"died": not player.is_alive(),
		"killer": killer,
		"killing_blow": killing_blow,
		"time": time,
		"kills": kills,
		"monsters": enemies.size(),
		"kills_per_min": kills / minutes,
		"xp": xp,
		"xp_per_hour": xp / minutes * 60.0,
		"damage_dealt": damage_dealt,
		"dps": damage_dealt / maxf(time, DT),
		"damage_taken": damage_taken,
		"life_left": maxf(0.0, player.life),
		"flasks_used": flasks_used,
		"crit_rate": float(crits) / maxf(1.0, hits),
		"by_skill": skill_rows,
		"loot": loot,
		"gems": gems,
	}
