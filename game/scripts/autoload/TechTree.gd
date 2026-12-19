extends Node

const ERAS: Array[Dictionary] = [
	{"id": 1, "name": "Age 1: Primitive", "subtitle": "Stone, Wood, & Animal Hide", "implemented": true},
	{"id": 2, "name": "Age 2: Bronze Age", "subtitle": "Copper + Tin Smelting & Fortifications", "implemented": true},
	{"id": 3, "name": "Age 3: Iron Age", "subtitle": "Bloomery Furnaces & Iron Arms (Planned)", "implemented": false},
	{"id": 4, "name": "Age 4: Medieval", "subtitle": "Steelworks, Crossbows & Castle Walls (Planned)", "implemented": false},
	{"id": 5, "name": "Age 5: Gunpowder Age", "subtitle": "Black Powder, Muskets & Siege Cannons (Planned)", "implemented": false},
]

const TECHS: Dictionary = {
	# --- AGE 1: PRIMITIVE ---
	"stone_tools": {
		"id": "stone_tools",
		"name": "Stone Tools",
		"era": 1,
		"cost_tp": 0,
		"prereqs": [],
		"starter": true,
		"implemented": true,
		"desc": "Starter blueprint unlocking Stone Axe (trees/bushes) and Stone Pickaxe (stone/ore).",
	},
	"wood_palisade": {
		"id": "wood_palisade",
		"name": "Wood Palisade",
		"era": 1,
		"cost_tp": 0,
		"prereqs": [],
		"starter": true,
		"implemented": true,
		"desc": "Starter timber wall (180 HP) and Wooden Round Shield (off-hand, 6% DR).",
	},
	"spear": {
		"id": "spear",
		"name": "Stone Spear",
		"era": 1,
		"cost_tp": 1,
		"prereqs": ["stone_tools"],
		"starter": false,
		"implemented": true,
		"desc": "Long-reach melee spear (28 DMG) for close-quarters node defense.",
	},
	"light_bow": {
		"id": "light_bow",
		"name": "Light Bow & Arrows",
		"era": 1,
		"cost_tp": 1,
		"prereqs": ["stone_tools"],
		"starter": false,
		"implemented": true,
		"desc": "Ranged primitive bow (24 DMG) firing stone-tipped arrows.",
	},
	"hide_armor": {
		"id": "hide_armor",
		"name": "Animal Hide Armor",
		"era": 1,
		"cost_tp": 1,
		"prereqs": ["stone_tools"],
		"starter": false,
		"implemented": true,
		"desc": "Unlocks 5 individual hide armor pieces (Head, Chest, Legs, Feet, Wrists — 20% DR total).",
	},

	# --- AGE 2: BRONZE AGE ---
	"bronze_smelter": {
		"id": "bronze_smelter",
		"name": "Stone Smelter",
		"era": 2,
		"cost_tp": 1,
		"prereqs": ["stone_tools"],
		"starter": false,
		"implemented": true,
		"desc": "Smelts 2 Copper + 1 Tin into 2 Bronze Ingots inside your claimed perimeter.",
	},
	"bronze_tools": {
		"id": "bronze_tools",
		"name": "Bronze Tools & Buckler",
		"era": 2,
		"cost_tp": 1,
		"prereqs": ["bronze_smelter"],
		"starter": false,
		"implemented": true,
		"desc": "Unlocks Bronze Axe, Bronze Pickaxe (2x yield), and Bronze Buckler (off-hand, 12% DR).",
	},
	"bronze_spear": {
		"id": "bronze_spear",
		"name": "Bronze Spear",
		"era": 2,
		"cost_tp": 1,
		"prereqs": ["bronze_smelter", "spear"],
		"starter": false,
		"implemented": true,
		"desc": "Upgraded bronze-tipped spear (42 DMG) and heavy siege strike.",
	},
	"reinforced_leather": {
		"id": "reinforced_leather",
		"name": "Improved Leatherworking",
		"era": 2,
		"cost_tp": 1,
		"prereqs": ["hide_armor"],
		"starter": false,
		"implemented": true,
		"desc": "Unlocks 5 treated leather pieces (Head, Chest, Legs, Feet, Wrists — 35% DR total).",
	},
	"bronze_armor": {
		"id": "bronze_armor",
		"name": "Bronze Plate Armor",
		"era": 2,
		"cost_tp": 2,
		"prereqs": ["bronze_smelter", "hide_armor"],
		"starter": false,
		"implemented": true,
		"desc": "Unlocks 5 bronze plate pieces (Head, Chest, Legs, Feet, Wrists — 50% DR total).",
	},
	"reinforced_wall": {
		"id": "reinforced_wall",
		"name": "Bronze-Braced Stone Wall",
		"era": 2,
		"cost_tp": 1,
		"prereqs": ["bronze_smelter", "wood_palisade"],
		"starter": false,
		"implemented": true,
		"desc": "Fortified masonry wall (420 HP) to lock down territory nodes.",
	},

	# --- AGE 3: IRON AGE (Roadmap) ---
	"iron_smelting": {
		"id": "iron_smelting",
		"name": "Bloomery Iron Smelting",
		"era": 3,
		"cost_tp": 2,
		"prereqs": ["bronze_smelter"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: Smelt Iron Ore + Charcoal into Iron Ingots.",
	},
	"iron_tools": {
		"id": "iron_tools",
		"name": "Iron Tools",
		"era": 3,
		"cost_tp": 2,
		"prereqs": ["iron_smelting", "bronze_tools"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: High-efficiency iron harvesting tools.",
	},
	"iron_weapons": {
		"id": "iron_weapons",
		"name": "Iron Pike & Broadsword",
		"era": 3,
		"cost_tp": 2,
		"prereqs": ["iron_smelting", "bronze_spear"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: High-damage Age 3 melee armaments.",
	},
	"iron_armor": {
		"id": "iron_armor",
		"name": "Iron Chain & Scale",
		"era": 3,
		"cost_tp": 2,
		"prereqs": ["iron_smelting", "bronze_armor"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: Heavy iron protection.",
	},
	"stone_fortress": {
		"id": "stone_fortress",
		"name": "Iron-Gated Fortress Wall",
		"era": 3,
		"cost_tp": 2,
		"prereqs": ["iron_smelting", "reinforced_wall"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: High-HP fortress masonry.",
	},

	# --- AGE 4: MEDIEVAL (Roadmap) ---
	"steel_smithing": {
		"id": "steel_smithing",
		"name": "Crucible Steel",
		"era": 4,
		"cost_tp": 3,
		"prereqs": ["iron_smelting"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: Refined steel forging.",
	},
	"crossbow": {
		"id": "crossbow",
		"name": "Heavy Crossbow",
		"era": 4,
		"cost_tp": 3,
		"prereqs": ["steel_smithing", "light_bow"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: High-velocity armor-piercing bolts.",
	},
	"plate_armor": {
		"id": "plate_armor",
		"name": "Knightly Plate Armor",
		"era": 4,
		"cost_tp": 3,
		"prereqs": ["steel_smithing", "iron_armor"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: Full articulated steel armor.",
	},
	"castle_gate": {
		"id": "castle_gate",
		"name": "Castle Bastion",
		"era": 4,
		"cost_tp": 3,
		"prereqs": ["steel_smithing", "stone_fortress"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: Tall castle ramparts and gates.",
	},

	# --- AGE 5: GUNPOWDER AGE (Roadmap) ---
	"black_powder": {
		"id": "black_powder",
		"name": "Black Powder Mixing",
		"era": 5,
		"cost_tp": 4,
		"prereqs": ["steel_smithing"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: Sulfur + Charcoal propellant crafting.",
	},
	"flintlock_musket": {
		"id": "flintlock_musket",
		"name": "Flintlock Musket",
		"era": 5,
		"cost_tp": 4,
		"prereqs": ["black_powder", "crossbow"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: Long-range firearm for lethal territory defense.",
	},
	"powder_keg": {
		"id": "powder_keg",
		"name": "Breaching Powder Keg",
		"era": 5,
		"cost_tp": 4,
		"prereqs": ["black_powder"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: Explosive siege charge against fortified walls.",
	},
	"field_cannon": {
		"id": "field_cannon",
		"name": "Field Cannon",
		"era": 5,
		"cost_tp": 5,
		"prereqs": ["black_powder", "powder_keg"],
		"starter": false,
		"implemented": false,
		"desc": "Planned: Emplaced artillery piece inside node perimeters.",
	},
}

const EQUIP_SLOTS: Array[String] = ["head", "chest", "legs", "feet", "wrists", "weapon", "off_hand"]

const EQUIP_SLOT_LABELS: Dictionary = {
	"head": "Head",
	"chest": "Chest",
	"legs": "Legs",
	"feet": "Feet",
	"wrists": "Wrists",
	"weapon": "Weapon",
	"off_hand": "Off-Hand",
}

const ITEM_DATA: Dictionary = {
	# Resources (7)
	"wood": {"id": "wood", "name": "Wood", "short": "Wood", "kind": "resource", "slot": "", "tier": 1, "armor_pct": 0.0, "icon": "res://assets/icons/wood.png", "desc": "Timber used for tools, structures, and shields."},
	"stone": {"id": "stone", "name": "Stone", "short": "Stone", "kind": "resource", "slot": "", "tier": 1, "armor_pct": 0.0, "icon": "res://assets/icons/stone.png", "desc": "Quarried rock for starter tools, smelters, and walls."},
	"hide": {"id": "hide", "name": "Animal Hide", "short": "Hide", "kind": "resource", "slot": "", "tier": 1, "armor_pct": 0.0, "icon": "res://assets/icons/hide.png", "desc": "Hunted from Rabbits, Deer, and Bears for armor and bows."},
	"copper": {"id": "copper", "name": "Copper Ore", "short": "Copper", "kind": "resource", "slot": "", "tier": 2, "armor_pct": 0.0, "icon": "res://assets/icons/copper.png", "desc": "Smelt 2 Copper + 1 Tin into 2 Bronze Ingots."},
	"tin": {"id": "tin", "name": "Tin Ore", "short": "Tin", "kind": "resource", "slot": "", "tier": 2, "armor_pct": 0.0, "icon": "res://assets/icons/tin.png", "desc": "Smelt 2 Copper + 1 Tin into 2 Bronze Ingots."},
	"bronze": {"id": "bronze", "name": "Bronze Ingot", "short": "Bronze", "kind": "resource", "slot": "", "tier": 2, "armor_pct": 0.0, "icon": "res://assets/icons/bronze.png", "desc": "Smelted Age 2 alloy for weapons, armor, and masonry."},
	"arrows": {"id": "arrows", "name": "Arrows", "short": "Arrows", "kind": "resource", "slot": "", "tier": 1, "armor_pct": 0.0, "icon": "res://assets/icons/arrows.png", "desc": "Ammunition for the Light Bow."},

	# Tools & Weapons (7)
	"stone_axe": {"id": "stone_axe", "name": "Stone Axe", "short": "S.Axe", "kind": "gear", "slot": "weapon", "tier": 1, "armor_pct": 0.0, "icon": "res://assets/icons/stone_axe.png", "desc": "Harvests Trees & Bushes. 16 DMG."},
	"bronze_axe": {"id": "bronze_axe", "name": "Bronze Axe", "short": "B.Axe", "kind": "gear", "slot": "weapon", "tier": 2, "armor_pct": 0.0, "icon": "res://assets/icons/bronze_axe.png", "desc": "2x Tree & Bush yield. 22 DMG."},
	"stone_pickaxe": {"id": "stone_pickaxe", "name": "Stone Pickaxe", "short": "S.Pick", "kind": "gear", "slot": "weapon", "tier": 1, "armor_pct": 0.0, "icon": "res://assets/icons/stone_pickaxe.png", "desc": "Mines Stone, Copper & Tin. 15 DMG."},
	"bronze_pickaxe": {"id": "bronze_pickaxe", "name": "Bronze Pickaxe", "short": "B.Pick", "kind": "gear", "slot": "weapon", "tier": 2, "armor_pct": 0.0, "icon": "res://assets/icons/bronze_pickaxe.png", "desc": "2x Stone & Ore yield. 22 DMG."},
	"spear": {"id": "spear", "name": "Stone Spear", "short": "Spear", "kind": "gear", "slot": "weapon", "tier": 1, "armor_pct": 0.0, "icon": "res://assets/icons/spear.png", "desc": "Long-reach melee spear. 28 DMG."},
	"bronze_spear": {"id": "bronze_spear", "name": "Bronze Spear", "short": "B.Spear", "kind": "gear", "slot": "weapon", "tier": 2, "armor_pct": 0.0, "icon": "res://assets/icons/bronze_spear.png", "desc": "Heavy siege melee spear. 42 DMG."},
	"light_bow": {"id": "light_bow", "name": "Light Bow", "short": "Bow", "kind": "gear", "slot": "weapon", "tier": 1, "armor_pct": 0.0, "icon": "res://assets/icons/light_bow.png", "desc": "Ranged bow (two-handed). 24 DMG."},

	# Off-Hand Shields (2)
	"wood_shield": {"id": "wood_shield", "name": "Wooden Shield", "short": "W.Shield", "kind": "gear", "slot": "off_hand", "tier": 1, "armor_pct": 0.06, "icon": "res://assets/icons/wood_shield.png", "desc": "Off-Hand wooden round shield (+6% Armor DR)."},
	"bronze_buckler": {"id": "bronze_buckler", "name": "Bronze Buckler", "short": "Buckler", "kind": "gear", "slot": "off_hand", "tier": 2, "armor_pct": 0.12, "icon": "res://assets/icons/bronze_buckler.png", "desc": "Off-Hand reinforced buckler (+12% Armor DR)."},

	# Hide Armor Set (5 — sum = 20% DR)
	"hide_hood": {"id": "hide_hood", "name": "Hide Hood", "short": "H.Hood", "kind": "gear", "slot": "head", "tier": 1, "armor_pct": 0.03, "icon": "res://assets/icons/hide_hood.png", "desc": "Headgear sewn from animal hide (+3% Armor DR)."},
	"hide_tunic": {"id": "hide_tunic", "name": "Hide Tunic", "short": "H.Tunic", "kind": "gear", "slot": "chest", "tier": 1, "armor_pct": 0.07, "icon": "res://assets/icons/hide_tunic.png", "desc": "Chest armor sewn from animal hide (+7% Armor DR)."},
	"hide_leggings": {"id": "hide_leggings", "name": "Hide Leggings", "short": "H.Legs", "kind": "gear", "slot": "legs", "tier": 1, "armor_pct": 0.05, "icon": "res://assets/icons/hide_leggings.png", "desc": "Leggings sewn from animal hide (+5% Armor DR)."},
	"hide_boots": {"id": "hide_boots", "name": "Hide Boots", "short": "H.Boots", "kind": "gear", "slot": "feet", "tier": 1, "armor_pct": 0.03, "icon": "res://assets/icons/hide_boots.png", "desc": "Boots sewn from animal hide (+3% Armor DR)."},
	"hide_bracers": {"id": "hide_bracers", "name": "Hide Bracers", "short": "H.Wrists", "kind": "gear", "slot": "wrists", "tier": 1, "armor_pct": 0.02, "icon": "res://assets/icons/hide_bracers.png", "desc": "Wrist wraps sewn from animal hide (+2% Armor DR)."},

	# Improved Leather Set (5 — sum = 35% DR)
	"leather_helm": {"id": "leather_helm", "name": "Leather Cap", "short": "L.Cap", "kind": "gear", "slot": "head", "tier": 2, "armor_pct": 0.06, "icon": "res://assets/icons/leather_helm.png", "desc": "Hardened leather cap (+6% Armor DR)."},
	"leather_jerkin": {"id": "leather_jerkin", "name": "Leather Jerkin", "short": "L.Jerkin", "kind": "gear", "slot": "chest", "tier": 2, "armor_pct": 0.12, "icon": "res://assets/icons/leather_jerkin.png", "desc": "Reinforced leather jerkin (+12% Armor DR)."},
	"leather_trousers": {"id": "leather_trousers", "name": "Leather Trousers", "short": "L.Legs", "kind": "gear", "slot": "legs", "tier": 2, "armor_pct": 0.08, "icon": "res://assets/icons/leather_trousers.png", "desc": "Sturdy leather trousers (+8% Armor DR)."},
	"leather_boots": {"id": "leather_boots", "name": "Leather Boots", "short": "L.Boots", "kind": "gear", "slot": "feet", "tier": 2, "armor_pct": 0.05, "icon": "res://assets/icons/leather_boots.png", "desc": "Treated leather boots (+5% Armor DR)."},
	"leather_bracers": {"id": "leather_bracers", "name": "Leather Bracers", "short": "L.Wrists", "kind": "gear", "slot": "wrists", "tier": 2, "armor_pct": 0.04, "icon": "res://assets/icons/leather_bracers.png", "desc": "Treated leather wrist guards (+4% Armor DR)."},

	# Bronze Plate Set (5 — sum = 50% DR)
	"bronze_helm": {"id": "bronze_helm", "name": "Bronze Helm", "short": "B.Helm", "kind": "gear", "slot": "head", "tier": 2, "armor_pct": 0.09, "icon": "res://assets/icons/bronze_helm.png", "desc": "Cast bronze helmet (+9% Armor DR)."},
	"bronze_cuirass": {"id": "bronze_cuirass", "name": "Bronze Cuirass", "short": "B.Chest", "kind": "gear", "slot": "chest", "tier": 2, "armor_pct": 0.17, "icon": "res://assets/icons/bronze_cuirass.png", "desc": "Heavy bronze chestplate (+17% Armor DR)."},
	"bronze_greaves": {"id": "bronze_greaves", "name": "Bronze Greaves", "short": "B.Legs", "kind": "gear", "slot": "legs", "tier": 2, "armor_pct": 0.11, "icon": "res://assets/icons/bronze_greaves.png", "desc": "Bronze leg armor (+11% Armor DR)."},
	"bronze_boots": {"id": "bronze_boots", "name": "Bronze Sabatons", "short": "B.Boots", "kind": "gear", "slot": "feet", "tier": 2, "armor_pct": 0.07, "icon": "res://assets/icons/bronze_boots.png", "desc": "Bronze-plated boots (+7% Armor DR)."},
	"bronze_vambraces": {"id": "bronze_vambraces", "name": "Bronze Vambraces", "short": "B.Wrists", "kind": "gear", "slot": "wrists", "tier": 2, "armor_pct": 0.06, "icon": "res://assets/icons/bronze_vambraces.png", "desc": "Heavy bronze wrist guards (+6% Armor DR)."},
}

const RECIPES: Dictionary = {
	"stone_axe": {
		"id": "stone_axe",
		"name": "Stone Axe",
		"tech": "stone_tools",
		"category": "tool",
		"cost": {"wood": 2, "stone": 2},
		"desc": "Weapon slot / Hotbar 1 (harvests Trees & Bushes only).",
	},
	"stone_pickaxe": {
		"id": "stone_pickaxe",
		"name": "Stone Pickaxe",
		"tech": "stone_tools",
		"category": "tool",
		"cost": {"wood": 2, "stone": 2},
		"desc": "Weapon slot / Hotbar 2 (mines Stone & Ore only).",
	},
	"spear": {
		"id": "spear",
		"name": "Stone Spear",
		"tech": "spear",
		"category": "weapon",
		"cost": {"wood": 3, "stone": 2},
		"desc": "Weapon slot / Hotbar 3 (28 DMG melee spear).",
	},
	"light_bow": {
		"id": "light_bow",
		"name": "Light Bow (+8 Arrows)",
		"tech": "light_bow",
		"category": "weapon",
		"cost": {"wood": 4, "hide": 2},
		"desc": "Weapon slot / Hotbar 4 (24 DMG ranged bow + 8 arrows).",
	},
	"arrows": {
		"id": "arrows",
		"name": "Craft 6 Arrows",
		"tech": "light_bow",
		"category": "ammo",
		"cost": {"wood": 2, "stone": 1},
		"grant_arrows": 6,
		"desc": "Crafts 6 arrows for the Light Bow.",
	},
	"wood_shield": {
		"id": "wood_shield",
		"name": "Wooden Shield",
		"tech": "wood_palisade",
		"category": "off_hand",
		"cost": {"wood": 4, "hide": 1},
		"desc": "Off-Hand slot — adds +6% damage reduction.",
	},
	"hide_hood": {"id": "hide_hood", "name": "Hide Hood", "tech": "hide_armor", "category": "armor", "cost": {"hide": 2}, "desc": "Head slot (+3% Armor DR)."},
	"hide_tunic": {"id": "hide_tunic", "name": "Hide Tunic", "tech": "hide_armor", "category": "armor", "cost": {"hide": 3, "wood": 1}, "desc": "Chest slot (+7% Armor DR)."},
	"hide_leggings": {"id": "hide_leggings", "name": "Hide Leggings", "tech": "hide_armor", "category": "armor", "cost": {"hide": 2}, "desc": "Legs slot (+5% Armor DR)."},
	"hide_boots": {"id": "hide_boots", "name": "Hide Boots", "tech": "hide_armor", "category": "armor", "cost": {"hide": 2}, "desc": "Feet slot (+3% Armor DR)."},
	"hide_bracers": {"id": "hide_bracers", "name": "Hide Bracers", "tech": "hide_armor", "category": "armor", "cost": {"hide": 1, "wood": 1}, "desc": "Wrists slot (+2% Armor DR)."},
	"bronze_axe": {
		"id": "bronze_axe",
		"name": "Bronze Axe",
		"tech": "bronze_tools",
		"category": "tool",
		"cost": {"bronze": 2, "wood": 2},
		"desc": "Weapon slot / Hotbar 1 (2x Tree & Bush yield).",
	},
	"bronze_pickaxe": {
		"id": "bronze_pickaxe",
		"name": "Bronze Pickaxe",
		"tech": "bronze_tools",
		"category": "tool",
		"cost": {"bronze": 3, "wood": 2},
		"desc": "Weapon slot / Hotbar 2 (2x Stone & Ore yield).",
	},
	"bronze_buckler": {
		"id": "bronze_buckler",
		"name": "Bronze Buckler",
		"tech": "bronze_tools",
		"category": "off_hand",
		"cost": {"bronze": 3, "wood": 2},
		"desc": "Off-Hand slot — adds +12% damage reduction.",
	},
	"bronze_spear": {
		"id": "bronze_spear",
		"name": "Bronze Spear",
		"tech": "bronze_spear",
		"category": "weapon",
		"cost": {"bronze": 3, "wood": 2},
		"desc": "Weapon slot / Hotbar 3 (42 DMG melee spear).",
	},
	"leather_helm": {"id": "leather_helm", "name": "Leather Cap", "tech": "reinforced_leather", "category": "armor", "cost": {"hide": 2, "bronze": 1}, "desc": "Head slot (+6% Armor DR)."},
	"leather_jerkin": {"id": "leather_jerkin", "name": "Leather Jerkin", "tech": "reinforced_leather", "category": "armor", "cost": {"hide": 4, "bronze": 1}, "desc": "Chest slot (+12% Armor DR)."},
	"leather_trousers": {"id": "leather_trousers", "name": "Leather Trousers", "tech": "reinforced_leather", "category": "armor", "cost": {"hide": 3, "bronze": 1}, "desc": "Legs slot (+8% Armor DR)."},
	"leather_boots": {"id": "leather_boots", "name": "Leather Boots", "tech": "reinforced_leather", "category": "armor", "cost": {"hide": 2, "bronze": 1}, "desc": "Feet slot (+5% Armor DR)."},
	"leather_bracers": {"id": "leather_bracers", "name": "Leather Bracers", "tech": "reinforced_leather", "category": "armor", "cost": {"hide": 2}, "desc": "Wrists slot (+4% Armor DR)."},
	"bronze_helm": {"id": "bronze_helm", "name": "Bronze Helm", "tech": "bronze_armor", "category": "armor", "cost": {"bronze": 2, "hide": 1}, "desc": "Head slot (+9% Armor DR)."},
	"bronze_cuirass": {"id": "bronze_cuirass", "name": "Bronze Cuirass", "tech": "bronze_armor", "category": "armor", "cost": {"bronze": 4, "hide": 2}, "desc": "Chest slot (+17% Armor DR)."},
	"bronze_greaves": {"id": "bronze_greaves", "name": "Bronze Greaves", "tech": "bronze_armor", "category": "armor", "cost": {"bronze": 3, "hide": 1}, "desc": "Legs slot (+11% Armor DR)."},
	"bronze_boots": {"id": "bronze_boots", "name": "Bronze Sabatons", "tech": "bronze_armor", "category": "armor", "cost": {"bronze": 2, "hide": 1}, "desc": "Feet slot (+7% Armor DR)."},
	"bronze_vambraces": {"id": "bronze_vambraces", "name": "Bronze Vambraces", "tech": "bronze_armor", "category": "armor", "cost": {"bronze": 2}, "desc": "Wrists slot (+6% Armor DR)."},
}

const STRUCTURE_DATA: Dictionary = {
	"wood_palisade": {
		"id": "wood_palisade",
		"name": "Wood Palisade",
		"tech": "wood_palisade",
		"max_hp": 180,
		"cost": {"wood": 6},
		"model": "res://assets/models/wall_wood.glb",
		"size": Vector3(3.2, 2.8, 0.65),
	},
	"reinforced_wall": {
		"id": "reinforced_wall",
		"name": "Bronze-Stone Wall",
		"tech": "reinforced_wall",
		"max_hp": 420,
		"cost": {"stone": 8, "bronze": 2},
		"model": "res://assets/models/wall_bronze_stone.glb",
		"size": Vector3(3.2, 3.1, 0.75),
	},
	"smelter": {
		"id": "smelter",
		"name": "Stone Smelter",
		"tech": "bronze_smelter",
		"max_hp": 220,
		"cost": {"stone": 8, "wood": 2},
		"model": "res://assets/models/smelter.glb",
		"size": Vector3(1.6, 2.0, 1.6),
	},
}

const ARMOR_REDUCTION: Dictionary = {
	"none": 0.0,
	"hide_armor": 0.20,
	"reinforced_leather": 0.35,
	"bronze_armor": 0.50,
}

const WEAPON_STATS: Dictionary = {
	"hands": {"damage": 8, "harvest_mult": 1, "range": 2.8, "cooldown": 0.45, "structure_mult": 0.3},
	"stone_axe": {"damage": 16, "harvest_mult": 1, "range": 3.0, "cooldown": 0.45, "structure_mult": 0.8},
	"bronze_axe": {"damage": 22, "harvest_mult": 2, "range": 3.1, "cooldown": 0.40, "structure_mult": 1.1},
	"stone_pickaxe": {"damage": 15, "harvest_mult": 1, "range": 3.0, "cooldown": 0.48, "structure_mult": 0.7},
	"bronze_pickaxe": {"damage": 22, "harvest_mult": 2, "range": 3.1, "cooldown": 0.42, "structure_mult": 1.0},
	"spear": {"damage": 28, "harvest_mult": 1, "range": 3.6, "cooldown": 0.55, "structure_mult": 1.0},
	"bronze_spear": {"damage": 42, "harvest_mult": 1, "range": 3.8, "cooldown": 0.52, "structure_mult": 1.4},
	"light_bow": {"damage": 24, "harvest_mult": 0, "range": 55.0, "cooldown": 0.65, "structure_mult": 0.4},
}


static func get_starter_techs() -> Array[String]:
	var out: Array[String] = []
	for tid in TECHS:
		if TECHS[tid].get("starter", false):
			out.append(tid)
	return out


static func get_techs_for_era(era_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tid in TECHS:
		if int(TECHS[tid]["era"]) == era_id:
			out.append(TECHS[tid])
	return out


static func can_unlock(tech_id: String, unlocked_list: Array, tech_points: int) -> Dictionary:
	if not TECHS.has(tech_id):
		return {"ok": false, "reason": "Unknown tech."}
	var t: Dictionary = TECHS[tech_id]
	if not bool(t.get("implemented", false)):
		return {"ok": false, "reason": "Future Age (not yet playable in v1)."}
	if unlocked_list.has(tech_id):
		return {"ok": false, "reason": "Already unlocked."}
	var cost: int = int(t.get("cost_tp", 0))
	if tech_points < cost:
		return {"ok": false, "reason": "Need %d Tech Points." % cost}
	for req in t.get("prereqs", []):
		if not unlocked_list.has(req):
			var req_name: String = TECHS.get(req, {}).get("name", req)
			return {"ok": false, "reason": "Requires %s." % req_name}
	return {"ok": true, "reason": ""}


static func can_afford(inventory: Dictionary, cost: Dictionary) -> bool:
	for res_key in cost:
		if int(inventory.get(res_key, 0)) < int(cost[res_key]):
			return false
	return true


static func deduct_cost(inventory: Dictionary, cost: Dictionary) -> void:
	for res_key in cost:
		inventory[res_key] = int(inventory.get(res_key, 0)) - int(cost[res_key])


static func get_crafting_recipe(item_id: String) -> Dictionary:
	return RECIPES.get(item_id, {})


static func get_armor_reduction(armor_id: String) -> float:
	return float(ARMOR_REDUCTION.get(armor_id, 0.0))


static func get_weapon_stats(weapon_id: String) -> Dictionary:
	return WEAPON_STATS.get(weapon_id, WEAPON_STATS["hands"])


static func can_tool_harvest_node(tool_id: String, node_type: String) -> Dictionary:
	var is_axe := tool_id in ["stone_axe", "bronze_axe"]
	var is_pick := tool_id in ["stone_pickaxe", "bronze_pickaxe"]
	if node_type in ["wood", "bush"]:
		if is_axe:
			return {"ok": true, "reason": ""}
		if is_pick:
			return {"ok": false, "reason": "Pickaxe only works on stone & ore — use an Axe on trees and bushes!"}
		return {"ok": false, "reason": "Craft a Stone Axe [C] to chop trees and bushes!"}
	elif node_type in ["stone", "copper", "tin"]:
		if is_pick:
			return {"ok": true, "reason": ""}
		if is_axe:
			return {"ok": false, "reason": "Axe only works on trees & bushes — use a Pickaxe on stone and ore!"}
		return {"ok": false, "reason": "Craft a Stone Pickaxe [C] to mine stone and ore!"}
	return {"ok": true, "reason": ""}


static func get_structure_stats(struct_id: String) -> Dictionary:
	return STRUCTURE_DATA.get(struct_id, {})


static func create_empty_equipment() -> Dictionary:
	var out: Dictionary = {}
	for s: String in EQUIP_SLOTS:
		out[s] = ""
	return out


static func get_item_data(item_id: String) -> Dictionary:
	return ITEM_DATA.get(item_id, {})


static func get_item_slot(item_id: String) -> String:
	var d: Dictionary = ITEM_DATA.get(item_id, {})
	return str(d.get("slot", ""))


static func compute_total_armor_reduction(equipment: Dictionary) -> float:
	var total: float = 0.0
	for s: String in ["head", "chest", "legs", "feet", "wrists", "off_hand"]:
		var item_id: String = str(equipment.get(s, ""))
		if item_id != "" and ITEM_DATA.has(item_id):
			total += float(ITEM_DATA[item_id].get("armor_pct", 0.0))
	return clampf(total, 0.0, 0.65)
