class_name SimReport
extends RefCounted
## Turns simulation results into readable text or spreadsheet rows.

const CSV_COLUMNS := ["build", "zone", "seed", "cleared", "died", "time", "kills", "monsters", "kills_per_min", "xp_per_hour", "dps", "damage_taken", "flasks_used", "crit_rate", "killer"]


static func text(r: Dictionary) -> String:
	var lines: Array[String] = []
	var outcome := "CLEARED" if r["cleared"] else ("DIED" if r["died"] else "TIMED OUT")
	lines.append("%s in %s (seed %d): %s after %.1fs" % [r["build"], r["zone"], r["seed"], outcome, r["time"]])
	lines.append("  Kills %d/%d   %.1f kills/min   %.0f XP/hour" % [r["kills"], r["monsters"], r["kills_per_min"], r["xp_per_hour"]])
	lines.append("  DPS %.1f   damage taken %.0f   flasks %d   crit rate %.0f%%" % [r["dps"], r["damage_taken"], r["flasks_used"], r["crit_rate"] * 100.0])
	for id in r["by_skill"]:
		var s: Dictionary = r["by_skill"][id]
		lines.append("  - %-12s %4d uses  %8.0f damage  %3.0f%%" % [id, s["uses"], s["damage"], s["share"] * 100.0])
	if r["died"]:
		lines.append("  Killed by %s, final hit %.0f" % [r["killer"], r["killing_blow"]])
	return "\n".join(lines)


static func csv_header() -> String:
	return ",".join(CSV_COLUMNS)


static func csv_row(r: Dictionary) -> String:
	var cells: Array[String] = []
	for c in CSV_COLUMNS:
		var v = r[c]
		cells.append(("%.2f" % v) if v is float else str(v))
	return ",".join(cells)


static func build_sheet(b: CharacterBuild) -> String:
	var s := b.summary()
	var lines: Array[String] = []
	lines.append("%s, level %d %s" % [b.name, b.level, b.class_id])
	lines.append("  Life %.0f   Mana %.0f   Armour %.0f   Move %.2f" % [s["life"], s["mana"], s["armour"], s["move_speed"]])
	lines.append("  Resists: fire %.0f%%  cold %.0f%%  lightning %.0f%%" % [s["fire_res"], s["cold_res"], s["lightning_res"]])
	lines.append("  Regen: life %.1f/s  mana %.1f/s" % [s["life_regen"], s["mana_regen"]])
	for id in s["skills"]:
		var k: Dictionary = s["skills"][id]
		lines.append("  - %-12s tooltip DPS %7.1f   avg hit %6.1f   %.2f uses/s   crit %2.0f%%   cost %.1f" % [id, k["dps"], k["avg_hit"], k["uses_per_sec"], k["crit_chance"] * 100.0, k["mana_cost"]])
	if not b.errors.is_empty():
		lines.append("  Build problems:")
		for e in b.errors:
			lines.append("    * " + e)
	return "\n".join(lines)
