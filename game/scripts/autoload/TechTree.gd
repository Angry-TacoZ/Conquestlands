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
		"desc": "Starter defensive timber wall (180 HP) placed inside claimed node perimeters.",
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
		"desc": "Light sewn hide armor reducing incoming player damage by 20%.",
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
		"name": "Bronze Tools",
		"era": 2,
		"cost_tp": 1,
		"prereqs": ["bronze_smelter"],
		"starter": false,
		"implemented": true,
		"desc": "Unlocks Bronze Axe & Bronze Pickaxe for 2x wood, bush, stone, and ore yield.",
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
		"desc": "Treated light leather armor: 35% damage reduction with full sprint speed.",
	},
	"bronze_armor": {
		"id": "bronze_armor",
		"name": "Bronze Plate Armor",
		"era": 2,
		"cost_tp": 2,
		"prereqs": ["bronze_smelter", "hide_armor"],
		"starter": false,
		"implemented": true,
		"desc": "Heavy bronze chest & pauldrons: 50% damage reduction.",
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

const RECIPES: Dictionary = {
	"stone_axe": {
		"id": "stone_axe",
		"name": "Stone Axe",
		"tech": "stone_tools",
		"category": "tool",
		"cost": {"wood": 2, "stone": 2},
		"desc": "Equips Stone Axe in Slot 1 (harvests Trees & Bushes only).",
	},
	"stone_pickaxe": {
		"id": "stone_pickaxe",
		"name": "Stone Pickaxe",
		"tech": "stone_tools",
		"category": "tool",
		"cost": {"wood": 2, "stone": 2},
		"desc": "Equips Stone Pickaxe in Slot 2 (mines Stone & Ore only).",
	},
	"spear": {
		"id": "spear",
		"name": "Stone Spear",
		"tech": "spear",
		"category": "weapon",
		"cost": {"wood": 3, "stone": 2},
		"desc": "Equips/upgrades your Spear slot to Stone Spear (28 DMG).",
	},
	"light_bow": {
		"id": "light_bow",
		"name": "Light Bow (+8 Arrows)",
		"tech": "light_bow",
		"category": "weapon",
		"cost": {"wood": 4, "hide": 2},
		"desc": "Unlocks Bow combat and grants 8 starter arrows.",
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
	"hide_armor": {
		"id": "hide_armor",
		"name": "Animal Hide Armor",
		"tech": "hide_armor",
		"category": "armor",
		"cost": {"hide": 4, "wood": 1},
		"desc": "Equips Light Hide Armor (20% damage reduction).",
	},
	"bronze_axe": {
		"id": "bronze_axe",
		"name": "Bronze Axe",
		"tech": "bronze_tools",
		"category": "tool",
		"cost": {"bronze": 2, "wood": 2},
		"desc": "Upgrades Slot 1 to Bronze Axe (2x Tree & Bush yield).",
	},
	"bronze_pickaxe": {
		"id": "bronze_pickaxe",
		"name": "Bronze Pickaxe",
		"tech": "bronze_tools",
		"category": "tool",
		"cost": {"bronze": 3, "wood": 2},
		"desc": "Upgrades Slot 2 to Bronze Pickaxe (2x Stone & Ore yield).",
	},
	"bronze_spear": {
		"id": "bronze_spear",
		"name": "Bronze Spear",
		"tech": "bronze_spear",
		"category": "weapon",
		"cost": {"bronze": 3, "wood": 2},
		"desc": "Upgrades your Spear slot to Bronze Spear (42 DMG).",
	},
	"reinforced_leather": {
		"id": "reinforced_leather",
		"name": "Improved Leather Armor",
		"tech": "reinforced_leather",
		"category": "armor",
		"cost": {"hide": 5, "bronze": 1},
		"desc": "Equips Improved Leather Armor (35% damage reduction).",
	},
	"bronze_armor": {
		"id": "bronze_armor",
		"name": "Bronze Plate Armor",
		"tech": "bronze_armor",
		"category": "armor",
		"cost": {"bronze": 5, "hide": 2},
		"desc": "Equips Heavy Bronze Armor (50% damage reduction).",
	},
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
	elif node_type == "hide":
		if is_pick:
			return {"ok": false, "reason": "Pickaxe only works on stone & ore!"}
		return {"ok": true, "reason": ""}
	return {"ok": true, "reason": ""}


static func get_structure_stats(struct_id: String) -> Dictionary:
	return STRUCTURE_DATA.get(struct_id, {})
