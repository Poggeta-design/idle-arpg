class_name SkillInstance
extends RefCounted
## An active skill as equipped by a character, with its linked supports.
##
## Its stat block has the character's block as parent, so it sees every
## character-wide bonus plus the bonuses from its own supports.

const DAMAGE_TYPES := ["physical", "fire", "cold", "lightning", "chaos"]

var id: String
var def: Dictionary
var tags: Array = []
var support_ids: Array[String] = []
var stats: StatBlock
var mana_multiplier := 1.0


static func create(skill_id: String, p_support_ids: Array, character_stats: StatBlock, data: GameData) -> SkillInstance:
	var s := SkillInstance.new()
	s.id = skill_id
	s.def = data.skills[skill_id]
	s.tags = s.def.get("tags", []).duplicate()
	s.stats = StatBlock.new(character_stats)
	for sup_id in p_support_ids:
		var sup: Dictionary = data.supports[sup_id]
		s.support_ids.append(String(sup_id))
		s.mana_multiplier *= float(sup.get("mana_multiplier", 100)) / 100.0
		for m in sup.get("modifiers", []):
			s.stats.add(Modifier.from_dict(m, "Support: " + String(sup["name"])))
	return s


static func type_tag(damage_type: String) -> String:
	return damage_type.capitalize()


func display_name() -> String:
	return String(def.get("name", id))


func delivery() -> String:
	return String(def.get("delivery", "melee"))


## The skill's own damage type, used to colour its effects.
func main_damage_type() -> String:
	var dmg: Dictionary = def.get("damage", {})
	return String(dmg.keys()[0]) if not dmg.is_empty() else "physical"


func mana_cost() -> float:
	return float(def.get("mana_cost", 0)) * mana_multiplier


## Seconds per use after attack or cast speed.
func use_time() -> float:
	var speed := stats.compute("speed", tags, 1.0)
	return float(def.get("base_time", 1.0)) / maxf(0.05, speed)


func uses_per_second() -> float:
	return 1.0 / use_time()


func skill_range() -> float:
	return float(def.get("range", 0.0))


func projectile_count() -> int:
	return maxi(1, int(round(stats.compute("projectiles", tags, float(def.get("projectiles", 1))))))


## Area bonuses scale the area, so the radius grows with the square root.
func radius() -> float:
	var base_radius := float(def.get("radius", 0.0))
	if base_radius <= 0.0:
		return 0.0
	return base_radius * sqrt(maxf(0.0, stats.compute("area", tags, 1.0)))


func crit_chance() -> float:
	if stats.has_flag("flag_no_crit"):
		return 0.0
	return clampf(stats.compute("crit_chance", tags, float(def.get("crit_chance", 5))) / 100.0, 0.0, 1.0)


func crit_multiplier() -> float:
	return stats.compute("crit_multiplier", tags) / 100.0


func _context(damage_type: String) -> Array:
	var ctx := tags.duplicate()
	var tag := type_tag(damage_type)
	if not ctx.has(tag):
		ctx.append(tag)
	return ctx


## Damage of one type before crit and enemy defenses, for a given base roll.
func _scaled(damage_type: String, base_roll: float) -> float:
	var ctx := _context(damage_type)
	var effectiveness := float(def.get("damage_effectiveness", 100)) / 100.0
	# Skills grow 5% stronger per character level, like gem levels.
	effectiveness *= 1.0 + 0.05 * maxf(0.0, stats.get_base("level") - 1.0)
	var raw := (base_roll + stats.sum_flat("added_" + damage_type, ctx)) * effectiveness
	if raw <= 0.0:
		return 0.0
	# The base is passed in, so only increased and more apply on top.
	var no_flat := raw
	var inc := 0.0
	var more := 1.0
	for m in stats.collect("damage", ctx):
		match m.kind:
			Modifier.Kind.INCREASED:
				inc += m.value / 100.0
			Modifier.Kind.MORE:
				more *= 1.0 + m.value / 100.0
	return no_flat * maxf(0.0, 1.0 + inc) * maxf(0.0, more)


func _base_range(damage_type: String) -> Array:
	var dmg: Dictionary = def.get("damage", {})
	if dmg.has(damage_type):
		return [float(dmg[damage_type][0]), float(dmg[damage_type][1])]
	return [0.0, 0.0]


## One use of the skill: damage per type, and whether it crit.
func roll_hit(rng: RandomNumberGenerator) -> Dictionary:
	var is_crit := rng.randf() < crit_chance()
	var multi := crit_multiplier() if is_crit else 1.0
	var by_type := {}
	for t in DAMAGE_TYPES:
		var r := _base_range(t)
		var base_roll := rng.randf_range(r[0], r[1]) if r[1] > 0.0 else 0.0
		var amount := _scaled(t, base_roll) * multi
		if amount > 0.0:
			by_type[t] = amount
	return {"by_type": by_type, "crit": is_crit}


## Expected damage per use, counting crits, before enemy defenses.
func average_hit() -> Dictionary:
	var crit_factor := 1.0 + crit_chance() * (crit_multiplier() - 1.0)
	var by_type := {}
	var total := 0.0
	for t in DAMAGE_TYPES:
		var r := _base_range(t)
		var amount := _scaled(t, (r[0] + r[1]) / 2.0) * crit_factor
		if amount > 0.0:
			by_type[t] = amount
			total += amount
	return {"by_type": by_type, "total": total}


## Damage per second against one target with no defenses.
func tooltip_dps() -> float:
	return average_hit()["total"] * uses_per_second()
