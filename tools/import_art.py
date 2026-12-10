"""Copies the sprites the game uses out of the Dungeon Crawl Stone Soup tile
pack (CC0, https://opengameart.org/content/dungeon-crawl-32x32-tiles) into
assets/art. Usage: python tools/import_art.py "<path to 'Dungeon Crawl Stone Soup Full'>"

The pack is public domain (CC0). See assets/art/CREDITS.txt.
"""
import os, shutil, sys, glob
from PIL import Image

SRC = sys.argv[1]
DST = os.path.join(os.path.dirname(__file__), "..", "assets", "art")

MONSTERS = {
    "grave_rat": "monster/animals/rat.png",
    "ghoul": "monster/undead/ghoul.png",
    "bone_archer": "monster/undead/skeletal_warrior_new.png",
    "ash_cultist": "monster/necromancer_new.png",
    "drowned_one": "monster/undead/bog_body.png",
    "gravekeeper": "monster/death_knight.png",
    "hollow_bishop": "monster/undead/lich.png",
    "carrion_crow": "monster/raven.png",
    "marsh_hag": "monster/undead/silent_spectre.png",
    "bone_king": "monster/undead/eidolon.png",
}

# The hero is built from paper-doll layers, bottom to top.
HERO = ["player/cloak/red.png", "player/base/human_male.png", "player/boots/mesh_black.png",
        "player/legs/pants_black.png", "player/body/breast_black.png", "player/gloves/glove_black.png",
        "player/head/hood_black_2.png", "player/hand_right/great_sword.png"]

# Floor tiles per zone: glob patterns inside dungeon/floor.
FLOORS = {
    "ashen_road": "grey_dirt_[0-9]_new.png",
    "rat_warrens": "mud_[0-9].png",
    "drowned_chapel": "bog_green_[0-9]_new.png",
    "gallows_hill": "dirt_[0-9]_new.png",
    "bone_orchard": "cobble_blood_[0-9]*_new.png",
    "cinder_crypt": "volcanic_floor_[0-9].png",
    "weeping_marsh": "swamp_[0-9]_new.png",
    "cathedral_of_ash": "rect_gray_[0-9]_new.png",
    "the_ossuary": "tomb_[0-9]_new.png",
}

DECOR = {
    "torch_0": "dungeon/wall/torches/torch_0.png",
    "torch_1": "dungeon/wall/torches/torch_1.png",
    "torch_2": "dungeon/wall/torches/torch_2.png",
    "torch_3": "dungeon/wall/torches/torch_3.png",
    "torch_4": "dungeon/wall/torches/torch_4.png",
    "column_0": "dungeon/statues/crumbled_column.png",
    "column_1": "dungeon/statues/crumbled_column_2.png",
    "column_2": "dungeon/statues/crumbled_column_4.png",
    "sarcophagus": "dungeon/vaults/sarcophagus_sealed.png",
    "statue_wraith": "dungeon/statues/statue_wraith.png",
    "statue_evil": "dungeon/statues/statue_ancient_evil.png",
    "tree_0": "dungeon/trees/mangrove_1.png",
    "tree_1": "dungeon/trees/mangrove_2.png",
    "tree_2": "dungeon/trees/mangrove_3.png",
    "blood_0": "misc/blood/blood_red_1_new.png",
    "blood_1": "misc/blood/blood_red_2_new.png",
    "blood_2": "misc/blood/blood_red_3_new.png",
    "blood_3": "misc/blood/blood_puddle_red.png",
    "blood_4": "misc/blood/blood_puddle_red_1.png",
}

ITEMS = {
    "weapon": "item/weapon/long_sword_1_new.png",
    "helmet": "item/armor/headgear/helmet_2.png",
    "body": "item/armor/torso/chain_mail_1.png",
    "gloves": "item/armor/hands/gauntlet_1.png",
    "boots": "item/armor/feet/boots_2_jackboots.png",
    "amulet": "item/amulet/celtic_red.png",
    "gem": "item/misc/misc_crystal_new.png",
    "flask": "item/potion/ruby_new.png",
}

