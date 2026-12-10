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
| `src/ui/` | Screens: the battle view, gear, passive tree, skills, and the build tester. |
| `assets/art/` | Pixel-art sprites (CC0, see Credits). |
| `assets/ui/` | Panel, button and slot textures, drawn by `tools/make_ui_art.py`. |
| `assets/sfx/` | Sound effects, synthesized by `tools/make_sounds.py`. |
| `assets/fonts/` | Cinzel (titles) and Alegreya Sans (text), both SIL Open Font License. |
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

## Playing

- Your character is saved automatically after every run and every change. On Windows the save is at `%APPDATA%\Godot\app_userdata\Idle ARPG\profile.json`.
- **I** opens gear and inventory, **P** the passive tree, **K** skills, supports and behavior rules. **Esc** closes a window. The fight keeps going while windows are open, and changes apply from the next run (or press "Restart now").
- Clearing a zone unlocks the next one. With "Push to the next zone" on, the character moves forward after a clear and steps back after two deaths in a row.
- Drops are rare on purpose. Every drop is checked against your current gear: upgrades show a green ▲ on the ground, in the event feed and in the Gear window. The **Loot** setting decides what is kept: everything, rares and upgrades, or upgrades only (the default). Anything not kept is salvaged.
- The event feed in the lower left lists drops, rare and boss monsters, level-ups and new gems. A summary card shows after every run.

## Combat mechanics

Stats you can find on the passive tree and on items. All are plain numbers in the data files.

| Stat | What it does |
| --- | --- |
| `life_leech` | Heals that % of hit damage. At most 10% of maximum life per skill use. |
| `life_on_kill`, `mana_on_kill` | Flat life or mana when you kill something. |
| `damage_vs_unique` | % more damage against rare and boss monsters. |
| `cull` | Monsters below this % of life die instantly. |
| `speed_on_kill` | % faster attacks and casts for 4 seconds after a kill. |
| `ignite_chance`, `burn_damage` | Fire hits can ignite: the target burns for 50% of the fire damage each second for 4 seconds. `burn_damage` makes burning stronger. |
| `chill_chance` | Cold hits can chill: 30% slower monster attacks and movement for 2 seconds. |
| `shock_chance` | Lightning hits can shock: the target takes 20% more damage for 3 seconds. |
| `block_chance` | Chance to block a monster hit completely. Capped at 75%. |
| `damage_reduction` | % less damage taken. Capped at 60%. |
| `corpse_explode` | Monsters you kill explode for that % of their life as fire damage around them. |

## Credits

Sprites are from the Dungeon Crawl Stone Soup tile set, released into the public domain (CC0): https://opengameart.org/content/dungeon-crawl-32x32-tiles. `tools/import_art.py` copies the ones the game uses into `assets/art`.
Fonts: Cinzel by Natanael Gama and Alegreya Sans by Huerta Tipográfica, both under the SIL Open Font License (license files in `assets/fonts`).
Sound effects and interface textures are generated by scripts in `tools/`.

## Balance tools

- `godot --headless --script res://tools/progression_check.gd -- --runs 60` plays a fresh character with automatic choices and prints one line per run.
- `python tools/gen_tree.py` rebuilds `data/passives.json` from the tables in that script.
