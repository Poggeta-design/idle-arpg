class_name Modifier
extends RefCounted
## One stat bonus, such as "+10 to maximum life" or "20% increased fire damage".
##
## In data files percentages are written as plain numbers (20 means 20%).
## A modifier only applies to a context that carries all of its tags, so
## "20% increased damage" with tags ["Fire"] only touches fire damage.

enum Kind { FLAT, INCREASED, MORE }

var stat: String
var kind: Kind
var value: float
var tags: Array[String] = []
var source: String = ""


static func create(p_stat: String, p_kind: Kind, p_value: float, p_tags: Array = [], p_source := "") -> Modifier:
	var m := Modifier.new()
	m.stat = p_stat
	m.kind = p_kind
	m.value = p_value
	for t in p_tags:
		m.tags.append(String(t))
	m.source = p_source
	return m


## Builds a modifier from a data dictionary:
## {"stat": "damage", "kind": "increased", "value": 20, "tags": ["Fire"]}
static func from_dict(d: Dictionary, p_source := "") -> Modifier:
	var tag_list: Array = []
	var raw_tags = d.get("tags", [])
	if raw_tags is String:
		tag_list = parse_tags(raw_tags)
	else:
		tag_list = raw_tags
	return create(String(d["stat"]), parse_kind(String(d.get("kind", "flat"))), float(d["value"]), tag_list, p_source)


static func parse_kind(text: String) -> Kind:
	match text.strip_edges().to_lower():
		"flat", "add", "added":
			return Kind.FLAT
		"increased", "inc", "reduced":
			return Kind.INCREASED
		"more", "less":
			return Kind.MORE
	push_error("Unknown modifier kind: %s" % text)
	return Kind.FLAT


## Tags in spreadsheet cells are written like "Fire|Spell".
static func parse_tags(text: String) -> Array:
	var out: Array = []
	for part in text.split("|", false):
		var t := part.strip_edges()
		if t != "":
			out.append(t)
	return out


func applies_to(context_tags: Array) -> bool:
	for t in tags:
		if not context_tags.has(t):
			return false
	return true


func describe() -> String:
	var tag_text := "" if tags.is_empty() else " (%s)" % ", ".join(tags)
	match kind:
		Kind.FLAT:
			return "%+g %s%s" % [value, stat, tag_text]
		Kind.INCREASED:
			return "%g%% %s %s%s" % [absf(value), "increased" if value >= 0 else "reduced", stat, tag_text]
		_:
			return "%g%% %s %s%s" % [absf(value), "more" if value >= 0 else "less", stat, tag_text]
