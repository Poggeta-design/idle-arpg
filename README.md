# Idle ARPG

An idle action RPG made in Godot 4.7. You build the character; it plays itself.
The design doc lives in the project's Claude Doc.

## Opening the project

1. Open Godot 4.7 (or newer 4.x).
2. In the Project Manager, click **Import**, pick this folder's `project.godot`, then **Import & Edit**.
3. Press **F5** (or the Play button) to run it. Right now it opens the build tester: choose a build and a zone, then press **Run simulation**.

## Folder map

| Folder | What's in it |
| --- | --- |
| `data/` | All game numbers. Edit these to balance the game. `.csv` files open in Excel or Google Sheets. |
| `builds/` | Example characters as JSON: passives, skills, gear and behavior rules. |
| `src/core/` | The stat engine: modifiers and the flat, increased, more formula. |
| `src/data/` | Loads and checks the data files. |
| `src/sim/` | Builds, skills, items, and the combat simulation. No graphics code. |
| `src/ui/` | Screens. For now, the build tester. |
| `tests/` | Automated checks. |
| `tools/` | Command-line helpers. |

## The stat formula

Every stat uses: `(base + flat) × (1 + sum of increased) × each (1 + more)`.
Percentages in data files are plain numbers: `20` means 20%.
A modifier with tags (for example `Fire|Spell`) only applies to skills or damage with all of those tags.

## Editing data

- **affixes.csv**: one row per affix tier. `group` stops two affixes of the same family on one item. `slots` lists where it can roll, separated by `|`.
- **monsters.csv**: base monster stats at level 1. Zones scale them by level.
- **skills.json, supports.json, passives.json, zones.json, classes.json, rarities.json**: notes at the top of each file explain the fields.

If you mistype a name (for example a zone using a monster that doesn't exist), the game lists the problem on screen.

## Behavior rules

Each build has an ordered list of rules. Every tick the character uses the first rule that applies:

```json
{"if": "life_below", "value": 40, "do": "flask"}
{"if": "enemies_within", "count": 3, "radius": 2.5, "do": "skill", "skill": "frost_nova"}
{"if": "target_rarity", "value": ["rare", "boss"], "do": "skill", "skill": "fireball"}
{"if": "always", "do": "skill", "skill": "spark"}
```

## Command line (optional)

```
godot --headless --script res://tests/run_tests.gd
godot --headless --script res://tools/simulate.gd -- --zone bone_orchard --runs 5
godot --headless --script res://tools/simulate.gd -- --csv > results.csv
```
