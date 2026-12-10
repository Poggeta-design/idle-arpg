class_name StatBlock
extends RefCounted
## Holds modifiers and computes final stat values.
##
## Every stat follows the same formula:
##     final = (base + sum of flat) * (1 + sum of increased) * product of (1 + each more)
## A block can have a parent (for example a skill's block whose parent is the
## character's block), and it sees the parent's modifiers as well as its own.

var parent: StatBlock = null
var modifiers: Array[Modifier] = []
var base_values: Dictionary = {}


func _init(p_parent: StatBlock = null) -> void:
	parent = p_parent


func add(mod: Modifier) -> void:
	modifiers.append(mod)


func add_all(mods: Array) -> void:
	for m in mods:
		modifiers.append(m)


func set_base(stat: String, value: float) -> void:
	base_values[stat] = value


func get_base(stat: String) -> float:
	if base_values.has(stat):
		return base_values[stat]
	if parent != null:
		return parent.get_base(stat)
	return 0.0


func collect(stat: String, context_tags: Array) -> Array[Modifier]:
	var out: Array[Modifier] = []
	_collect_into(stat, context_tags, out)
	return out


func _collect_into(stat: String, context_tags: Array, out: Array[Modifier]) -> void:
	for m in modifiers:
		if m.stat == stat and m.applies_to(context_tags):
			out.append(m)
	if parent != null:
		parent._collect_into(stat, context_tags, out)


## Final value of a stat. Pass `base` to override the stored base value
## (used for skill damage, where the base comes from the skill).
func compute(stat: String, context_tags: Array = [], base: float = NAN) -> float:
	var b := get_base(stat) if is_nan(base) else base
	var flat := 0.0
	var inc := 0.0
	var more := 1.0
	for m in collect(stat, context_tags):
		match m.kind:
			Modifier.Kind.FLAT:
				flat += m.value
			Modifier.Kind.INCREASED:
				inc += m.value / 100.0
			Modifier.Kind.MORE:
				more *= 1.0 + m.value / 100.0
	return (b + flat) * maxf(0.0, 1.0 + inc) * maxf(0.0, more)


## Sum of flat modifiers only, for things like "adds 5 fire damage".
func sum_flat(stat: String, context_tags: Array = []) -> float:
	var total := 0.0
	for m in collect(stat, context_tags):
		if m.kind == Modifier.Kind.FLAT:
			total += m.value
	return total


## True when any flat modifier gives this flag a positive value.
## Keystones use flags, for example "flag_no_life_regen".
func has_flag(flag: String) -> bool:
	return sum_flat(flag) > 0.0


## Where a number comes from, for the "click a stat" screen.
func breakdown(stat: String, context_tags: Array = [], base: float = NAN) -> Dictionary:
	var b := get_base(stat) if is_nan(base) else base
	var flat: Array = []
	var inc: Array = []
	var more: Array = []
	for m in collect(stat, context_tags):
		var entry := {"source": m.source, "value": m.value}
		match m.kind:
			Modifier.Kind.FLAT:
				flat.append(entry)
			Modifier.Kind.INCREASED:
				inc.append(entry)
			Modifier.Kind.MORE:
				more.append(entry)
	return {
		"base": b,
		"flat": flat,
		"increased": inc,
		"more": more,
		"total": compute(stat, context_tags, base),
	}
