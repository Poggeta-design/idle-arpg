class_name Fighter
extends RefCounted
## One combatant in the simulation: the player character or a monster.

var name := ""
var monster_id := ""
var is_player := false
var rarity := "normal"
var rare_mod := ""
var pos := Vector2.ZERO
var life := 1.0
var max_life := 1.0
var mana := 0.0
var max_mana := 0.0
var life_regen := 0.0
var mana_regen := 0.0
var armour := 0.0
var resists := {"fire": 0.0, "cold": 0.0, "lightning": 0.0, "chaos": 0.0}
var move_speed := 3.0
var action_timer := 0.0
var aggro := false
## Seconds of white flash left after being hit (visual only).
var hit_flash := 0.0

# Monster attack
var damage := 0.0
var damage_type := "physical"
var attack_time := 1.0
var attack_range := 1.5
var xp := 0.0


func is_alive() -> bool:
	return life > 0.0


func distance_to(other: Fighter) -> float:
	return pos.distance_to(other.pos)


func move_toward_point(target: Vector2, stop_distance: float, dt: float) -> void:
	var to_target := target - pos
	var dist := to_target.length()
	if dist <= stop_distance:
		return
	var step := minf(move_speed * dt, dist - stop_distance)
	pos += to_target / dist * step


## Applies defenses to incoming damage and returns how much life was lost.
## Armour works best against small hits: reduction = armour / (armour + 5 * damage).
func take_damage(by_type: Dictionary) -> float:
	var total := 0.0
	for t in by_type:
		var amount: float = by_type[t]
		if t == "physical":
			if armour > 0.0:
				amount *= 1.0 - minf(0.9, armour / (armour + 5.0 * amount))
		else:
			amount *= 1.0 - resists.get(t, 0.0) / 100.0
		total += amount
	life -= total
	return total
