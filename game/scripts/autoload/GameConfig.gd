extends Node

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 4

const NODE_PERIMETER_RADIUS: float = 14.0
const NODE_CORE_EXCLUSION_RADIUS: float = 2.6
const ARENA_HALF_EXTENT: float = 500.0
const CAMP_X: float = 425.0
const CAMP_Z: float = 50.0
const WATER_LEVEL: float = 9.0 # Reference island moat water level (use TerrainMath.get_water_level(x, z) for sloped river)

const TEAM_NONE: int = 0
const TEAM_RED: int = 1
const TEAM_BLUE: int = 2

const TEAM_NAMES := {
	TEAM_NONE: "Neutral",
	TEAM_RED: "Crimson",
	TEAM_BLUE: "Cobalt",
}

const TEAM_COLORS := {
	TEAM_NONE: Color(0.75, 0.78, 0.84, 1.0),
	TEAM_RED: Color(0.88, 0.25, 0.22, 1.0),
	TEAM_BLUE: Color(0.22, 0.52, 0.92, 1.0),
}

const DEFAULT_POINT_CAP: int = 5000
const DEFAULT_MATCH_DURATION_SEC: float = 3600.0
const RESPAWN_TIME_SEC: float = 5.0
const SMELTER_INTERACT_RADIUS: float = 6.0

const FIBER_PLANTS := ["tall_grass", "reed"]
const MINERALS := ["stone", "copper", "tin", "iron"]
const RESOURCE_LABELS := {
	"wood": "Wood",
	"stone": "Stone",
	"hide": "Hide",
	"copper": "Copper",
	"tin": "Tin",
	"iron": "Iron",
	"bronze": "Bronze",
	"arrows": "Arrows",
	"yarrow": "Yarrow",
	"plant_fiber": "Plant Fiber",
}

const NODE_DEFINITIONS: Array[Dictionary] = [
	{
		"id": "citadel",
		"name": "Central Citadel",
		"pos": Vector3(0.0, 0.0, 60.0),
		"resource": "stone",
		"base_cost": 12,
	},
	{
		"id": "timber_ridge",
		"name": "Timber Ridge",
		"pos": Vector3(185.0, 0.0, -240.0),
		"resource": "wood",
		"base_cost": 12,
	},
	{
		"id": "quarry_basin",
		"name": "Southwood Glade",
		"pos": Vector3(-275.0, 0.0, 335.0),
		"resource": "stone",
		"base_cost": 10,
	},
	{
		"id": "west_outpost",
		"name": "Highland Creek",
		"pos": Vector3(-335.0, 0.0, -285.0),
		"resource": "wood",
		"base_cost": 8,
	},
	{
		"id": "east_outpost",
		"name": "Coastal Crossing",
		"pos": Vector3(230.0, 0.0, 310.0),
		"resource": "wood",
		"base_cost": 8,
	},
]

const STARTING_INVENTORY := {
	"wood": 0,
	"stone": 0,
	"hide": 0,
	"copper": 0,
	"tin": 0,
	"iron": 0,
	"bronze": 0,
	"arrows": 0,
	"yarrow": 0,
	"plant_fiber": 0,
}

const STARTING_TECH_POINTS: int = 2
# Lifetime TP cap per match (including the starting points). Paid techs
# cost 16 TP in total, so 12 means at least 4 TP worth must be skipped
# every match — choices stay meaningful instead of unlocking everything.
const MAX_TOTAL_TECH_POINTS: int = 12

const XP_REWARDS := {
	"pickup_ground": 10,
	"harvest_wood": 12,
	"harvest_stone": 14,
	"harvest_ore": 18,
	"node_depleted_bonus": 15,
	"hunt_rabbit": 25,
	"hunt_deer": 45,
	"hunt_bear": 80,
	"craft_ammo": 10,
	"craft_item": 20,
	"smelt_bronze": 25,
	"build_structure": 25,
	"claim_node": 90,
	"steal_node": 150,
	"kill_player": 120,
}

static func get_xp_for_next_level(current_level: int) -> int:
	return 100 + (maxi(1, current_level) - 1) * 50

var automated_test_mode: bool = false


func _ready() -> void:
	var all_args: Array[String] = []
	for a: String in OS.get_cmdline_args():
		all_args.append(a)
	for a: String in OS.get_cmdline_user_args():
		all_args.append(a)
	if DisplayServer.get_name() == "headless" or all_args.has("--no-capture") or all_args.has("--background-test"):
		automated_test_mode = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_mouse_mode_safe(mode: int) -> void:
	if automated_test_mode and mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	Input.mouse_mode = mode


static func create_empty_inventory() -> Dictionary:
	return STARTING_INVENTORY.duplicate(true)


static func get_team_name(team: int) -> String:
	return TEAM_NAMES.get(team, "Neutral")


static func get_team_color(team: int) -> Color:
	return TEAM_COLORS.get(team, Color.WHITE)


static func get_spawn_position(team: int, index_in_team: int = 0) -> Vector3:
	var z_offset: float = -4.0 if (index_in_team % 2 == 0) else 4.0
	if team == TEAM_RED:
		return Vector3(-CAMP_X, 0.2, CAMP_Z + z_offset)
	elif team == TEAM_BLUE:
		return Vector3(CAMP_X, 0.2, CAMP_Z + z_offset)
	return Vector3(0.0, 0.2, 60.0 + z_offset)
