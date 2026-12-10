class_name Fighter
extends RefCounted
## One combatant in the simulation: the player character or a monster.

## Shocked targets take this much more damage.
const SHOCK_EFFECT := 0.2
## Chilled targets act and move this much slower.
const CHILL_EFFECT := 0.3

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

# Ailments and buffs. Timers count down in seconds.
var burn_timer := 0.0
var burn_dps := 0.0
var burn_source := ""
var chill_timer := 0.0
var shock_timer := 0.0
## Fraction of incoming damage removed (player only, from damage_reduction).
var damage_reduction := 0.0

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
	var speed := move_speed * (1.0 - CHILL_EFFECT if chill_timer > 0.0 else 1.0)
	var step := minf(speed * dt, dist - stop_distance)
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
	if shock_timer > 0.0:
		total *= 1.0 + SHOCK_EFFECT
	total *= 1.0 - damage_reduction
	life -= total
	return total