SKILLS = {
    "strike": "gui/spells/enchantment/sure_blade_new.png",
    "cleave": "gui/spells/enchantment/tukimas_vorpal_blade.png",
    "fireball": "gui/spells/fire/fireball_new.png",
    "spark": "gui/spells/air/shock_new.png",
    "frost_nova": "gui/spells/ice/ozocubus_refrigeration_new.png",
}


# Passive tree icons: themes for notables, and one per keystone.
ICONS = {
    "fire": "gui/spells/fire/conjure_flame_new.png",
    "cold": "gui/spells/ice/freeze_new.png",
    "lightning": "gui/spells/air/lightning_bolt_new.png",
    "life": "gui/spells/necromancy/regeneration_new.png",
    "leech": "gui/spells/necromancy/vampiric_draining_new.png",
    "mana": "gui/spells/enchantment/infusion.png",
    "defense": "gui/spells/stonemail.png",
    "crit": "gui/spells/enchantment/song_of_slaying.png",
    "speed": "gui/spells/enchantment/haste_new.png",
    "physical": "gui/spells/transmutation/blade_hands_new.png",
    "area": "gui/spells/conjuration/fulminant_prism.png",
    "start": "gui/spells/necromancy/animate_skeleton.png",
    "a_key": "gui/spells/enchantment/spectral_weapon.png",
    "b_key": "gui/spells/necromancy/sublimation_of_blood.png",
    "c_key": "gui/spells/necromancy/agony.png",
    "w0_key": "gui/spells/necromancy/corpse_rot_new.png",
    "w1_key": "gui/spells/fire/fire_storm_new.png",
    "w2_key": "gui/spells/abjuration.png",
    "w2_xkey": "gui/spells/necromancy/death_channel_new.png",
}


def copy(rel, dst):
    src = os.path.join(SRC, rel)
    if not os.path.exists(src):
        # Fall back to the first file that starts the same way.
        matches = sorted(glob.glob(os.path.join(SRC, os.path.splitext(rel)[0].rsplit("_", 1)[0] + "*.png")))
        if not matches:
            raise SystemExit("missing " + rel)
        src = matches[0]
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copyfile(src, dst)


for mid, rel in MONSTERS.items():
    copy(rel, os.path.join(DST, "monsters", mid + ".png"))

hero = Image.new("RGBA", (32, 32))
for layer in HERO:
    hero.alpha_composite(Image.open(os.path.join(SRC, layer)).convert("RGBA"))
os.makedirs(os.path.join(DST, "hero"), exist_ok=True)
hero.save(os.path.join(DST, "hero", "hero.png"))

for zone, pattern in FLOORS.items():
    files = sorted(glob.glob(os.path.join(SRC, "dungeon", "floor", pattern)))
    if not files:
        raise SystemExit("no floor tiles for " + zone)
    for i, f in enumerate(files[:8]):
        os.makedirs(os.path.join(DST, "floors", zone), exist_ok=True)
        shutil.copyfile(f, os.path.join(DST, "floors", zone, "%d.png" % i))

for name, rel in DECOR.items():
    copy(rel, os.path.join(DST, "decor", name + ".png"))
for name, rel in ITEMS.items():
    copy(rel, os.path.join(DST, "items", name + ".png"))
for name, rel in ICONS.items():
    copy(rel, os.path.join(DST, "icons", name + ".png"))
for name, rel in SKILLS.items():
    copy(rel, os.path.join(DST, "skills", name + ".png"))

with open(os.path.join(DST, "CREDITS.txt"), "w") as f:
    f.write("Sprites: Dungeon Crawl Stone Soup tiles, released into the public domain (CC0).\n"
            "https://opengameart.org/content/dungeon-crawl-32x32-tiles\n"
            "Thanks to the Dungeon Crawl Stone Soup tile artists and the crawl-tiles project.\n")
print("done")
