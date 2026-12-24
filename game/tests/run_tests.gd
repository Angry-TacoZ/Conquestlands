extends Node

const PerfTestUtil = preload("res://tests/PerfTestUtil.gd")

var _failures: Array[String] = []
var _passed: int = 0


func _ready() -> void:
	PerfTestUtil.configure_background_test_window()
	call_deferred("_run_all")


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", label)
	else:
		_failures.append(label)
		printerr("[FAIL] ", label)


func _assert_eq(actual, expected, label: String) -> void:
	if actual == expected:
		_passed += 1
		print("[PASS] ", label)
	else:
		var msg := "%s (expected=%s, actual=%s)" % [label, str(expected), str(actual)]
		_failures.append(msg)
		printerr("[FAIL] ", msg)


func _run_all() -> void:
	print("=== CONQUESTLANDS AUTOMATED TEST SUITE ===")
	_test_tech_tree()
	_test_glb_models()
	_test_texture_compression_policy()
	_test_mining()
	var transitions := preload("res://tests/gait_transitions.gd").new()
	add_child(transitions)
	transitions.run()
	_assert_eq(transitions.results.size(), transitions.EXPECTED_CHECKS, "All gait and client checks ran")
	for label in transitions.results:
		_assert_true(transitions.results[label], label)
	transitions.free()
	await _test_audio_manager()
	_test_solo_test_mode()
	await _test_survival_tools_and_pickups()
	await _test_wildlife_and_forest()
	await _test_animal_animations()
	await _test_inventory_and_equipment()
	await _test_tactical_map()
	await _test_graphics_settings()
	await _test_chunked_world_build()
	await _test_world_territory_building_combat_scoring()

	print("=== SUMMARY: %d passed, %d failed ===" % [_passed, _failures.size()])
	if _failures.is_empty():
		get_tree().quit(0)
	else:
		for f in _failures:
			printerr("FAILURE: ", f)
		get_tree().quit(1)


func _test_audio_manager() -> void:
	_assert_eq(AudioManager.SFX_IDS.size(), 20, "AudioManager defines all 20 SFX IDs")
	for sfx_id: String in AudioManager.SFX_IDS:
		var has_stream := AudioManager.sfx_streams.has(sfx_id) and AudioManager.sfx_streams[sfx_id] is AudioStream
		_assert_true(has_stream, "AudioManager loaded SFX stream: " + sfx_id)

	for cue: String in ["chop_wood", "mine_ore", "punch", "metal_clang", "build_place", "bear_warning", "deer_call"]:
		var clip := AudioManager.sfx_streams.get(cue) as AudioStreamMP3
		_assert_true(clip != null and not clip.loop and clip.get_length() > 0, "One-shot MP3: " + cue)
	var theme := AudioManager._load_music_stream("menu_theme") as AudioStreamMP3
	_assert_true(theme != null and theme.loop, "Supplied menu track loops")
	for weapon: String in ["bronze_axe", "bronze_pickaxe", "bronze_spear"]:
		_assert_eq(World.impact_sfx(weapon, true), "metal_clang", weapon + " vs structure")
		_assert_eq(World.impact_sfx(weapon, false, true), "metal_clang", weapon + " vs armor")
		_assert_eq(World.impact_sfx(weapon, false), "hit_flesh", weapon + " vs flesh")
	_assert_eq(World.impact_sfx("hands", false), "punch", "Unarmed hit")
	_assert_eq(World.impact_sfx("stone_axe", true), "hit_structure", "Stone vs structure")
	_assert_eq(World.impact_sfx("spear", false, true), "hit_flesh", "Nonmetal vs armor")
	_assert_eq(World.impact_sfx("", false, true), "hit_flesh", "No melee weapon supplied")
	var orig_sfx := AudioManager.sfx_volume
	var orig_mus := AudioManager.music_volume
	AudioManager.set_sfx_volume(1.5, false)
	_assert_eq(AudioManager.sfx_volume, 1.0, "set_sfx_volume clamps upper bound to 1.0")
	AudioManager.set_sfx_volume(-0.4, false)
	_assert_eq(AudioManager.sfx_volume, 0.0, "set_sfx_volume clamps lower bound to 0.0")
	AudioManager.set_music_volume(2.0, false)
	_assert_eq(AudioManager.music_volume, 1.0, "set_music_volume clamps upper bound to 1.0")
	AudioManager.set_music_volume(-1.0, false)
	_assert_eq(AudioManager.music_volume, 0.0, "set_music_volume clamps lower bound to 0.0")
	AudioManager.set_sfx_volume(orig_sfx, true)
	AudioManager.set_music_volume(orig_mus, true)

	AudioManager.play_sfx_2d("chop_wood")
	AudioManager.play_sfx_3d("mine_ore", Vector3.ZERO)
	AudioManager.play_music("explore_theme")
	AudioManager.stop_music()
	_assert_true(true, "AudioManager 2D/3D SFX and music calls execute cleanly")

	var explore_path := "res://assets/audio/music/explore_theme.ogg"
	_assert_true(ResourceLoader.exists(explore_path), "explore_theme.ogg exists")
	var explore_stream := load(explore_path) as AudioStream
	_assert_true(explore_stream != null, "explore_theme.ogg loads as AudioStream")

	var combat_path := "res://assets/audio/music/combat_theme.ogg"
	_assert_true(ResourceLoader.exists(combat_path), "combat_theme.ogg exists")
	var combat_stream := load(combat_path) as AudioStream
	_assert_true(combat_stream != null, "combat_theme.ogg loads as AudioStream")

	AudioManager.play_music("explore_theme")
	AudioManager.clear_combat_music()
	_assert_true(not AudioManager.is_in_combat_music(), "Combat music initially inactive while exploring")
	AudioManager.trigger_combat_music(5.0)
	_assert_true(AudioManager.is_in_combat_music(), "trigger_combat_music activates combat state")
	AudioManager.clear_combat_music()
	_assert_true(not AudioManager.is_in_combat_music(), "clear_combat_music returns to out-of-combat state")
	AudioManager.stop_music()

	# Startup splash + MainMenu Audio Mix sliders test
	_assert_eq(String(ProjectSettings.get_setting("application/run/main_scene")), "res://scenes/splash.tscn", "Startup shows Tacovia Creations splash scene first")
	_assert_true(load("res://scenes/splash.tscn") as PackedScene != null, "Splash scene loads")
	# Splash caches the threaded menu scene and holds minimum display:
	# re-polling after load must not consume the token and bypass the hold.
	ResourceLoader.load_threaded_request("res://scenes/main_menu_live.tscn")
	var splash_inst: Node = load("res://scripts/ui/Splash.gd").new()
	splash_inst.set("_start_msec", Time.get_ticks_msec())
	var splash_wait: int = 0
	while splash_inst.get("_menu_scene") == null and splash_wait < 1200:
		splash_inst.call("_process", 0.016)
		await get_tree().process_frame
		splash_wait += 1
	_assert_true(splash_inst.get("_menu_scene") != null, "Splash caches threaded menu scene on load")
	splash_inst.set("_transitioned", false)
	splash_inst.set("_start_msec", Time.get_ticks_msec())
	for _si in range(3):
		splash_inst.call("_process", 0.016)
	_assert_true(not bool(splash_inst.get("_transitioned")), "Splash minimum hold not bypassed after caching")
	splash_inst.set("_start_msec", Time.get_ticks_msec() - 10000)
	splash_inst.call("_process", 0.016)
	_assert_true(bool(splash_inst.get("_transitioned")), "Splash transitions after hold once scene cached")
	splash_inst.free()
	var menu_scene := load("res://scenes/main_menu_live.tscn") as PackedScene
	var menu: Node = menu_scene.instantiate()
	get_tree().root.add_child(menu)
	await get_tree().process_frame
	var m_slider: HSlider = menu.get("_music_slider")
	var s_slider: HSlider = menu.get("_sfx_slider")
	_assert_true(m_slider != null and s_slider != null, "MainMenu exposes Music and SFX HSliders")
	if m_slider and s_slider:
		m_slider.value = 0.25
		s_slider.value = 0.65
		_assert_true(absf(AudioManager.music_volume - 0.25) < 0.01, "MainMenu Music slider updates AudioManager.music_volume")
		_assert_true(absf(AudioManager.sfx_volume - 0.65) < 0.01, "MainMenu SFX slider updates AudioManager.sfx_volume")
	AudioManager.set_sfx_volume(orig_sfx, true)
	AudioManager.set_music_volume(orig_mus, true)
	AudioManager.stop_music()
	menu.queue_free()
	await get_tree().process_frame


func _test_solo_test_mode() -> void:
	_assert_true(absf(GameConfig.DEFAULT_MATCH_DURATION_SEC - 3600.0) < 0.01, "GameConfig.DEFAULT_MATCH_DURATION_SEC is 1 hour (3600.0s)")
	var orig_settings: Dictionary = NetworkManager.match_settings.duplicate(true)
	var err_blue := NetworkManager.start_solo_test("SoloTester", GameConfig.TEAM_BLUE, {"point_cap": 150, "match_duration_sec": 300.0}, false)
	_assert_eq(err_blue, OK, "Solo Test Mode starts cleanly on Cobalt (Blue)")
	_assert_true(NetworkManager.is_solo_test, "NetworkManager.is_solo_test set to true")
	_assert_true(NetworkManager.is_host(), "Solo Test Mode runs as authoritative local host")
	_assert_eq(NetworkManager.players.size(), 1, "Solo Test Mode registers single player")
	_assert_eq(int(NetworkManager.players[1]["team"]), GameConfig.TEAM_BLUE, "Solo Test Mode honors Cobalt (Blue) team selection")
	_assert_eq(int(NetworkManager.match_settings["point_cap"]), 150, "Solo Test Mode applies selected point_cap")
	NetworkManager.leave_game()
	_assert_true(not NetworkManager.is_solo_test, "leave_game resets is_solo_test")

	var err_red := NetworkManager.start_solo_test("SoloRed", GameConfig.TEAM_RED, {}, false)
	_assert_eq(err_red, OK, "Solo Test Mode starts cleanly on Crimson (Red)")
	_assert_eq(int(NetworkManager.players[1]["team"]), GameConfig.TEAM_RED, "Solo Test Mode honors Crimson (Red) team selection")
	NetworkManager.leave_game()
	NetworkManager.match_settings = orig_settings


func _test_survival_tools_and_pickups() -> void:
	# 1. Tool harvest eligibility matrix
	var hands_wood: Dictionary = TechTree.can_tool_harvest_node("hands", "wood")
	_assert_true(not bool(hands_wood.get("ok", true)), "Empty hands cannot harvest trees")
	var hands_bush: Dictionary = TechTree.can_tool_harvest_node("hands", "bush")
	_assert_true(not bool(hands_bush.get("ok", true)), "Empty hands cannot harvest bushes")
	var hands_stone: Dictionary = TechTree.can_tool_harvest_node("hands", "stone")
	_assert_true(not bool(hands_stone.get("ok", true)), "Empty hands cannot harvest stone")

	_assert_true(bool(TechTree.can_tool_harvest_node("stone_axe", "wood").get("ok", false)), "Stone Axe can harvest trees")
	_assert_true(bool(TechTree.can_tool_harvest_node("stone_axe", "bush").get("ok", false)), "Stone Axe can harvest bushes")
	_assert_true(bool(TechTree.can_tool_harvest_node("bronze_axe", "wood").get("ok", false)), "Bronze Axe can harvest trees")
	_assert_true(bool(TechTree.can_tool_harvest_node("bronze_axe", "bush").get("ok", false)), "Bronze Axe can harvest bushes")
	_assert_true(not bool(TechTree.can_tool_harvest_node("stone_axe", "stone").get("ok", true)), "Stone Axe cannot harvest stone")
	_assert_true(not bool(TechTree.can_tool_harvest_node("bronze_axe", "copper").get("ok", true)), "Bronze Axe cannot harvest copper")
	_assert_true(not bool(TechTree.can_tool_harvest_node("stone_axe", "tin").get("ok", true)), "Stone Axe cannot harvest tin")

	_assert_true(bool(TechTree.can_tool_harvest_node("stone_pickaxe", "stone").get("ok", false)), "Stone Pickaxe can harvest stone")
	_assert_true(bool(TechTree.can_tool_harvest_node("stone_pickaxe", "copper").get("ok", false)), "Stone Pickaxe can harvest copper")
	_assert_true(bool(TechTree.can_tool_harvest_node("stone_pickaxe", "tin").get("ok", false)), "Stone Pickaxe can harvest tin")
	_assert_true(bool(TechTree.can_tool_harvest_node("bronze_pickaxe", "tin").get("ok", false)), "Bronze Pickaxe can harvest tin")
	# Iron is Bronze Age only: every tool except the bronze pickaxe is rejected.
	for bad_tool: String in ["stone_pickaxe", "stone_axe", "bronze_axe", "hands", "spear", "bronze_spear", ""]:
		var iron_check: Dictionary = TechTree.can_tool_harvest_node(bad_tool, "iron")
		_assert_true(not bool(iron_check.get("ok", true)), "Tool '%s' cannot harvest iron" % bad_tool)
		_assert_eq(String(iron_check.get("reason", "")), "Requires a Bronze Pickaxe to mine Iron", "Tool '%s' on iron explains the bronze pickaxe requirement" % bad_tool)
	_assert_true(bool(TechTree.can_tool_harvest_node("bronze_pickaxe", "iron").get("ok", false)), "Bronze Pickaxe can harvest iron")
	_assert_true(not bool(TechTree.can_tool_harvest_node("stone_pickaxe", "wood").get("ok", true)), "Stone Pickaxe cannot harvest trees")
	_assert_true(not bool(TechTree.can_tool_harvest_node("bronze_pickaxe", "bush").get("ok", true)), "Bronze Pickaxe cannot harvest bushes")

	for plant_type: String in ["tall_grass", "reed"]:
		for tool: String in ["stone_axe", "bronze_axe", "stone_sickle"]:
			_assert_true(bool(TechTree.can_tool_harvest_node(tool, plant_type).ok), "%s cuts %s" % [tool, plant_type])
		for tool: String in ["hands", "stone_pickaxe", "bronze_pickaxe", "spear", "bronze_spear", "light_bow"]:
			_assert_true(not bool(TechTree.can_tool_harvest_node(tool, plant_type).ok), "%s cannot cut %s" % [tool, plant_type])
	_assert_true(not bool(TechTree.can_tool_harvest_node("stone_sickle", "short_grass").ok), "Short grass is decorative")
	_assert_true(not bool(TechTree.can_tool_harvest_node("stone_sickle", "wood").ok), "Stone Sickle cannot harvest trees")

	# 2. Live World spawn (Solo Test Mode host), empty-handed start, tech sync, crafting UI, ground pickups, and bush resource nodes
	var solo_err: int = NetworkManager.start_solo_test("TestBlue", GameConfig.TEAM_BLUE, {}, false)
	_assert_eq(solo_err, OK, "Solo Test Mode starts cleanly for survival regression")
	var world_scene: PackedScene = load("res://scenes/world.tscn")
	var world: Node = world_scene.instantiate()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	var p1: Node = world.players.get(1, null)
	_assert_true(p1 != null, "Player 1 spawned in survival test world")
	if p1 != null:
		_assert_eq(String(p1.axe_tier_id), "", "Player starts without an axe")
		_assert_eq(String(p1.pick_tier_id), "", "Player starts without a pickaxe")
		_assert_true(p1.unlocked_techs.has("stone_tools"), "Player starts with stone_tools unlocked")
		_assert_true(p1.unlocked_techs.has("wood_palisade"), "Player starts with wood_palisade unlocked")

		p1.push_player_state()
		await get_tree().process_frame
		_assert_true(p1.unlocked_techs.has("stone_tools"), "push_player_state preserves starter stone_tools on host")
		_assert_true(p1.unlocked_techs.has("wood_palisade"), "push_player_state preserves starter wood_palisade on host")

		p1.request_unlock_tech("spear")
		await get_tree().process_frame
		_assert_true(p1.unlocked_techs.has("spear"), "Unlocking spear persists after host sync_player_state")
		_assert_true(p1.unlocked_techs.has("stone_tools"), "stone_tools stays unlocked after unlocking spear")

		world.hud._rebuild_crafting()
		var craft_list: VBoxContainer = world.hud._craft_list
		var find_craft_btn := func(meta_key: String, meta_val: String) -> Button:
			for row_node: Node in craft_list.get_children():
				for ch: Node in row_node.get_children():
					if ch is Button and ch.has_meta(meta_key) and str(ch.get_meta(meta_key)) == meta_val:
						return ch as Button
			return null
		var btn0: Button = find_craft_btn.call("recipe_id", "stone_axe")
		var btn1: Button = find_craft_btn.call("recipe_id", "stone_pickaxe")
		_assert_true(btn0 != null and btn1 != null, "Crafting menu populates Stone Axe and Stone Pickaxe rows")
		if btn0 != null and btn1 != null:
			_assert_true(btn0.text != "Locked [T]", "Stone Axe does not show Locked [T] in Crafting menu")
			_assert_true(btn1.text != "Locked [T]", "Stone Pickaxe does not show Locked [T] in Crafting menu")
			_assert_eq(btn0.text, "Need Res", "Stone Axe shows Need Res before gathering materials")
			_assert_eq(btn1.text, "Need Res", "Stone Pickaxe shows Need Res before gathering materials")

		# Verify Stone Smelter structure row in [C]: locked -> unlocked/Need Res -> unlocked/Place [6]
		var s_btn_locked: Button = find_craft_btn.call("struct_id", "smelter")
		_assert_true(s_btn_locked != null and s_btn_locked.text == "Locked [T]" and s_btn_locked.disabled, "Stone Smelter structure row shows disabled Locked [T] before research")

		p1.inventory["wood"] = 2
		p1.inventory["stone"] = 2
		world.hud._rebuild_crafting()
		await get_tree().process_frame
		var btn0_after: Button = find_craft_btn.call("recipe_id", "stone_axe")
		var btn1_after: Button = find_craft_btn.call("recipe_id", "stone_pickaxe")
		if btn0_after != null and btn1_after != null:
			_assert_eq(btn0_after.text, "Craft", "Stone Axe shows Craft once resources are gathered")
			_assert_eq(btn1_after.text, "Craft", "Stone Pickaxe shows Craft once resources are gathered")

		p1.unlocked_techs.append("bronze_smelter")
		world.hud._rebuild_crafting()
		await get_tree().process_frame
		var s_btn_no_res: Button = find_craft_btn.call("struct_id", "smelter")
		_assert_true(s_btn_no_res != null and s_btn_no_res.text == "Need Res" and s_btn_no_res.disabled, "Stone Smelter structure row shows disabled Need Res after research without resources")
		_assert_true(world.hud._smelt_status_lbl.text.contains("Place one below"), "Smelting header points researched player to structure build row")

		p1.inventory["stone"] = 8
		p1.inventory["wood"] = 2
		world.hud._craft_panel.visible = true
		world.hud._rebuild_crafting()
		await get_tree().process_frame
		var s_btn_ready: Button = find_craft_btn.call("struct_id", "smelter")
		_assert_true(s_btn_ready != null and s_btn_ready.text == "Place [6]" and not s_btn_ready.disabled, "Stone Smelter structure row enables Place [6] once researched and affordable")
		if s_btn_ready != null:
			s_btn_ready.pressed.emit()
			await get_tree().process_frame
			_assert_true(not world.hud._craft_panel.visible and p1.active_slot == 5, "Clicking Place [6] closes Crafting menu and switches player to Smelter build slot")
		p1.enter_build_mode("reinforced_wall")
		_assert_true(p1.active_slot == 4 and p1.wall_variant == "reinforced_wall", "enter_build_mode('reinforced_wall') selects slot 4 with reinforced_wall")
		p1.enter_build_mode("smelter")
		_assert_true(p1.active_slot == 5 and p1.get_active_build_structure_id() == "smelter", "enter_build_mode('smelter') selects slot 5 and smelter build id")
		p1.active_slot = 0
		p1.wall_variant = "wood_palisade"
		p1.unlocked_techs.erase("bronze_smelter")
		p1.inventory["stone"] = 2
		p1.inventory["wood"] = 2

		p1.request_craft_item("stone_axe")
		await get_tree().process_frame
		_assert_eq(String(p1.axe_tier_id), "stone_axe", "Crafting stone_axe equips Stone Axe on host")
		_assert_true(p1.unlocked_techs.has("stone_tools"), "stone_tools remains unlocked after crafting Stone Axe")

	_assert_true(world.ground_pickups.size() >= 220, "World spawns >= 220 ground stick/stone pickups across full map (actual=%d)" % world.ground_pickups.size())
	var stick_count: int = 0
	var stone_count: int = 0
	var yarrow_count: int = 0
	var submerged_pickups: int = 0
	var quad_counts: Dictionary = {"NW": 0, "NE": 0, "SW": 0, "SE": 0}
	var quad_sticks: Dictionary = {"NW": 0, "NE": 0, "SW": 0, "SE": 0}
	var quad_stones: Dictionary = {"NW": 0, "NE": 0, "SW": 0, "SE": 0}
	for gp_uid_all in world.ground_pickups:
		var gp_all: Node = world.ground_pickups[gp_uid_all]
		if gp_all.pickup_kind == "stick":
			stick_count += 1
		elif gp_all.pickup_kind == "yarrow":
			yarrow_count += 1
		else:
			stone_count += 1
		var gpx: float = gp_all.global_position.x
		var gpz: float = gp_all.global_position.z
		if world.get_terrain_height(gpx, gpz) < TerrainMath.get_water_level(gpx, gpz) + 0.45:
			submerged_pickups += 1
		var qkey: String = ""
		if gpx < -100.0 and gpz < -100.0:
			qkey = "NW"
		elif gpx > 100.0 and gpz < -100.0:
			qkey = "NE"
		elif gpx < -100.0 and gpz > 100.0:
			qkey = "SW"
		elif gpx > 100.0 and gpz > 100.0:
			qkey = "SE"
		if qkey != "":
			quad_counts[qkey] = int(quad_counts[qkey]) + 1
			if gp_all.pickup_kind == "stick":
				quad_sticks[qkey] = int(quad_sticks[qkey]) + 1
			elif gp_all.pickup_kind == "stone":
				quad_stones[qkey] = int(quad_stones[qkey]) + 1
	_assert_true(stick_count >= 90 and stone_count >= 90, "Balanced world-wide pickups (sticks=%d, stones=%d)" % [stick_count, stone_count])
	_assert_true(yarrow_count >= 12, "World spawns >= 12 gatherable yarrow plants (actual=%d)" % yarrow_count)
	_assert_eq(submerged_pickups, 0, "Zero ground pickups spawn submerged in river water")
	for qk: String in ["NW", "NE", "SW", "SE"]:
		_assert_true(int(quad_counts[qk]) >= 10, "Quadrant %s has >= 10 scattered pickups (actual=%d)" % [qk, int(quad_counts[qk])])
		_assert_true(int(quad_sticks[qk]) >= 1 and int(quad_stones[qk]) >= 1, "Quadrant %s contains both sticks (%d) and stones (%d)" % [qk, int(quad_sticks[qk]), int(quad_stones[qk])])

	_assert_eq(GameConfig.ARENA_HALF_EXTENT, 500.0, "1 km x 1 km map uses ARENA_HALF_EXTENT == 500.0")
	_assert_true(world.terrain != null and world.terrain.collision_mode == 3, "Terrain3D loaded with FULL_GAME collision")
	var water_bands_ok: bool = true
	for band_idx in range(4):
		var water_node: MeshInstance3D = world.find_child("RiverWater_B%d" % band_idx, true, false) as MeshInstance3D
		water_bands_ok = water_bands_ok and water_node != null and water_node.mesh is ArrayMesh and water_node.material_override is ShaderMaterial
	_assert_true(water_bands_ok, "RiverWater uses sloped ArrayMesh bands with flowing water ShaderMaterial")
	for br_name: String in ["CitadelBridge_West", "CitadelBridge_East", "EastTribBridge_Main", "EastTribBridge_South"]:
		_assert_true(world.find_child(br_name, true, false) != null, "Timber bridge spawned: " + br_name)

	# 360-degree Central Citadel Island moat check at (0, 60)
	var island_wy: float = TerrainMath.get_water_level(0.0, 60.0)
	for dry_off: Vector2 in [Vector2(0, 0), Vector2(-14, 0), Vector2(14, 0), Vector2(0, -14), Vector2(0, 14)]:
		var dh: float = world.get_terrain_height(dry_off.x, 60.0 + dry_off.y)
		_assert_true(dh >= island_wy + 3.0, "Central Citadel island dry at (%.0f, %.0f): h=%.2fm (w=%.2f)" % [dry_off.x, 60.0 + dry_off.y, dh, island_wy])
	for moat_off: Vector2 in [
		Vector2(0, -48), Vector2(0, 48), Vector2(-48, 0), Vector2(48, 0),
		Vector2(-34, -34), Vector2(34, -34), Vector2(-34, 34), Vector2(34, 34),
	]:
		var mx: float = moat_off.x
		var mz: float = 60.0 + moat_off.y
		var m_wy: float = TerrainMath.get_water_level(mx, mz)
		var mh: float = world.get_terrain_height(mx, mz)
		_assert_true(mh < m_wy - 1.0, "Island moat submerged at (%.0f, %.0f): h=%.2fm (w=%.2f)" % [mx, mz, mh, m_wy])
	var w_br_l: float = world.get_terrain_height(-69.0, 60.0)
	var w_br_r: float = world.get_terrain_height(-27.0, 60.0)
	var e_br_l: float = world.get_terrain_height(27.0, 60.0)
	var e_br_r: float = world.get_terrain_height(69.0, 60.0)
	_assert_true(absf(w_br_l - 12.2) <= 0.6 and absf(w_br_r - 12.6) <= 0.6 and absf(e_br_l - 12.6) <= 0.6 and absf(e_br_r - 12.2) <= 0.6, "West & East Citadel bridge abutments sit flush with no berm (W:%.2f/%.2f E:%.2f/%.2f)" % [w_br_l, w_br_r, e_br_l, e_br_r])

	# Tributary carving checks (NW & East tributaries flow below local sloped water level)
	var nw_trib_h: float = world.get_terrain_height(-260.0, -225.0)
	var nw_trib_w: float = TerrainMath.get_water_level(-260.0, -225.0)
	_assert_true(nw_trib_h < nw_trib_w - 0.5, "NW tributary carved below local water (h=%.2f, w=%.2f)" % [nw_trib_h, nw_trib_w])
	var e_trib_h: float = world.get_terrain_height(285.0, -35.0)
	var e_trib_w: float = TerrainMath.get_water_level(285.0, -35.0)
	_assert_true(e_trib_h < e_trib_w - 0.5, "East tributary carved below local water (h=%.2f, w=%.2f)" % [e_trib_h, e_trib_w])

	# North-to-South watershed elevation & river slope gradient (Mountains -> Hills -> Coastal Plain)
	var north_sum: float = 0.0
	var center_sum: float = 0.0
	var south_sum: float = 0.0
	for sx in [-300.0, -150.0, 0.0, 150.0, 300.0]:
		north_sum += world.get_terrain_height(sx, -440.0)
		center_sum += world.get_terrain_height(sx, 60.0)
		south_sum += world.get_terrain_height(sx, 440.0)
	var north_avg: float = north_sum / 5.0
	var center_avg: float = center_sum / 5.0
	var south_avg: float = south_sum / 5.0
	_assert_true(north_avg > center_avg and center_avg > south_avg, "Watershed slopes N->S (N=%.2f > C=%.2f > S=%.2f)" % [north_avg, center_avg, south_avg])
	var wn: float = TerrainMath.get_water_level(0.0, -440.0)
	var wc: float = TerrainMath.get_water_level(0.0, 60.0)
	var ws: float = TerrainMath.get_water_level(0.0, 440.0)
	_assert_true(wn > wc and wc > ws, "Sloped river water flows south (N=%.2f > C=%.2f > S=%.2f)" % [wn, wc, ws])
	_assert_true(north_avg - south_avg >= 18.0, "Terrain3D has >= 18m north-to-south drop (delta=%.2fm)" % (north_avg - south_avg))

	_assert_eq(String(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")), "forward_plus", "Project uses Forward+ renderer")
	var world_env: WorldEnvironment = world.find_child("WorldEnvironment", true, false) as WorldEnvironment
	_assert_true(world_env != null and world_env.environment != null and world_env.environment.ssao_enabled, "WorldEnvironment enables real-time SSAO")
	_assert_true(world_env != null and world_env.environment != null and world_env.environment.sky != null and world_env.environment.sky.sky_material is ShaderMaterial, "Sky uses drifting cloud ShaderMaterial")
	_assert_true(world.find_child("PebbleClutter", true, false) == null, "No unlabeled decorative PebbleClutter exists in world")
	# Clutter expectations below are written for the High tier (9x9 grid,
	# doubled visibility ranges). Pin the tier for this section so saved
	# user settings on the test machine cannot change the outcome.
	var orig_clutter_setting: int = GraphicsManager.get_setting("clutter")
	GraphicsManager.set_setting("clutter", GraphicsManager.QUALITY_HIGH, false)
	world.force_refresh_clutter_around(Vector3(-425.0, 15.0, 50.0))
	var grass_root: Node = world.find_child("GrassClutter", true, false)
	var grass_chunk_count: int = 0
	var grass_total_instances: int = 0
	var grass_all_shader_ok: bool = true
	var grass_vis_ok: bool = true
	if grass_root != null:
		for child: Node in grass_root.get_children():
			var chunk_mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
			if chunk_mmi != null and chunk_mmi.multimesh != null:
				grass_chunk_count += 1
				grass_total_instances += chunk_mmi.multimesh.instance_count
				if not (chunk_mmi.material_override is ShaderMaterial) or chunk_mmi.extra_cull_margin < 2.0:
					grass_all_shader_ok = false
				if chunk_mmi.visibility_range_end < 112.0:
					grass_vis_ok = false
	_assert_eq(grass_chunk_count, 81, "GrassClutter uses dynamic 9x9 streaming (81 MultiMesh chunks)")
	_assert_true(grass_total_instances >= 18000, "Dynamic GrassClutter streams >= 18000 active instances (actual=%d)" % grass_total_instances)
	_assert_true(grass_chunk_count > 0 and grass_all_shader_ok, "Every GrassClutter chunk uses GPU wind ShaderMaterial and extra_cull_margin >= 2.0")
	_assert_true(grass_vis_ok, "Every GrassClutter chunk doubles visibility_range_end to >= 112m")
	var fern_root: Node = world.find_child("FernClutter", true, false)
	var fern_total: int = 0
	var fern_vis_ok: bool = true
	if fern_root != null:
		for child: Node in fern_root.get_children():
			var fm := child as MultiMeshInstance3D
			if fm != null and fm.multimesh != null:
				fern_total += fm.multimesh.instance_count
				if fm.visibility_range_end < 136.0:
					fern_vis_ok = false
	_assert_true(fern_total >= 400, "Dynamic FernClutter streams >= 400 active instances (actual=%d)" % fern_total)
	_assert_true(fern_vis_ok, "Every FernClutter chunk doubles visibility_range_end to >= 136m")
	var flower_root: Node = world.find_child("WildflowerClutter", true, false)
	var flower_total: int = 0
	var flower_vis_ok: bool = true
	if flower_root != null:
		for child: Node in flower_root.get_children():
			var flm := child as MultiMeshInstance3D
			if flm != null and flm.multimesh != null:
				flower_total += flm.multimesh.instance_count
				if flm.visibility_range_end < 124.0:
					flower_vis_ok = false
	_assert_true(flower_total >= 800, "Dynamic WildflowerClutter streams >= 800 active instances (actual=%d)" % flower_total)
	_assert_true(flower_vis_ok, "Every WildflowerClutter chunk doubles visibility_range_end to >= 124m")
	# Move camera center by 1 chunk to verify incremental slot recycling stays intact
	world._update_clutter_streaming(Vector3(-393.0, 15.0, 50.0))
	_assert_eq(world._chunk_slot_by_coord.size(), 81, "Clutter slot recycling keeps all 81 chunk slots mapped after shifting center")
	GraphicsManager.set_setting("clutter", orig_clutter_setting, false)
	var all_pickups_labeled: bool = true
	for gp_uid in world.ground_pickups:
		var gp_check: Node = world.ground_pickups[gp_uid]
		var lbl_txt: String = gp_check._label.text if gp_check._label else ""
		if not (lbl_txt.contains("Stick") or lbl_txt.contains("Loose Stone") or lbl_txt.contains("Yarrow")):
			all_pickups_labeled = false
			break
	_assert_true(all_pickups_labeled, "Every GroundPickup displays a Stick, Loose Stone, or Yarrow label")

	var tested_stick := false
	var tested_stone := false
	var tested_yarrow := false
	for pickup_uid in world.ground_pickups:
		var gp: Node = world.ground_pickups[pickup_uid]
		if gp.pickup_kind == "stick" and not tested_stick:
			var res_stick: Dictionary = gp.try_collect()
			_assert_true(bool(res_stick.get("ok", false)), "Stick ground pickup collects successfully")
			_assert_eq(String(res_stick.get("resource", "")), "wood", "Stick pickup yields wood")
			_assert_eq(int(res_stick.get("amount", 0)), 2, "Stick pickup yields 2 wood")
			tested_stick = true
		elif gp.pickup_kind == "stone" and not tested_stone:
			var res_stone: Dictionary = gp.try_collect()
			_assert_true(bool(res_stone.get("ok", false)), "Stone ground pickup collects successfully")
			_assert_eq(String(res_stone.get("resource", "")), "stone", "Stone pickup yields stone")
			_assert_eq(int(res_stone.get("amount", 0)), 2, "Stone pickup yields 2 stone")
			tested_stone = true
		elif gp.pickup_kind == "yarrow" and not tested_yarrow:
			var res_yarrow: Dictionary = gp.try_collect()
			_assert_true(bool(res_yarrow.get("ok", false)), "Yarrow ground pickup gathers successfully")
			_assert_eq(String(res_yarrow.get("resource", "")), "yarrow", "Yarrow pickup yields yarrow")
			_assert_eq(int(res_yarrow.get("amount", 0)), 1, "Yarrow pickup yields 1 yarrow")
			var yarrow_max_vis: float = 0.0
			var yarrow_stack: Array = [gp._mesh_holder]
			while not yarrow_stack.is_empty():
				var ynode: Node = yarrow_stack.pop_back()
				if ynode is MeshInstance3D:
					yarrow_max_vis = maxf(yarrow_max_vis, (ynode as MeshInstance3D).visibility_range_end)
				for ychild in ynode.get_children():
					yarrow_stack.append(ychild)
			_assert_true(yarrow_max_vis >= 200.0, "Yarrow pickup meshes render from distance (max range=%.0f m)" % yarrow_max_vis)
			_assert_eq(gp._label.visibility_range_end, 0.0, "Yarrow label renderer cutoff disabled (player enforces the 10 m gate)")
			gp.set_collected_state(false)
			if p1 != null:
				var yarrow_home: Vector3 = p1.global_position
				p1.global_position = gp.global_position + Vector3(3.0, 0.0, 0.0)
				p1.set("aimed_resource", null)
				_assert_true(not gp._is_label_wanted(), "Yarrow label hidden within 10 m when reticle is off it")
				p1.set("aimed_resource", gp)
				_assert_true(gp._is_label_wanted(), "Yarrow label shows within 10 m with reticle on it")
				p1.global_position = gp.global_position + Vector3(30.0, 0.0, 0.0)
				_assert_true(not gp._is_label_wanted(), "Yarrow label hidden beyond 10 m even with reticle on it")
				p1.set("aimed_resource", null)
				p1.global_position = yarrow_home
				_assert_true(not gp.is_processing(), "Uncollected yarrow pickup does not poll _process for its label")
				# Walking straight at the plant with the reticle on it: the
				# label must appear the frame the player crosses 10 m from
				# the node origin (collider front hits sooner than 10 m).
				var p1_cam: Camera3D = p1.get("_camera")
				var p1_head: Node3D = p1.get("_head")
				var walk_dists: Array = [10.5, 9.5, 5.0, 10.5]
				var walk_expect: Array = [false, true, true, false]
				for wi in range(walk_dists.size()):
					var wd: float = float(walk_dists[wi])
					p1.global_position = Vector3(gp.global_position.x + wd, gp.global_position.y, gp.global_position.z)
					var to_col: Vector3 = (gp.global_position + Vector3(0.0, 0.65, 0.0)) - p1_cam.global_position
					p1.rotation.y = atan2(-to_col.x, -to_col.z)
					var pitch_val: float = asin(clampf(to_col.y / to_col.length(), -1.0, 1.0))
					if p1_head != null:
						p1_head.rotation.x = pitch_val
					p1.set("_pitch", pitch_val)
					p1_cam.get_global_transform()
					await get_tree().physics_frame
					p1.call("_update_resource_aim")
					var want_aimed: bool = bool(walk_expect[wi])
					_assert_true((p1.get("aimed_resource") == gp) == want_aimed and gp._label.visible == want_aimed, "Walk-in step %.1f m: aimed/label=%s (expect %s)" % [wd, str(p1.get("aimed_resource") == gp), str(want_aimed)])
				p1.set("aimed_resource", null)
				p1.global_position = yarrow_home
			tested_yarrow = true
		if tested_stick and tested_stone and tested_yarrow:
			break
	_assert_true(tested_stick and tested_stone and tested_yarrow, "Stick, stone, and yarrow ground pickups exist in world")

	var bush_node: Node = null
	for node_uid in world.resource_nodes:
		var rn: Node = world.resource_nodes[node_uid]
		if rn.resource_type == "bush":
			bush_node = rn
			break
	_assert_true(bush_node != null, "World spawns harvestable bush resource nodes")
	if bush_node != null:
		var bush_hit: Dictionary = bush_node.apply_harvest(15)
		_assert_eq(String(bush_hit.get("resource", "")), "wood", "Bush resource node yields wood on axe harvest")
		if p1 != null:
			var bush_home: Vector3 = p1.global_position
			p1.global_position = bush_node.global_position + Vector3(3.0, 0.0, 0.0)
			p1.set("aimed_resource", null)
			_assert_true(not bush_node._is_label_wanted(), "Resource node label hidden within 10 m when reticle is off it")
			p1.set("aimed_resource", bush_node)
			_assert_true(bush_node._is_label_wanted(), "Resource node label shows within 10 m with reticle on it")
			p1.global_position = bush_node.global_position + Vector3(30.0, 0.0, 0.0)
			_assert_true(not bush_node._is_label_wanted(), "Resource node label hidden beyond 10 m even with reticle on it")
			p1.set("aimed_resource", null)
			p1.global_position = bush_home
			_assert_true(not bush_node.is_processing(), "Non-depleted resource node does not poll _process for its label")

	# Bronze pickaxe carries the old Ore Prospecting +1 bonus intrinsically:
	# one bronze hit yields 4 + 1 = 5 stone; one stone-pickaxe hit yields 2.
	var stone_node_t: Node = null
	for sn_uid in world.resource_nodes:
		var sn_cand: Node = world.resource_nodes[sn_uid]
		if String(sn_cand.resource_type) == "stone":
			stone_node_t = sn_cand
			break
	_assert_true(stone_node_t != null, "World spawns stone resource nodes for bronze bonus test")
	if stone_node_t != null and p1 != null:
		var sn_pos: Vector3 = stone_node_t.global_position
		p1.global_position = Vector3(sn_pos.x + 2.0, world.get_terrain_height(sn_pos.x + 2.0, sn_pos.z), sn_pos.z)
		p1.rotation.y = PI / 2.0
		var sn_head: Node3D = p1.get("_head")
		if sn_head != null:
			sn_head.rotation.x = -0.37
		p1.set("_pitch", -0.37)
		await get_tree().physics_frame
		var sn_cam: Camera3D = p1.get("_camera")
		# Server-authoritative ownership: with no pickaxe owned, forged
		# bronze/stone pickaxe strings must deal no damage and grant
		# nothing. Ownership is then granted server-side (bag + derived
		# gear recompute) before each successful harvesting case.
		_assert_eq(String(p1.get("pick_tier_id")), "", "Mining ownership test starts with no pickaxe owned")
		var stone_inv0: int = int(p1.inventory.get("stone", 0))
		var stone_xp0: int = int(p1.get("total_xp"))
		var stone_hp0: int = int(stone_node_t.get("hp"))
		for bad_pick: String in ["bronze_pickaxe", "stone_pickaxe"]:
			world.call("server_handle_melee", p1, sn_cam.global_position, -sn_cam.global_transform.basis.z, bad_pick)
			_assert_eq(int(p1.inventory.get("stone", 0)), stone_inv0, "Unowned %s on stone grants no stone" % bad_pick)
			_assert_eq(int(p1.get("total_xp")), stone_xp0, "Unowned %s on stone grants no XP" % bad_pick)
			_assert_eq(int(stone_node_t.get("hp")), stone_hp0, "Unowned %s on stone deals no damage" % bad_pick)
			_assert_true(not bool(stone_node_t.get("depleted")), "Unowned %s on stone does not deplete it" % bad_pick)
		p1.bag_items.append("stone_pickaxe")
		p1.call("_recompute_derived_gear_from_state")
		_assert_eq(String(p1.get("pick_tier_id")), "stone_pickaxe", "Server gear state now owns a stone pickaxe")
		var stone_before2: int = int(p1.inventory.get("stone", 0))
		world.call("server_handle_melee", p1, sn_cam.global_position, -sn_cam.global_transform.basis.z, "stone_pickaxe")
		_assert_eq(int(p1.inventory.get("stone", 0)) - stone_before2, 2, "Owned stone pickaxe hit yields 2 with no bonus")
		# Forged bronze pickaxe while owning only stone: no upgraded benefit.
		var stone_inv1: int = int(p1.inventory.get("stone", 0))
		var stone_xp1: int = int(p1.get("total_xp"))
		var stone_hp1: int = int(stone_node_t.get("hp"))
		world.call("server_handle_melee", p1, sn_cam.global_position, -sn_cam.global_transform.basis.z, "bronze_pickaxe")
		_assert_eq(int(p1.inventory.get("stone", 0)), stone_inv1, "Unowned bronze pickaxe on stone grants no upgraded stone")
		_assert_eq(int(p1.get("total_xp")), stone_xp1, "Unowned bronze pickaxe on stone grants no XP")
		_assert_eq(int(stone_node_t.get("hp")), stone_hp1, "Unowned bronze pickaxe on stone deals no damage")
		p1.bag_items.append("bronze_pickaxe")
		p1.call("_recompute_derived_gear_from_state")
		_assert_eq(String(p1.get("pick_tier_id")), "bronze_pickaxe", "Server gear state now owns a bronze pickaxe")
		var stone_before: int = int(p1.inventory.get("stone", 0))
		world.call("server_handle_melee", p1, sn_cam.global_position, -sn_cam.global_transform.basis.z, "bronze_pickaxe")
		_assert_eq(int(p1.inventory.get("stone", 0)) - stone_before, 5, "Owned bronze pickaxe hit yields 4 + 1 built-in prospecting bonus")
		# Same bronze bonus on copper and tin through the World path.
		# (Iron has its own bronze-age gate block below.)
		for mineral_type: String in ["copper", "tin"]:
			var m_node: Node = null
			for mn_uid in world.resource_nodes:
				var mn_cand: Node = world.resource_nodes[mn_uid]
				if String(mn_cand.resource_type) == mineral_type:
					m_node = mn_cand
					break
			_assert_true(m_node != null, "World spawns %s nodes for bronze bonus test" % mineral_type)
			if m_node != null:
				var mn_pos: Vector3 = m_node.global_position
				p1.global_position = Vector3(mn_pos.x + 2.0, world.get_terrain_height(mn_pos.x + 2.0, mn_pos.z), mn_pos.z)
				p1.rotation.y = PI / 2.0
				var mn_head: Node3D = p1.get("_head")
				if mn_head != null:
					mn_head.rotation.x = -0.30
				p1.set("_pitch", -0.30)
				await get_tree().physics_frame
				var mn_cam: Camera3D = p1.get("_camera")
				# Drop bronze ownership server-side first: a forged bronze
				# pickaxe while owning only stone must grant nothing on
				# this mineral. Re-grant it before the successful case.
				p1.bag_items.erase("bronze_pickaxe")
				p1.call("_recompute_derived_gear_from_state")
				_assert_eq(String(p1.get("pick_tier_id")), "stone_pickaxe", "%s gate starts owning only a stone pickaxe" % mineral_type)
				var mn_before: int = int(p1.inventory.get(mineral_type, 0))
				var mn_xp0: int = int(p1.get("total_xp"))
				var mn_hp0: int = int(m_node.get("hp"))
				world.call("server_handle_melee", p1, mn_cam.global_position, -mn_cam.global_transform.basis.z, "bronze_pickaxe")
				_assert_eq(int(p1.inventory.get(mineral_type, 0)), mn_before, "Unowned bronze pickaxe on %s grants no upgraded ore" % mineral_type)
				_assert_eq(int(p1.get("total_xp")), mn_xp0, "Unowned bronze pickaxe on %s grants no XP" % mineral_type)
				_assert_eq(int(m_node.get("hp")), mn_hp0, "Unowned bronze pickaxe on %s deals no damage" % mineral_type)
				_assert_true(not bool(m_node.get("depleted")), "Unowned bronze pickaxe on %s does not deplete it" % mineral_type)
				p1.bag_items.append("bronze_pickaxe")
				p1.call("_recompute_derived_gear_from_state")
				_assert_eq(String(p1.get("pick_tier_id")), "bronze_pickaxe", "Server gear state owns bronze pickaxe for %s case" % mineral_type)
				world.call("server_handle_melee", p1, mn_cam.global_position, -mn_cam.global_transform.basis.z, "bronze_pickaxe")
				_assert_eq(int(p1.inventory.get(mineral_type, 0)) - mn_before, 5, "Owned bronze pickaxe hit yields 4 + 1 bonus on %s" % mineral_type)
				m_node.call("set_depleted_state", false, int(m_node.get("max_hp")))
				var mn_before2: int = int(p1.inventory.get(mineral_type, 0))
				world.call("server_handle_melee", p1, mn_cam.global_position, -mn_cam.global_transform.basis.z, "stone_pickaxe")
				_assert_eq(int(p1.inventory.get(mineral_type, 0)) - mn_before2, 2, "Stone pickaxe hit yields 2 with no bonus on %s" % mineral_type)
		# Iron gate through the authoritative World path: the stone
		# pickaxe, axes, hands, and a bronze pickaxe the server does not
		# see in the attacker's gear must deal no damage, grant no iron
		# or XP, and not deplete the node. A genuinely owned bronze
		# pickaxe then mines it for 4 + 1 = 5.
		var iron_node: Node = null
		for iron_uid in world.resource_nodes:
			var iron_cand: Node = world.resource_nodes[iron_uid]
			if String(iron_cand.resource_type) == "iron":
				iron_node = iron_cand
				break
		_assert_true(iron_node != null, "World spawns iron nodes for bronze-age gate test")
		if iron_node != null:
			p1.bag_items.erase("bronze_pickaxe")
			p1.call("_recompute_derived_gear_from_state")
			_assert_true(String(p1.get("pick_tier_id")) != "bronze_pickaxe", "Iron gate test starts without an owned bronze pickaxe")
			iron_node.call("set_depleted_state", false, int(iron_node.get("max_hp")))
			var iron_pos: Vector3 = iron_node.global_position
			p1.global_position = Vector3(iron_pos.x + 2.0, world.get_terrain_height(iron_pos.x + 2.0, iron_pos.z), iron_pos.z)
			p1.rotation.y = PI / 2.0
			var iron_head: Node3D = p1.get("_head")
			if iron_head != null:
				iron_head.rotation.x = -0.30
			p1.set("_pitch", -0.30)
			await get_tree().physics_frame
			var iron_cam: Camera3D = p1.get("_camera")
			var iron_hp_before: int = int(iron_node.get("hp"))
			var iron_xp_before: int = int(p1.get("total_xp"))
			var iron_inv_before: int = int(p1.inventory.get("iron", 0))
			for bad_weapon: String in ["stone_pickaxe", "stone_axe", "bronze_axe", "hands", "bronze_pickaxe"]:
				world.call("server_handle_melee", p1, iron_cam.global_position, -iron_cam.global_transform.basis.z, bad_weapon)
				_assert_eq(int(p1.inventory.get("iron", 0)), iron_inv_before, "%s on iron grants no iron" % bad_weapon)
				_assert_eq(int(p1.get("total_xp")), iron_xp_before, "%s on iron grants no XP" % bad_weapon)
				_assert_eq(int(iron_node.get("hp")), iron_hp_before, "%s on iron deals no node damage" % bad_weapon)
				_assert_true(not bool(iron_node.get("depleted")), "%s on iron does not deplete the node" % bad_weapon)
			p1.bag_items.append("bronze_pickaxe")
			p1.call("_recompute_derived_gear_from_state")
			_assert_eq(String(p1.get("pick_tier_id")), "bronze_pickaxe", "Server gear state now owns a bronze pickaxe")
			world.call("server_handle_melee", p1, iron_cam.global_position, -iron_cam.global_transform.basis.z, "bronze_pickaxe")
			_assert_eq(int(p1.inventory.get("iron", 0)) - iron_inv_before, 5, "Owned bronze pickaxe mines iron for 4 + 1 bonus through World path")
			_assert_true(int(iron_node.get("hp")) < iron_hp_before and not bool(iron_node.get("depleted")), "Owned bronze pickaxe damages iron node without depleting it in one hit")
		# Swimming: deep main-river water floats the player off the bed,
		# shallow island water exits swim, respawn teleport clears it.
		var swim_wy: float = TerrainMath.get_water_level(46.0, 190.0)
		p1.global_position = Vector3(46.0, swim_wy + 0.4, 190.0)
		p1.velocity = Vector3.ZERO
		for _swim_i in range(100):
			await get_tree().physics_frame
		_assert_true(bool(p1.get("is_swimming")), "Player enters swim state in deep river water")
		_assert_true(absf(p1.global_position.y - (swim_wy - 1.33)) < 0.45, "Swimming player floats at surface height (y=%.2f wy=%.2f)" % [p1.global_position.y, swim_wy])
		_assert_true(not p1.is_on_floor(), "Swimming player is not floor-snapped to the riverbed")
		p1.global_position = Vector3(0.0, world.get_terrain_height(0.0, 60.0) + 0.4, 60.0)
		p1.velocity = Vector3.ZERO
		for _swim_j in range(30):
			await get_tree().physics_frame
		_assert_true(not bool(p1.get("is_swimming")), "Player exits swim state in shallow island water")
		p1.global_position = Vector3(46.0, swim_wy + 0.4, 190.0)
		p1.velocity = Vector3.ZERO
		for _swim_k in range(100):
			await get_tree().physics_frame
		p1.call("apply_respawn_teleport", Vector3(0.0, world.get_terrain_height(0.0, 60.0) + 1.0, 60.0))
		_assert_true(not bool(p1.get("is_swimming")), "Respawn teleport clears swim state")
		# Bridge regression: deep water under a deck must not trigger swim
		# while walking on the deck, but swimming under the bridge works.
		var ring_wy: float = TerrainMath.get_water_level(-48.0, 60.0)
		p1.global_position = Vector3(-48.0, ring_wy + 6.0, 60.0)
		p1.velocity = Vector3.ZERO
		for _bridge_i in range(60):
			await get_tree().physics_frame
		_assert_true(not bool(p1.get("is_swimming")), "Walking on a bridge over deep water does not trigger swim")
		_assert_true(p1.is_on_floor(), "Player lands and stands on the bridge deck")
		p1.global_position = Vector3(-48.0, ring_wy + 0.4, 60.0)
		p1.velocity = Vector3.ZERO
		for _bridge_j in range(70):
			await get_tree().physics_frame
		_assert_true(bool(p1.get("is_swimming")), "Swimming under a bridge still enters swim state")
		var w_mat_check: ShaderMaterial = world.get("_water_mat")
		if w_mat_check != null:
			await get_tree().process_frame
			var swim_rp: Vector3 = w_mat_check.get_shader_parameter("player_pos")
			_assert_true(swim_rp.y > -5000.0 and swim_rp.distance_to(p1.global_position) < 0.5, "Ripple uniform tracks local swimmer while swimming")
		p1.call("apply_respawn_teleport", Vector3(0.0, world.get_terrain_height(0.0, 60.0) + 1.0, 60.0))
		if w_mat_check != null:
			await get_tree().process_frame
			var dry_rp: Vector3 = w_mat_check.get_shader_parameter("player_pos")
			_assert_true(dry_rp.x < -5000.0 and dry_rp.y < -5000.0, "Ripple uniform uses off-map sentinel on dry land")
		var orig_tod_override: bool = bool(world.get("_time_of_day_override"))
		var orig_cam: Camera3D = get_viewport().get_camera_3d()
		var test_env: Environment = world.get("_world_env_res")
		var temp_cam := Camera3D.new()
		world.add_child(temp_cam)
		temp_cam.make_current()
		world.set("_time_of_day_override", true)
		temp_cam.global_position = Vector3(46.0, swim_wy - 1.2, 190.0)
		world.call("_update_underwater_fog")
		_assert_true(test_env.fog_depth_end <= 8.0 and test_env.fog_sky_affect >= 0.9, "Underwater fog activates with sky attenuation even when time-of-day is frozen")
		temp_cam.global_position = Vector3(46.0, swim_wy + 2.0, 190.0)
		world.call("_update_underwater_fog")
		_assert_true(test_env.fog_depth_end >= 1000.0 and test_env.fog_sky_affect <= 0.15, "Surfacing restores distance fog and sky visibility")
		world.set("_time_of_day_override", orig_tod_override)
		if orig_cam != null and is_instance_valid(orig_cam):
			orig_cam.make_current()
		temp_cam.queue_free()
		var earned_before_death: int = int(p1.get("_tp_earned_total"))
		var tp_before_death: int = p1.tech_points
		world.call("_respawn_player", p1)
		_assert_eq(int(p1.get("_tp_earned_total")), earned_before_death, "Death respawn preserves lifetime TP earned")
		_assert_eq(p1.tech_points, tp_before_death, "Death respawn preserves spendable TP")

	# Randomized mineral deposits: per-round quotas, sparse (1) and large
	# (4-5) deposits, every planned node spawned mineable and dry, centres
	# spread at least 52 m apart, and seed-deterministic planning.
	var dep_by_type: Dictionary = {}
	var dep_sizes_seen: Dictionary = {}
	var dep_nodes_total: int = 0
	var dep_submerged: int = 0
	var dep_wrong_type: int = 0
	for dep in world.mineral_deposits:
		var dtype: String = String(dep.get("type", ""))
		dep_by_type[dtype] = int(dep_by_type.get(dtype, 0)) + 1
		var dsize: int = int(dep.get("size", 0))
		dep_sizes_seen[dsize] = true
		var duids: Array = dep.get("uids", [])
		_assert_eq(duids.size(), dsize, "Deposit of %d %s nodes spawns exactly that many mineable nodes" % [dsize, dtype])
		dep_nodes_total += duids.size()
		for duid in duids:
			var drn: Node = world.resource_nodes.get(String(duid), null)
			if drn == null or String(drn.resource_type) != dtype:
				dep_wrong_type += 1
			if drn != null:
				var dp: Vector3 = drn.position
				if dp.y < TerrainMath.get_water_level(dp.x, dp.z) + 0.9:
					dep_submerged += 1
	_assert_eq(int(dep_by_type.get("stone", 0)), 24, "Round plans 24 randomized stone deposits")
	_assert_eq(int(dep_by_type.get("copper", 0)), 12, "Round plans 12 randomized copper deposits")
	_assert_eq(int(dep_by_type.get("tin", 0)), 8, "Round plans 8 randomized tin deposits")
	_assert_eq(int(dep_by_type.get("iron", 0)), 6, "Round plans 6 randomized iron deposits")
	_assert_eq(int(dep_by_type.get("bush", 0)), 14, "Round plans 14 randomized bush deposits")
	_assert_true(dep_nodes_total >= 80, "Randomized deposits spawn >= 80 field nodes in a round (actual=%d)" % dep_nodes_total)
	_assert_eq(dep_wrong_type, 0, "Every deposit node is a mineable node of the deposit type")
	_assert_eq(dep_submerged, 0, "Zero deposit nodes spawn submerged in river water")
	_assert_true(bool(dep_sizes_seen.get(1, false)), "At least one sparse single-node deposit exists")
	_assert_true(bool(dep_sizes_seen.get(4, false)) or bool(dep_sizes_seen.get(5, false)), "At least one large 4-5 node deposit exists")
	var dep_min_center_dist: float = 99999.0
	for i in range(world.mineral_deposits.size()):
		for j in range(i + 1, world.mineral_deposits.size()):
			var ci: Vector2 = world.mineral_deposits[i]["center2d"]
			var cj: Vector2 = world.mineral_deposits[j]["center2d"]
			dep_min_center_dist = minf(dep_min_center_dist, ci.distance_to(cj))
	_assert_true(dep_min_center_dist >= 52.0, "Deposit centres stay >= 52 m apart (actual min=%.1f m)" % dep_min_center_dist)
	_check_deposit_seeds(world)
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 424242
	var plan_a: Array = world._plan_mineral_deposits(rng_a)
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 424242
	var plan_b: Array = world._plan_mineral_deposits(rng_b)
	_assert_eq(str(plan_a), str(plan_b), "Same world seed replans identical deposits on every peer")
	var rng_c := RandomNumberGenerator.new()
	rng_c.seed = 777001
	var plan_c: Array = world._plan_mineral_deposits(rng_c)
	_assert_true(str(plan_a) != str(plan_c), "Different world seed replans different deposits next round")

	# Forest outcrops: every former decorative outcrop is now a mineable
	# stone node, and no decorative Layer5_Outcrops MultiMesh remains.
	var outcrop_nodes: int = 0
	var outcrop_no_collider: int = 0
	var outcrop_sample: Node = null
	for oc_uid in world.resource_nodes:
		var oc_rn: Node = world.resource_nodes[oc_uid]
		if String(oc_rn.resource_type) == "stone" and String(oc_rn.tree_variant) == "outcrop":
			outcrop_nodes += 1
			if oc_rn._collider == null or oc_rn._collider.shape == null:
				outcrop_no_collider += 1
			if outcrop_sample == null:
				outcrop_sample = oc_rn
	_assert_true(outcrop_nodes > 0, "Forest outcrops spawn as mineable stone nodes (actual=%d)" % outcrop_nodes)
	_assert_eq(outcrop_nodes, world.forest_ecosystem.layer5_outcrops.size(), "Every generated forest outcrop became a mineable stone node")
	_assert_eq(outcrop_no_collider, 0, "Every converted outcrop has a collision shape")
	_assert_true(world.find_child("Layer5_Outcrops", true, false) == null, "No decorative Layer5_Outcrops MultiMesh remains in world")
	if outcrop_sample != null:
		var oc_hit: Dictionary = outcrop_sample.apply_harvest(2)
		_assert_eq(String(oc_hit.get("resource", "")), "stone", "Converted outcrop harvests as stone")
		_assert_true(int(oc_hit.get("amount", 0)) > 0, "Converted outcrop yields stone on pickaxe harvest")

	if p1 != null:
		await _test_fiber_harvest(world, p1)
	world.queue_free()
	await get_tree().process_frame
	NetworkManager.leave_game()


func _test_fiber_harvest(world: World, player: Player) -> void:
	var harvest_pos := Vector3(0.0, 120.0, 0.0)
	var strike_origin := harvest_pos + Vector3(0.0, 0.5, 1.5)
	player.global_position = strike_origin - Vector3(0.0, 1.5, 0.0)
	player.inventory["wood"] = 2
	player.inventory["stone"] = 2
	player.equipment["weapon"] = ""
	player.bag_items.assign(["stone_axe", "bronze_axe"])
	player._recompute_derived_gear_from_state()
	_assert_eq(int(player.inventory.get("plant_fiber", -1)), 0, "Plant Fiber starts at zero")

	for plant_type: String in ["tall_grass", "reed"]:
		var visual := MultiMesh.new()
		visual.transform_format = MultiMesh.TRANSFORM_3D
		visual.mesh = BoxMesh.new()
		visual.instance_count = 1
		var visible_transform := Transform3D(Basis.IDENTITY, harvest_pos)
		visual.set_instance_transform(0, visible_transform)
		var plant := ResourceNode.new()
		plant.setup_multimesh_fiber("test_fiber_" + plant_type, plant_type, harvest_pos, 0.0, [[visual, 0, visible_transform]], 0.45, 1.0)
		world.add_child(plant)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var fiber_before := int(player.inventory["plant_fiber"])
		var rejected: Array[String] = ["hands", "bronze_pickaxe", "spear"]
		if not player.sickle_owned:
			rejected.append("stone_sickle")
		for tool: String in rejected:
			world.server_handle_melee(player, strike_origin, Vector3.FORWARD, tool)
			_assert_eq(plant.hp, plant.max_hp, "%s leaves %s intact" % [tool, plant_type])
			_assert_eq(int(player.inventory["plant_fiber"]), fiber_before, "%s gains no Fiber" % tool)

		if not player.sickle_owned:
			player.request_craft_item("stone_sickle")
			_assert_true(player.sickle_owned, "Crafting Stone Sickle grants ownership")
			_assert_eq(player.active_slot, Player.SICKLE_SLOT, "Crafted sickle selects hotbar slot 7")
			_assert_true(player._vm_sickle.visible and player._vm_sickle.get_child_count() > 0, "Crafted sickle shows its first-person model")
			_assert_eq(int(player.inventory["wood"]) + int(player.inventory["stone"]), 0, "Sickle recipe consumes two wood and two stone")

		for tool: String in ["stone_axe", "bronze_axe", "stone_sickle"]:
			var expected_yield: int = {"stone_axe": 1, "bronze_axe": 2, "stone_sickle": 3}[tool]
			player.request_select_hotbar_weapon(tool)
			fiber_before = int(player.inventory["plant_fiber"])
			world.server_handle_melee(player, strike_origin, Vector3.FORWARD, tool)
			_assert_eq(int(player.inventory["plant_fiber"]) - fiber_before, expected_yield, "%s cuts %s for %d Fiber" % [tool, plant_type, expected_yield])
			_assert_true(plant.depleted and plant._collider.disabled and plant._mm_hidden, "Cut %s is depleted, hidden, and has no collider" % plant_type)
			if DisplayServer.get_name() != "headless":
				_assert_true(visual.get_instance_transform(0).origin.y < -900.0, "Cut %s hides its clump on the GPU" % plant_type)
			_assert_eq(int(plant.apply_harvest(20).amount), 0, "Cut clump gives no repeat payout")
			plant.respawn_node()
			_assert_true(not plant.depleted and not plant._collider.disabled and not plant._mm_hidden, "Respawn restores %s" % plant_type)
			if DisplayServer.get_name() != "headless":
				_assert_true(visual.get_instance_transform(0).is_equal_approx(visible_transform), "Respawn restores %s GPU transform" % plant_type)
			await get_tree().physics_frame
		plant.queue_free()
		await get_tree().process_frame

	# Exercise real map instances and their registered sync IDs as well as isolated fixtures.
	for kind: String in ["reed","tall_grass"]:
		var target: ResourceNode
		for node: ResourceNode in world.resource_nodes.values():
			if node.resource_type == kind:
				target = node
				break
		_assert_true(target != null, "World generated " + kind)
		if target == null:
			continue
		var eye := target.global_position + Vector3.UP * 1.9
		player.global_position = target.global_position + Vector3.RIGHT * 8.0
		world.server_handle_melee(player, eye, Vector3.DOWN, "stone_sickle")
		_assert_true(not target.depleted, "Reject remote strike on " + kind)
		player.global_position = target.global_position
		var before := int(player.inventory["plant_fiber"])
		world.server_handle_melee(player, eye, Vector3.DOWN, "stone_sickle")
		_assert_true(target.depleted and target._mm_hidden and int(player.inventory["plant_fiber"]) == before + 3, "Cut generated " + kind)
		world.sync_resource_node(target.node_uid, false, target.max_hp)
		_assert_true(not target.depleted and not target._mm_hidden, "Restore registered " + kind)


func _test_wildlife_and_forest() -> void:
	var solo_err: int = NetworkManager.start_solo_test("HunterTest", GameConfig.TEAM_RED, {}, false)
	_assert_eq(solo_err, OK, "Solo Test Mode starts cleanly for wildlife & forest test")
	var world_scene: PackedScene = load("res://scenes/world.tscn")
	var world: Node = world_scene.instantiate()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. Zero static hide caches; dense multi-species forest with clear 14m build perimeters
	var hide_node_count: int = 0
	var tree_count: int = 0
	var variants_seen: Dictionary = {}
	var trees_in_perimeter: int = 0
	for uid in world.resource_nodes:
		var rn: Node = world.resource_nodes[uid]
		if rn.resource_type == "hide":
			hide_node_count += 1
		elif rn.resource_type == "wood":
			tree_count += 1
			variants_seen[String(rn.tree_variant)] = true
			for nid in world.territory_nodes:
				var tn: Node = world.territory_nodes[nid]
				var d: float = Vector2(rn.global_position.x - tn.global_position.x, rn.global_position.z - tn.global_position.z).length()
				if d <= GameConfig.NODE_PERIMETER_RADIUS:
					trees_in_perimeter += 1

	_assert_eq(hide_node_count, 0, "Zero static hide cache ResourceNodes exist in world")
	_assert_true(tree_count >= 5000, "Appalachian forest spawns >= 5000 harvestable wood trees (actual=%d)" % tree_count)
	for expected_var: String in ["oak", "maple", "beech", "birch", "hemlock", "dead", "leaning"]:
		_assert_true(variants_seen.has(expected_var), "Forest includes Appalachian species/form: " + expected_var)

	# Verify tree_catalog.json dimensions & Impostor_LOD3 presence
	var cat: Dictionary = ForestEcosystem.load_catalog()
	_assert_true(cat.size() >= 22, "tree_catalog.json catalogs >= 22 Appalachian tree scenes (actual=%d)" % cat.size())
	var upper_ok: bool = true
	for k: Variant in cat.keys():
		var info: Dictionary = cat[k]
		if int(info.get("layer", 0)) == 1:
			var h_m: float = float(info.get("height", 0.0))
			var cw_m: float = float(info.get("crown_width", 0.0))
			if h_m < 20.0 or h_m > 30.0 or cw_m < 6.5 or not bool(info.get("has_impostor", false)):
				upper_ok = false
				printerr("Bad upper canopy spec for %s: h=%.2f cw=%.2f imp=%s" % [str(k), h_m, cw_m, str(info.get("has_impostor", false))])
	_assert_true(upper_ok, "All Layer 1 upper canopy trees are 20-30m tall, >=6.5m wide, and have Impostor_LOD3")

	# Verify all 26 Cosmo tree scenes load with LODs & impostors
	for k: Variant in cat.keys():
		var info: Dictionary = cat[k]
		var sc_path: String = String(info.get("path", ""))
		var exists_sc: bool = ResourceLoader.exists(sc_path)
		_assert_true(exists_sc, "Cosmo tree scene exists: " + sc_path)
		if exists_sc and bool(info.get("has_impostor", false)):
			var packed_sc := load(sc_path) as PackedScene
			var inst_sc: Node = packed_sc.instantiate() if packed_sc else null
			var lod_cnt: int = _count_meshes(inst_sc)
			_assert_true(lod_cnt >= 4 and inst_sc.find_child("Impostor_LOD3", true, false) != null, "Canopy tree has >=4 LOD/impostor meshes: " + sc_path)
			if inst_sc:
				inst_sc.queue_free()

	# Verify zero melded trees regression (every MultiMesh wood node has _mesh_holder == null & _label == null)
	var melded_count: int = 0
	var sample_mm_tree: ResourceNode = null
	for uid in world.resource_nodes:
		var rn_m: ResourceNode = world.resource_nodes[uid]
		if rn_m.resource_type == "wood" and rn_m.use_shared_multimesh:
			if sample_mm_tree == null:
				sample_mm_tree = rn_m
			if rn_m._mesh_holder != null or rn_m._label != null:
				melded_count += 1
	_assert_eq(melded_count, 0, "Zero melded trees: all MultiMesh ResourceNodes have null _mesh_holder and _label")

	# Verify ForestEcosystem canopy-first quantitative metrics & all 5 vertical layers
	var eco: ForestEcosystem = world.forest_ecosystem
	_assert_true(eco != null, "World exposes ForestEcosystem instance")
	if eco != null:
		_assert_true(eco.interior_trees_per_ha >= 400.0 and eco.interior_trees_per_ha <= 700.0, "Dense forest stand density in 400-700 trees/ha (actual=%.0f)" % eco.interior_trees_per_ha)
		_assert_true(eco.interior_mean_canopy >= 0.85 and eco.interior_mean_canopy <= 0.96, "Dense forest interior canopy coverage in 85-96%% (actual=%.1f%%)" % (eco.interior_mean_canopy * 100.0))
		_assert_true(eco.layer1_trees.size() > 1000 and eco.layer2_trees.size() > 1000 and eco.layer3_saplings.size() > 500 and eco.layer4_shrubs.size() > 1000 and eco.layer5_logs.size() > 100, "All 5 ecological vertical layers populated (L1=%d L2=%d L3=%d L4=%d logs=%d)" % [eco.layer1_trees.size(), eco.layer2_trees.size(), eco.layer3_saplings.size(), eco.layer4_shrubs.size(), eco.layer5_logs.size()])
		var w_open: Dictionary = eco.get_ground_cover_weights(-425.0, 50.0)
		var w_deep: Dictionary = eco.get_ground_cover_weights(160.0, -220.0)
		_assert_true(float(w_deep["meadow_grass"]) < float(w_open["meadow_grass"]) * 0.35, "Canopy coverage suppresses meadow grass inside deep forest (deep=%.2f vs open=%.2f)" % [float(w_deep["meadow_grass"]), float(w_open["meadow_grass"])])
		_assert_true(float(w_deep["wildflower"]) < float(w_open["wildflower"]) * 0.25, "Canopy coverage suppresses wildflowers inside deep forest (deep=%.2f vs open=%.2f)" % [float(w_deep["wildflower"]), float(w_open["wildflower"])])
		_assert_true(float(w_deep["fern"]) > float(w_open["fern"]) * 3.0, "Shade/canopy boosts woodland ferns inside forest (deep=%.2f vs open=%.2f)" % [float(w_deep["fern"]), float(w_open["fern"])])

	# Layer5_Outcrops is intentionally absent: outcrops now spawn as
	# mineable stone ResourceNodes (asserted in the survival test above),
	# not as a decorative MultiMesh group.
	for grp_name: String in ["Layer4_Shrubs", "Layer5_Logs", "Layer5_Branches", "Layer5_Rocks", "Layer5_Mushrooms"]:
		_assert_true(world.find_child(grp_name, true, false) != null, "Forest floor/understory group spawned: " + grp_name)
	_assert_true(world.find_child("Layer5_Outcrops", true, false) == null, "Decorative Layer5_Outcrops group replaced by mineable stone nodes")

	# Verify chopping a MultiMesh-backed tree gives wood, hides its MultiMesh instances, and respawns cleanly
	_assert_true(sample_mm_tree != null, "At least one MultiMesh-backed harvestable tree exists")
	if sample_mm_tree != null:
		var chop_res: Dictionary = sample_mm_tree.apply_harvest(60, 1)
		_assert_true(int(chop_res.get("amount", 0)) > 0 and String(chop_res.get("resource", "")) == "wood", "Chopping MultiMesh tree yields wood")
		_assert_true(sample_mm_tree.depleted, "MultiMesh tree marks depleted when HP hits 0")
		if sample_mm_tree._mm_entries.size() > 0:
			var e0: Array = sample_mm_tree._mm_entries[0]
			var mm0: MultiMesh = e0[0]
			var idx0: int = int(e0[1])
			_assert_true(sample_mm_tree._mm_hidden and sample_mm_tree._collider.disabled, "Depleted MultiMesh tree marks hidden and disables trunk collider")
			if DisplayServer.get_name() != "headless":
				var hidden_t: Transform3D = mm0.get_instance_transform(idx0)
				_assert_true(hidden_t.origin.y < -500.0 and hidden_t.basis.get_scale().length() < 0.01, "Depleted MultiMesh GPU transform hidden below world (origin=%s)" % str(hidden_t.origin))
			sample_mm_tree.respawn_node()
			_assert_true(not sample_mm_tree.depleted and not sample_mm_tree._mm_hidden and not sample_mm_tree._collider.disabled, "Respawned MultiMesh tree restores active state and trunk collider")
			if DisplayServer.get_name() != "headless":
				var restored_t: Transform3D = mm0.get_instance_transform(idx0)
				_assert_true(restored_t.basis.get_scale().length() > 0.5, "Respawned MultiMesh GPU transform restores full scale (scale=%.3f)" % restored_t.basis.get_scale().length())
	for mat_path: String in [
		"res://assets/models/cosmo_trees/bark_woodland.tres",
		"res://assets/models/cosmo_trees/bark_beech.tres",
		"res://assets/models/cosmo_trees/bark_birch.tres",
		"res://assets/models/cosmo_trees/bark_dead.tres",
		"res://assets/models/cosmo_trees/leaves_oak.tres",
		"res://assets/models/cosmo_trees/leaves_maple.tres",
		"res://assets/models/cosmo_trees/leaves_beech.tres",
		"res://assets/models/cosmo_trees/leaves_birch.tres",
		"res://assets/models/cosmo_trees/leaves_hemlock.tres",
	]:
		_assert_true(ResourceLoader.exists(mat_path) and load(mat_path) != null, "Cosmo asset exists and loads: " + mat_path)
	_assert_eq(trees_in_perimeter, 0, "No trees spawn inside any 14m territory node build perimeter")

	# 2. Wildlife species counts & behavior rules
	_assert_eq(world.animals.size(), 36, "World spawns exactly 36 animals")
	var species_counts: Dictionary = {"rabbit": 0, "deer": 0, "bear": 0}
	var sample_uid: Dictionary = {}
	for uid in world.animals:
		var an: Node = world.animals[uid]
		var sp: String = String(an.species)
		species_counts[sp] = int(species_counts.get(sp, 0)) + 1
		if not sample_uid.has(sp):
			sample_uid[sp] = String(uid)
		if sp == "bear":
			_assert_eq(String(an.behavior), "aggressive", "Bear behavior is aggressive")
			_assert_true(int(an.attack_damage) > 0, "Bear has positive attack_damage")
		else:
			_assert_eq(String(an.behavior), "flee", sp + " behavior is flee")
			_assert_eq(int(an.attack_damage), 0, sp + " has 0 attack_damage")

	_assert_eq(int(species_counts["rabbit"]), 16, "World spawns 16 rabbits")
	_assert_eq(int(species_counts["deer"]), 12, "World spawns 12 deer")
	_assert_eq(int(species_counts["bear"]), 8, "World spawns 8 bears")

	# 3. Hunting yields exact Hide per species
	var p1: Node = world.players.get(1, null)
	_assert_true(p1 != null, "Player 1 exists for hunting test")
	if p1 != null:
		p1.inventory["hide"] = 0
		var r_res: Dictionary = world.apply_damage_to_animal(String(sample_uid["rabbit"]), 999, 1)
		_assert_true(bool(r_res.get("killed", false)), "Rabbit dies from lethal hit")
		_assert_eq(int(p1.inventory["hide"]), 2, "Killing rabbit yields +2 Hide")

		var d_res: Dictionary = world.apply_damage_to_animal(String(sample_uid["deer"]), 999, 1)
		_assert_true(bool(d_res.get("killed", false)), "Deer dies from lethal hit")
		_assert_eq(int(p1.inventory["hide"]), 6, "Killing deer yields +4 Hide (total 6)")

		var b_res: Dictionary = world.apply_damage_to_animal(String(sample_uid["bear"]), 999, 1)
		_assert_true(bool(b_res.get("killed", false)), "Bear dies from lethal hit")
		_assert_eq(int(p1.inventory["hide"]), 13, "Killing bear yields +7 Hide (total 13)")

	world.queue_free()
	await get_tree().process_frame
	NetworkManager.leave_game()


func _check_footfalls(animal: Animal, running: bool) -> void:
	var gait := animal.species + (" run" if running else " walk")
	var min_height := INF
	var max_clearance := 0.0
	var min_bend := INF
	var max_bend := -INF
	var period := TAU if animal.species == "deer" else 1.0
	for step in 200:
		animal.set_animation_pose(period * step / 200.0, running)
		var lowest := INF
		for leg in animal._legs:
			var foot := leg.foot as MeshInstance3D
			var relative := animal.global_transform.affine_inverse() * foot.global_transform
			var bounds := relative * foot.get_aabb()
			lowest = minf(lowest, bounds.position.y)
		min_height = minf(min_height, lowest)
		max_clearance = maxf(max_clearance, lowest)
		min_bend = minf(min_bend, animal._legs[0].shin.rotation.x)
		max_bend = maxf(max_bend, animal._legs[0].shin.rotation.x)
	_assert_true(absf(min_height) < 0.001, gait + " touches ground without penetrating")
	_assert_true(max_bend - min_bend > 0.25, gait + " flexes the foreleg during recovery")
	if animal.species == "deer" and not running:
		_assert_true(max_clearance < 0.001, "Walking deer always has a supporting hoof")
	else:
		_assert_true(max_clearance > 0.04, gait + " has an airborne phase")

	# During stance, moving the animal forward must leave its planted foot in place.
	var deer := animal.species == "deer"
	var leg := animal._legs[0 if deer else 2]
	animal.set_animation_pose(PI * 0.5 if deer and not running else 0.0, running)
	var pos := animal.to_local(leg.foot.global_position)
	var speed := animal.run_speed if running else animal.walk_speed
	animal.update_procedural_animation(0.05 / speed, speed, running)
	var shift := animal.to_local(leg.foot.global_position) - pos
	_assert_true(shift.distance_to(Vector3.BACK * 0.05) < 0.001, gait + " compensates for 5 cm of travel")


func _test_animal_animations() -> void:
	# 1. Verify exported articulated joint hierarchies exist with exact names (no .001 suffixes)
	var deer_scene: PackedScene = load("res://assets/models/animal_deer.glb") as PackedScene
	var deer_inst: Node = deer_scene.instantiate() if deer_scene else null
	_assert_true(deer_inst != null, "animal_deer.glb instantiates for rig check")
	if deer_inst:
		for joint: String in ["deer_body", "deer_neck_head", "deer_tail", "deer_leg_fl", "deer_leg_fr", "deer_leg_bl", "deer_leg_br"]:
			_assert_true(deer_inst.find_child(joint, true, false) != null, "Deer rig contains joint: " + joint)
		deer_inst.queue_free()

	var rabbit_scene: PackedScene = load("res://assets/models/animal_rabbit.glb") as PackedScene
	var rabbit_inst: Node = rabbit_scene.instantiate() if rabbit_scene else null
	_assert_true(rabbit_inst != null, "animal_rabbit.glb instantiates for rig check")
	if rabbit_inst:
		for joint: String in ["rabbit_body", "rabbit_head", "rabbit_ear_l", "rabbit_ear_r", "rabbit_tail", "rabbit_hind_l", "rabbit_hind_r", "rabbit_front_l", "rabbit_front_r"]:
			_assert_true(rabbit_inst.find_child(joint, true, false) != null, "Rabbit rig contains joint: " + joint)
		rabbit_inst.queue_free()

	# 2. Live Animal pose tests (deer diagonal walk gait + rabbit hop arc)
	var solo_err: int = NetworkManager.start_solo_test("AnimTester", GameConfig.TEAM_BLUE, {}, false)
	_assert_eq(solo_err, OK, "Solo Test Mode starts cleanly for animation test")
	var world_scene: PackedScene = load("res://scenes/world.tscn")
	var world: Node = world_scene.instantiate()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	var deer: Animal = null
	var rabbit: Animal = null
	for uid in world.animals:
		var an: Animal = world.animals[uid]
		if an.species == "deer" and deer == null:
			deer = an
		elif an.species == "rabbit" and rabbit == null:
			rabbit = an

	_assert_true(deer != null and deer._rig_body != null, "Live deer has bound articulated rig")
	if deer and deer._rig_body:
		_check_footfalls(deer, false)
		_check_footfalls(deer, true)
		deer.set_animation_pose(PI * 0.5, false)
		_assert_true(deer._legs[0].upper.rotation.x > 0.35, "Deer walk swings front-left leg forward")
		var right := deer._legs[1]
		var extension := deer.to_local(right.foot.global_position) - deer.to_local(right.upper.global_position)
		_assert_true(extension.z > 0.30, "Deer walk swings front-right leg backward")
		_assert_true(deer._legs[3].upper.rotation.x > 0.30, "Deer walk moves back-right leg diagonally with front-left")
		for _i in range(45):
			deer.update_procedural_animation(0.05, 0.0, false)
		_assert_true(absf(deer._legs[0].upper.rotation.x) < 0.05, "Deer legs settle smoothly toward rest when idle")

	_assert_true(rabbit != null and rabbit._rig_body != null, "Live rabbit has bound articulated rig")
	if rabbit and rabbit._rig_body:
		_check_footfalls(rabbit, false)
		_check_footfalls(rabbit, true)
		rabbit.set_animation_pose(0.45, true)
		_assert_true(rabbit._rig_body.position.y > rabbit._body_rest_pos.y + 0.25, "Rabbit hop apex lifts body clearly airborne")
		_assert_true(absf(rabbit._legs[2].upper.rotation.x) > 0.20, "Rabbit hop swings hind legs dynamically")
		_assert_true(rabbit._rig_ear_l.rotation.x > 0.20, "Rabbit hop sweeps ears back midair")
		rabbit.set_animation_pose(0.10, false)
		_assert_true(rabbit._rig_body.position.y <= rabbit._body_rest_pos.y + 0.01, "Rabbit crouch keeps body grounded before takeoff")

	world.queue_free()
	await get_tree().process_frame
	NetworkManager.leave_game()


func _test_inventory_and_equipment() -> void:
	# 1. All 31 item icons + 7 empty slot icons exist and load as Texture2D
	for item_id: String in TechTree.ITEM_DATA:
		var path: String = str(TechTree.ITEM_DATA[item_id]["icon"])
		_assert_true(ResourceLoader.exists(path), "Item icon exists: " + item_id)
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			_assert_true(tex != null, "Item icon loads as Texture2D: " + item_id)
	for s_name: String in TechTree.EQUIP_SLOTS:
		var spath: String = "res://assets/icons/slot_%s.png" % s_name
		_assert_true(ResourceLoader.exists(spath), "Slot silhouette exists: " + s_name)

	# 2. Live Solo Test Mode crafting -> bag -> equip -> swap -> unequip -> armor sum
	var solo_err: int = NetworkManager.start_solo_test("GearTester", GameConfig.TEAM_BLUE, {}, false)
	_assert_eq(solo_err, OK, "Solo Test Mode starts cleanly for inventory test")
	var world_scene: PackedScene = load("res://scenes/world.tscn")
	var world: Node = world_scene.instantiate()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	var p1: Node = world.players.get(1, null)
	_assert_true(p1 != null, "Player 1 spawned for inventory test")
	if p1 != null:
		var test_techs: Array[String] = ["stone_tools", "wood_palisade", "spear", "hide_armor", "bronze_smelter", "bronze_tools", "bronze_armor"]
		p1.unlocked_techs = test_techs
		p1.inventory["wood"] = 40
		p1.inventory["stone"] = 40
		p1.inventory["hide"] = 40
		p1.inventory["bronze"] = 40

		# Craft full 5-piece hide armor + wood shield into bag
		for cid: String in ["hide_hood", "hide_tunic", "hide_leggings", "hide_boots", "hide_bracers", "wood_shield"]:
			p1.request_craft_item(cid)
			await get_tree().process_frame
		_assert_eq(p1.bag_items.size(), 6, "All 5 hide armor pieces + wood shield placed in bag")

		# Equip all 6 items into their matching slots
		for eq_pair: Array in [
			["hide_hood", "head"],
			["hide_tunic", "chest"],
			["hide_leggings", "legs"],
			["hide_boots", "feet"],
			["hide_bracers", "wrists"],
			["wood_shield", "off_hand"],
		]:
			var i_name: String = eq_pair[0]
			var s_target: String = eq_pair[1]
			var idx: int = p1.bag_items.find(i_name)
			_assert_true(idx >= 0, "Found crafted item in bag: " + i_name)
			p1.request_equip_bag_item(idx, s_target)
			await get_tree().process_frame
			_assert_eq(String(p1.equipment.get(s_target, "")), i_name, "Equipped %s into %s slot" % [i_name, s_target])

		_assert_eq(p1.bag_items.size(), 0, "Bag empty after equipping all 6 pieces")
		var dr_hide_shield: float = p1.get_total_armor_reduction()
		_assert_true(absf(dr_hide_shield - 0.26) < 0.001, "Total armor reduction = 26%% (20%% hide + 6%% wood shield, actual=%.3f)" % dr_hide_shield)

		# Craft bronze_helm & spear, test wrong-slot rejection, valid swap, and unequip
		p1.request_craft_item("bronze_helm")
		await get_tree().process_frame
		p1.request_craft_item("spear")
		await get_tree().process_frame
		_assert_eq(String(p1.equipment.get("weapon", "")), "spear", "First weapon auto-equips into weapon slot")

		var helm_idx: int = p1.bag_items.find("bronze_helm")
		_assert_true(helm_idx >= 0, "bronze_helm crafted into bag")
		p1.request_equip_bag_item(helm_idx, "feet")
		await get_tree().process_frame
		_assert_eq(String(p1.equipment.get("feet", "")), "hide_boots", "Rejects equipping head item into feet slot")

		p1.request_equip_bag_item(helm_idx, "head")
		await get_tree().process_frame
		_assert_eq(String(p1.equipment.get("head", "")), "bronze_helm", "Swapping bronze_helm into head succeeds")
		_assert_true(p1.bag_items.has("hide_hood"), "Swapped-out hide_hood returned safely to bag")
		var dr_swapped: float = p1.get_total_armor_reduction()
		_assert_true(absf(dr_swapped - 0.32) < 0.001, "Swapping hide_hood(3%%)->bronze_helm(9%%) raises DR to 32%% (actual=%.3f)" % dr_swapped)

		p1.request_unequip_slot("off_hand")
		await get_tree().process_frame
		_assert_eq(String(p1.equipment.get("off_hand", "")), "", "Unequipping off_hand clears slot")
		_assert_true(p1.bag_items.has("wood_shield"), "Unequipped wood_shield returned to bag")
		var dr_unequipped: float = p1.get_total_armor_reduction()
		_assert_true(absf(dr_unequipped - 0.26) < 0.001, "Unequipping wood_shield lowers DR to 26%% (actual=%.3f)" % dr_unequipped)

		# Verify HUD Tab Character & Inventory panel builds cleanly
		world.hud._inv_panel.visible = true
		world.hud._rebuild_inventory_panel()
		await get_tree().process_frame
		_assert_eq(world.hud._equip_slots.size(), 7, "Character panel exposes all 7 equipment slots")
		var resource_tiles: Array[Node] = world.hud._resource_grid.get_children()
		_assert_eq(resource_tiles.size(), 10, "Resources pouch displays 10 icon tiles")
		_assert_true(resource_tiles.any(func(tile: InventorySlot) -> bool: return tile.item_id == "plant_fiber"), "Resources pouch includes a Plant Fiber tile")
		_assert_eq(world.hud._bag_grid.get_child_count(), 24, "Gear bag grid displays 24 slot tiles")
		_assert_true(world.hud._xp_bar != null and world.hud._lvl_lbl != null, "HUD exposes XP ProgressBar and Level label")
		_assert_true(world.hud._talent_tree_view != null, "HUD creates branching TalentTreeView inside [T] modal")
		world.hud._rebuild_tech_tree()
		_assert_eq(world.hud._talent_tree_view.get("_grid").get("_node_cards").size(), TechTree.TECHS.size(), "TalentTreeView renders all %d talent nodes" % TechTree.TECHS.size())
		# Detail panel + unlock button stay inside the modal viewport at
		# every grid scroll position, including selecting Masonry at bottom.
		world.hud._tech_panel.visible = true
		await get_tree().process_frame
		await get_tree().process_frame
		var ttv_hud: Control = world.hud._talent_tree_view
		var tech_panel_rect: Rect2 = world.hud._tech_panel.get_global_rect()
		var detail_panel: Control = ttv_hud.get("_detail_panel")
		var detail_btn: Button = ttv_hud.get("_detail_btn")
		_assert_true(tech_panel_rect.encloses(detail_panel.get_global_rect()), "Detail panel stays inside tech modal viewport")
		_assert_true(tech_panel_rect.encloses(detail_btn.get_global_rect()), "Unlock button fully visible initially")
		(ttv_hud.get("_scroll") as ScrollContainer).scroll_vertical = 99999
		await get_tree().process_frame
		await get_tree().process_frame
		_assert_true(tech_panel_rect.encloses(detail_btn.get_global_rect()), "Unlock button fully visible at bottom scroll")
		ttv_hud.get("_grid").call("_select_tech", "masonry")
		await get_tree().process_frame
		_assert_eq(String(detail_panel.get("_name").text), "Timber & Stone Masonry", "Selecting Masonry at bottom scroll updates detail panel")
		_assert_true(tech_panel_rect.encloses(detail_btn.get_global_rect()), "Unlock button remains visible after selecting Masonry at bottom")
		var scroll_before_rebuild: int = (ttv_hud.get("_scroll") as ScrollContainer).scroll_vertical
		world.hud._rebuild_tech_tree()
		await get_tree().process_frame
		await get_tree().process_frame
		_assert_eq((ttv_hud.get("_scroll") as ScrollContainer).scroll_vertical, scroll_before_rebuild, "Grid scroll position preserved across rebuild")
		_assert_eq(String(detail_panel.get("_name").text), "Timber & Stone Masonry", "Selection persists across rebuild")
		world.hud._tech_panel.visible = false

		# Player body, FP arms/legs, remote visibility bug fix, punch/grab/walk animations & 3D Tab Survivor preview
		var lp: Player = world.local_player
		_assert_true(lp._fp_legs_root != null and lp._fp_legs_rig != null and lp._fp_right_arm != null and lp._fp_left_arm != null, "Local player creates FP look-down legs and both FP arms")
		_assert_eq(int(lp._fp_legs_rig.left_hip.get_child(0).layers), 4, "FP look-down legs render on Visual Layer 3 (mask=4)")
		_assert_eq(int(lp._fp_right_arm.get_child(0).layers), 4, "FP right arm renders on Visual Layer 3 (mask=4)")
		_assert_eq(int(lp._fp_left_arm.get_child(0).layers), 4, "FP left arm renders on Visual Layer 3 (mask=4)")
		_assert_eq(int(lp._tp_rig.torso_pivot.get_child(0).cast_shadow), GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "Local player TP body casts SHADOWS_ONLY")
		_assert_true(not lp._nameplate.visible, "Local player nameplate is hidden")

		var remote_p: Player = load("res://scenes/player.tscn").instantiate()
		world.add_child(remote_p)
		remote_p.configure(2, "RemoteRival", GameConfig.TEAM_BLUE, Vector3(10, 15, 10), world)
		await get_tree().process_frame
		_assert_eq(int(remote_p._tp_rig.torso_pivot.get_child(0).layers), 1, "Remote player TP body renders on Visual Layer 1 (bug fix)")
		_assert_eq(int(remote_p._tp_rig.torso_pivot.get_child(0).cast_shadow), GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "Remote player TP body casts normal shadows")
		_assert_true(remote_p._nameplate.visible, "Remote player nameplate is visible")
		remote_p.call("sync_player_state", 100, false, {}, 3, [], "none", "", "", "", false, [], {}, 1, 0, 0.0, 9)
		_assert_eq(int(remote_p.get("_tp_earned_total")), 9, "Lifetime TP replicates with player state sync")
		remote_p.queue_free()

		# Alternating punch, grab & stride animation checks
		var start_side: int = lp._punch_side
		lp._start_punch_anim()
		_assert_true(absf(lp._punch_anim - 1.0) < 0.01 and lp._punch_side == -start_side, "First unarmed punch starts anim and flips side")
		lp._start_punch_anim()
		_assert_true(lp._punch_side == start_side, "Second unarmed punch alternates back to opposite fist")
		lp._start_grab_anim()
		_assert_true(absf(lp._grab_anim - 1.0) < 0.01, "Resource grab triggers grab animation")
		var old_phase: float = lp._stride_phase
		lp._animate_body(0.15, Vector3(0.0, 0.0, -Player.MOVE_SPEED), true)
		_assert_true(lp._stride_phase > old_phase and lp._fp_legs_rig.left_hip.rotation.x * lp._fp_legs_rig.right_hip.rotation.x < 0.0, "Stride animation advances phase and swings legs in opposite directions")

		# FP fingers, look-down pelvis bridge, bow draw state machine
		var finger_count: int = 0
		for ch in lp._fp_right_arm.get_children():
			if String(ch.name).begins_with("Finger"):
				finger_count += 1
		_assert_true(finger_count >= 8, "FP right hand has segmented fingers")
		_assert_true(lp._fp_legs_rig.pelvis_pivot.find_child("FPPelvis", false, false) != null, "FP look-down legs have a pelvis bridge")
		lp._attack_cooldown = 0.0
		lp.has_bow = true
		lp.inventory["arrows"] = 5
		lp.active_slot = 3
		lp._start_bow_draw()
		_assert_true(lp._bow_drawing and lp._bow_draw == 0.0, "Bow draw starts at zero")
		lp._update_bow_draw(0.35)
		_assert_true(lp._bow_draw > 0.4 and lp._bow_draw < 0.6, "Bow draw advances with hold time")
		lp._release_bow_draw()
		_assert_true(not lp._bow_drawing and lp._attack_cooldown > 0.0, "Bow release fires and starts cooldown")
		lp._attack_cooldown = 0.0
		lp._start_bow_draw()
		lp._update_bow_draw(0.1)
		lp._release_bow_draw()
		_assert_true(lp._attack_cooldown == 0.0 and not lp._bow_drawing, "Short bow tap cancels without firing")

		# 3D [Tab] Survivor preview reflects all 7 equipped slots live
		_assert_true(world.hud._inv_preview_vp != null and world.hud._inv_preview_vp.own_world_3d and world.hud._inv_preview_rig != null, "HUD [Tab] creates isolated 3D SubViewport Survivor preview")
		lp.equipment = {
			"head": "bronze_helm",
			"chest": "bronze_cuirass",
			"legs": "bronze_greaves",
			"feet": "bronze_boots",
			"wrists": "bronze_vambraces",
			"weapon": "bronze_spear",
			"off_hand": "bronze_buckler",
		}
		world.hud._rebuild_inventory_panel()
		_assert_eq(world.hud._inv_preview_rig.active_visual_slots.size(), 7, "3D Survivor preview updates all 7 equipped slots visually")

		# Trail pebbles use compact earthy gravel material distinct from Loose Stone pickups
		_assert_true(world._pebble_mat != null, "World creates dedicated earthy gravel material for trail pebbles")
		var peb_s: Vector3 = world._last_pebble_scale
		_assert_true(peb_s == Vector3.ZERO or (peb_s.x <= 0.50 and peb_s.y <= 0.25), "Trail pebbles scaled down to flat road gravel (actual=%s)" % [peb_s])

		_assert_true(world.hud._perf_panel != null, "HUD creates F3 performance overlay panel")
		_assert_true(world.hud._perf_panel.visible, "Performance overlay starts visible on launch")
		_assert_true(world.hud._perf_lbl.text.contains("FPS:"), "Performance overlay displays FPS readout")
		world.hud.toggle_perf_overlay()
		_assert_true(not world.hud._perf_panel.visible, "toggle_perf_overlay hides panel")
		world.hud.toggle_perf_overlay()
		_assert_true(world.hud._perf_panel.visible, "toggle_perf_overlay shows panel again")

	world.queue_free()
	await get_tree().process_frame
	NetworkManager.leave_game()


func _test_tech_tree() -> void:
	_assert_eq(TechTree.ERAS.size(), 5, "TechTree defines all 5 Eras (Primitive -> Gunpowder)")
	_assert_eq(TechTree.BRANCHES.size(), 4, "TechTree defines all 4 Talent Tree branches")
	var era_names := TechTree.ERAS.map(func(e): return e["name"])
	_assert_true(era_names[0].contains("Primitive") and era_names[4].contains("Gunpowder"), "Era 1 is Primitive and Era 5 is Gunpowder")

	# Every non-starter node must satisfy cost_tp == tier (Tier N = N TP)
	var all_costs_match_tier: bool = true
	for tid_v in TechTree.TECHS.keys():
		var t: Dictionary = TechTree.TECHS[tid_v]
		if bool(t.get("starter", false)):
			if int(t.get("cost_tp", -1)) != 0 or int(t.get("tier", -1)) != 0:
				all_costs_match_tier = false
		else:
			if int(t.get("cost_tp", -1)) != int(t.get("tier", -2)):
				all_costs_match_tier = false
	_assert_true(all_costs_match_tier, "Every Talent Tree node enforces Tier N = N TP cost rule (starters=0)")

	var unlocked := TechTree.get_starter_techs()
	_assert_true(unlocked.has("stone_tools") and unlocked.has("wood_palisade"), "Starter techs unlocked by default")

	# Tier 2 nodes strictly require a Tier 1 node in their branch even with 10 TP
	for t2_id: String in ["bronze_spear", "reinforced_wall", "bronze_armor", "reinforced_leather"]:
		var r_block := TechTree.can_unlock(t2_id, unlocked, 10)
		_assert_true(not r_block["ok"], "Tier 2 node '%s' blocked without Tier 1 branch unlock" % t2_id)

	# Reject future Age 3 tech
	var bad_age3 := TechTree.can_unlock("iron_smelting", ["stone_tools", "bronze_tools", "bronze_smelter"], 10)
	_assert_true(not bad_age3["ok"], "Age 3 Iron Age tech marked planned/locked in v1")

	# Industry branch: bronze_smelter hangs off the Stone Tools starter
	# (2 TP; 1 TP rejected) -> bronze_tools (2 TP). Ore Prospecting was
	# removed; its +1/hit bonus is built into the bronze pickaxe.
	_assert_true(not TechTree.can_unlock("prospecting", unlocked, 99)["ok"], "Ore Prospecting tech removed (bonus built into bronze pickaxe)")
	_assert_true(not TechTree.can_unlock("bronze_smelter", unlocked, 1)["ok"], "Tier 2 Stone Smelter rejected with only 1 TP")
	_assert_true(TechTree.can_unlock("bronze_smelter", unlocked, 2)["ok"], "Tier 2 Stone Smelter allowed with 2 TP")
	unlocked.append("bronze_smelter")
	_assert_true(TechTree.can_unlock("bronze_tools", unlocked, 2)["ok"], "Tier 2 Bronze Tools allowed with 2 TP")

	# Redesigned tree view builds one tile per tech plus the detail panel.
	var ttv := TalentTreeView.new()
	get_tree().root.add_child(ttv)
	ttv.rebuild(TechTree.get_starter_techs(), 2, func(_tid: String) -> void:
		pass
	)
	_assert_eq((ttv.get("_grid").get("_node_cards") as Dictionary).size(), TechTree.TECHS.size(), "Talent tree builds a tile per tech")
	_assert_true(ttv.get("_detail_btn") != null, "Talent tree detail panel with unlock button built")
	ttv.queue_free()

	# Combat branch: spear (1 TP) -> bronze_spear (2 TP)
	_assert_true(TechTree.can_unlock("spear", unlocked, 1)["ok"], "Tier 1 Spear unlock allowed with 1 TP")
	unlocked.append("spear")
	_assert_true(not TechTree.can_unlock("bronze_spear", unlocked, 1)["ok"], "Tier 2 Bronze Spear rejected with only 1 TP")
	_assert_true(TechTree.can_unlock("bronze_spear", unlocked, 2)["ok"], "Tier 2 Bronze Spear allowed with 2 TP")

	# Armor branch: hide_armor (1 TP) -> reinforced_leather (2 TP) & bronze_armor (2 TP)
	unlocked.append("hide_armor")
	_assert_true(TechTree.can_unlock("reinforced_leather", unlocked, 2)["ok"], "Tier 2 Improved Leatherworking allowed with 2 TP")
	_assert_true(TechTree.can_unlock("bronze_armor", unlocked, 2)["ok"], "Tier 2 Bronze Plate Armor allowed with 2 TP")

	# Fortification branch: masonry (1 TP) -> reinforced_wall (2 TP)
	_assert_true(not TechTree.can_unlock("reinforced_wall", unlocked, 5)["ok"], "Tier 2 Bronze-Braced Wall blocked without Tier 1 Masonry")
	unlocked.append("masonry")
	_assert_true(TechTree.can_unlock("reinforced_wall", unlocked, 2)["ok"], "Tier 2 Bronze-Braced Wall allowed once Masonry + Smelter unlocked")

	# XP curve & Player leveling math
	_assert_eq(GameConfig.get_xp_for_next_level(1), 100, "Level 1 -> 2 requires 100 XP")
	_assert_eq(GameConfig.get_xp_for_next_level(2), 150, "Level 2 -> 3 requires 150 XP")
	_assert_eq(GameConfig.get_xp_for_next_level(3), 200, "Level 3 -> 4 requires 200 XP")
	var xp_p := Player.new()
	xp_p.tech_points = 0
	var g1: int = xp_p.grant_xp(100, "test")
	_assert_true(g1 == 1 and xp_p.level == 2 and xp_p.xp == 0 and xp_p.tech_points == 1, "grant_xp(100) levels Lv.1->2 with +1 TP and 0 remainder")
	var g2: int = xp_p.grant_xp(380, "test")
	_assert_true(g2 == 2 and xp_p.level == 4 and xp_p.xp == 30 and xp_p.tech_points == 3, "grant_xp(380) multi-levels Lv.2->4 (+2 TP, 30 remainder)")
	xp_p.free()
	var cap_p := Player.new()
	_assert_eq(int(cap_p.get("_tp_earned_total")), GameConfig.STARTING_TECH_POINTS, "Fresh player starts at starting lifetime TP")
	cap_p.grant_xp(450, "test")
	_assert_eq(int(cap_p.get("_tp_earned_total")), 5, "450 XP earns 3 levels to 5 lifetime TP")
	cap_p.tech_points = 0
	cap_p.grant_xp(100000, "test_cap")
	_assert_eq(int(cap_p.get("_tp_earned_total")), GameConfig.MAX_TOTAL_TECH_POINTS, "Lifetime TP capped per match despite prior spending (actual=%d)" % cap_p.tech_points)
	_assert_eq(cap_p.tech_points, 7, "Banked TP after spending pre-cap then earning to cap (actual=%d)" % cap_p.tech_points)
	_assert_true(cap_p.level > 11, "XP/levels continue past the TP cap (level=%d)" % cap_p.level)
	var cap_level_before: int = cap_p.level
	cap_p.tech_points = 0
	cap_p.grant_xp(50000, "test_cap2")
	_assert_eq(int(cap_p.get("_tp_earned_total")), GameConfig.MAX_TOTAL_TECH_POINTS, "Lifetime TP stays capped after spending all at cap")
	_assert_eq(cap_p.tech_points, 0, "No new TP earned after cap once spent")
	_assert_true(cap_p.level > cap_level_before, "Levels continue without TP past cap (level=%d)" % cap_p.level)
	cap_p.free()


func _test_glb_models() -> void:
	var expected_models: Array[String] = [
		"player_character.glb",
		"fp_stone_axe.glb",
		"fp_stone_sickle.glb",
		"fp_stone_pickaxe.glb",
		"fp_bronze_axe.glb",
		"fp_bronze_pickaxe.glb",
		"fp_spear.glb",
		"fp_bronze_spear.glb",
		"fp_bow.glb",
		"fp_wood_shield.glb",
		"fp_bronze_buckler.glb",
		"pickup_stick.glb",
		"pickup_stone.glb",
		"clutter_grass_tuft.glb",
		"clutter_fern.glb",
		"clutter_wildflower.glb",
		"clutter_bush.glb",
		"clutter_pebbles.glb",
		"forest_shrub.glb",
		"forest_log.glb",
		"forest_branches.glb",
		"forest_rock_small.glb",
		"forest_outcrop.glb",
		"forest_mushroom.glb",
		"animal_rabbit.glb",
		"animal_deer.glb",
		"animal_bear.glb",
		"smelter.glb",
		"stone_node.glb",
		"copper_node.glb",
		"tin_node.glb",
		"iron_node.glb",
		"yarrow_plant.glb",
		"yarrow_bundle.glb",
		"territory_node.glb",
		"wall_wood.glb",
		"wall_bronze_stone.glb",
	]
	for m: String in expected_models:
		var path: String = "res://assets/models/" + m
		var ok := ResourceLoader.exists(path)
		_assert_true(ok, "GLB exists: " + m)
		if ok:
			var packed := load(path) as PackedScene
			var inst := packed.instantiate() if packed else null
			var has_mesh := _contains_mesh(inst)
			_assert_true(inst != null and has_mesh, "GLB instantiates with MeshInstance3D: " + m)
			if inst:
				inst.queue_free()


func _contains_mesh(n: Node) -> bool:
	return _count_meshes(n) > 0


func _count_meshes(n: Node) -> int:
	if n == null:
		return 0
	var count: int = 0
	if n is MeshInstance3D and n.mesh != null and n.mesh.get_surface_count() > 0:
		count += 1
	for c in n.get_children():
		count += _count_meshes(c)
	return count


func _test_tactical_map() -> void:
	_assert_true(InputMap.has_action("toggle_map"), "InputMap defines toggle_map action")
	var has_m_key: bool = false
	if InputMap.has_action("toggle_map"):
		for ev in InputMap.action_get_events("toggle_map"):
			if ev is InputEventKey and (ev.physical_keycode == KEY_M or ev.keycode == KEY_M):
				has_m_key = true
	_assert_true(has_m_key, "toggle_map action binds physical key M")

	var solo_err: int = NetworkManager.start_solo_test("MapTester", GameConfig.TEAM_RED, {}, false)
	_assert_eq(solo_err, OK, "Solo Test Mode starts cleanly for tactical map test")
	var world_scene: PackedScene = load("res://scenes/world.tscn") as PackedScene
	var world: World = world_scene.instantiate()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	_assert_true(world.hud != null and world.hud._map_panel != null, "HUD creates Tactical Map modal panel")
	_assert_true(world.hud._map_view != null, "HUD creates WorldMapView renderer")
	_assert_true(not world.hud._map_panel.visible, "Tactical Map starts hidden")

	world.hud.toggle_map_panel()
	_assert_true(world.hud._map_panel.visible, "toggle_map_panel opens Tactical Map modal")
	_assert_true(world.hud.is_modal_open(), "is_modal_open returns true while Tactical Map is open")
	world.hud.toggle_map_panel()
	_assert_true(not world.hud._map_panel.visible, "toggle_map_panel closes Tactical Map modal")
	_assert_true(not world.hud.is_modal_open(), "is_modal_open returns false after closing Tactical Map")

	var map_view: WorldMapView = world.hud._map_view
	var tex: ImageTexture = map_view.get_map_texture()
	_assert_true(tex != null and tex.get_width() == 256 and tex.get_height() == 256, "WorldMapView bakes 256x256 terrain ImageTexture")
	_assert_true(map_view.grassland_pixel_count > 5000, "Map texture contains grassland pixels (actual=%d)" % map_view.grassland_pixel_count)
	_assert_true(map_view.forest_pixel_count > 3000, "Map texture contains forest canopy pixels (actual=%d)" % map_view.forest_pixel_count)
	_assert_true(map_view.river_pixel_count > 1000, "Map texture contains river water pixels (actual=%d)" % map_view.river_pixel_count)

	_assert_eq(world.hud._map_node_rows.size(), 5, "Tactical Map sidebar lists all 5 Territory Nodes")
	var citadel_row: Dictionary = world.hud._map_node_rows["citadel"]
	var east_row: Dictionary = world.hud._map_node_rows["east_outpost"]
	_assert_true(String(citadel_row["status"].text).contains("Neutral") and String(citadel_row["status"].text).contains("12"), "Initial Citadel map status shows Neutral and base cost 12")
	_assert_true(String(east_row["status"].text).contains("Neutral") and String(east_row["status"].text).contains("8"), "Initial East Outpost map status shows Neutral and base cost 8")

	world.territory_nodes["citadel"].set_owner_team(GameConfig.TEAM_RED)
	world.territory_nodes["east_outpost"].set_owner_team(GameConfig.TEAM_BLUE)
	world.hud._refresh_map_panel()
	_assert_true(String(citadel_row["status"].text).contains("Crimson") and String(citadel_row["status"].text).contains("24"), "Claimed Citadel updates map sidebar to Crimson with 2x steal cost 24")
	_assert_true(String(east_row["status"].text).contains("Cobalt") and String(east_row["status"].text).contains("16"), "Claimed East Outpost updates map sidebar to Cobalt with 2x steal cost 16")

	world.queue_free()
	await get_tree().process_frame
	NetworkManager.leave_game()


func _test_graphics_settings() -> void:
	# Save original user settings so tests never permanently overwrite player preferences
	var orig_settings: Dictionary = GraphicsManager.settings.duplicate(true)
	var orig_res: String = GraphicsManager.resolution_id
	var orig_dm: int = GraphicsManager.display_mode

	# 1. Registry, defaults, clamping, preset, custom, persistence
	_assert_eq(GraphicsManager.TECHNIQUES.size(), 12, "GraphicsManager defines all 12 graphical techniques")
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_HIGH, false)
	_assert_eq(GraphicsManager.get_overall_preset(), GraphicsManager.QUALITY_HIGH, "apply_preset(HIGH) sets overall preset to High")

	GraphicsManager.apply_preset(GraphicsManager.QUALITY_LOW, false)
	_assert_eq(GraphicsManager.get_overall_preset(), GraphicsManager.QUALITY_LOW, "apply_preset(LOW) sets overall preset to Low")
	for tech: Dictionary in GraphicsManager.TECHNIQUES:
		_assert_eq(GraphicsManager.get_setting(String(tech["id"])), GraphicsManager.QUALITY_LOW, "Low preset sets technique: " + String(tech["id"]))

	GraphicsManager.set_setting("water", -5, false)
	_assert_eq(GraphicsManager.get_setting("water"), GraphicsManager.QUALITY_LOW, "set_setting clamps lower bound to Low (0)")
	GraphicsManager.set_setting("water", 99, false)
	_assert_eq(GraphicsManager.get_setting("water"), GraphicsManager.QUALITY_HIGH, "set_setting clamps upper bound to High (2)")
	_assert_eq(GraphicsManager.get_overall_preset(), GraphicsManager.PRESET_CUSTOM, "Mixing technique levels yields PRESET_CUSTOM (3)")

	# Resolution & Display Mode registry + preset independence + persistence
	_assert_eq(GraphicsManager.RESOLUTIONS.size(), 5, "GraphicsManager defines 5 display resolutions (720p -> 4K)")
	_assert_eq(GraphicsManager.DISPLAY_MODE_LABELS.size(), 3, "GraphicsManager defines 3 display modes (Windowed/Borderless/Fullscreen)")
	GraphicsManager.set_resolution("2560x1440", true)
	GraphicsManager.set_display_mode(GraphicsManager.DISPLAY_MODE_BORDERLESS, true)
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_LOW, true)
	_assert_eq(GraphicsManager.resolution_id, "2560x1440", "apply_preset preserves chosen resolution")
	_assert_eq(GraphicsManager.display_mode, GraphicsManager.DISPLAY_MODE_BORDERLESS, "apply_preset preserves chosen display mode")

	# Persistence round-trip
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_MEDIUM, true)
	GraphicsManager.set_setting("shadows", GraphicsManager.QUALITY_HIGH, true)
	GraphicsManager.set_setting("clutter", GraphicsManager.QUALITY_LOW, true)
	GraphicsManager.set_setting("wind", GraphicsManager.QUALITY_HIGH, true)
	GraphicsManager.set_setting("textures", GraphicsManager.QUALITY_LOW, true)
	GraphicsManager.set_resolution("1920x1080", true)
	GraphicsManager.set_display_mode(GraphicsManager.DISPLAY_MODE_FULLSCREEN, true)
	GraphicsManager.load_settings()
	_assert_eq(GraphicsManager.get_setting("shadows"), GraphicsManager.QUALITY_HIGH, "Saved shadows=High reloads from graphics_settings.cfg")
	_assert_eq(GraphicsManager.get_setting("clutter"), GraphicsManager.QUALITY_LOW, "Saved clutter=Low reloads from graphics_settings.cfg")
	_assert_eq(GraphicsManager.get_setting("wind"), GraphicsManager.QUALITY_HIGH, "Saved wind=High reloads from graphics_settings.cfg")
	_assert_eq(GraphicsManager.get_setting("textures"), GraphicsManager.QUALITY_LOW, "Saved textures=Low reloads from graphics_settings.cfg")
	_assert_eq(GraphicsManager.get_setting("water"), GraphicsManager.QUALITY_MEDIUM, "Saved water=Medium reloads from graphics_settings.cfg")
	_assert_eq(GraphicsManager.resolution_id, "1920x1080", "Saved resolution=1920x1080 reloads from graphics_settings.cfg")
	_assert_eq(GraphicsManager.display_mode, GraphicsManager.DISPLAY_MODE_FULLSCREEN, "Saved display_mode=Fullscreen reloads from graphics_settings.cfg")

	# 2. MainMenu exposes graphics modal, display controls & all 12 technique controls
	var menu_scene := load("res://scenes/main_menu_live.tscn") as PackedScene
	var menu: Node = menu_scene.instantiate()
	get_tree().root.add_child(menu)
	await get_tree().process_frame
	var m_gfx_modal: PanelContainer = menu.get("_graphics_modal")
	var m_gfx_panel: GraphicsSettingsPanel = menu.get("_graphics_settings_panel")
	var m_overlay: CanvasLayer = menu.get("_loading_overlay")
	_assert_true(m_overlay != null and m_overlay.visible, "MainMenu shows loading overlay until preview world is ready")
	var m_controls: Label = menu.get("_controls_lbl")
	_assert_true(m_controls != null and "WASD" in m_controls.text and "Tab" in m_controls.text, "MainMenu Options contains a Controls section")
	var m_default_settings: Dictionary = menu.call("_get_selected_match_settings")
	_assert_true(absf(float(m_default_settings.get("match_duration_sec", 0.0)) - 3600.0) < 0.01, "MainMenu defaults Match Timer to 60 min (3600.0s)")
	_assert_true(m_gfx_modal != null and m_gfx_panel != null, "MainMenu exposes Graphics modal and GraphicsSettingsPanel")
	if m_gfx_panel != null:
		_assert_eq(m_gfx_panel.technique_opts.size(), 12, "MainMenu GraphicsSettingsPanel renders all 12 technique dropdowns")
		_assert_true(m_gfx_panel.resolution_opt != null and m_gfx_panel.display_mode_opt != null, "MainMenu GraphicsSettingsPanel exposes Resolution and Display Mode controls")
	menu.queue_free()
	await get_tree().process_frame

	# 3. Live World + HUD integration across Low -> Medium -> High
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_HIGH, false)
	var solo_err: int = NetworkManager.start_solo_test("GfxTester", GameConfig.TEAM_RED, {}, false)
	_assert_eq(solo_err, OK, "Solo Test Mode starts cleanly for graphics settings test")
	var world_scene: PackedScene = load("res://scenes/world.tscn") as PackedScene
	var world: World = world_scene.instantiate()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	# Verify background test mode blocks mouse capture even after World spawns
	_assert_true(GameConfig.automated_test_mode, "GameConfig.automated_test_mode is enabled in test suite")
	GameConfig.set_mouse_mode_safe(Input.MOUSE_MODE_CAPTURED)
	_assert_eq(Input.mouse_mode, Input.MOUSE_MODE_VISIBLE, "set_mouse_mode_safe blocks MOUSE_MODE_CAPTURED in test mode")
	_assert_eq(Input.mouse_mode, Input.MOUSE_MODE_VISIBLE, "World spawn keeps mouse mode visible during tests")

	# Verify HUD Graphics modal wiring
	_assert_true(world.hud != null and world.hud._graphics_panel != null and world.hud._graphics_settings_panel != null, "HUD exposes in-game Graphics Settings modal and panel")
	_assert_eq(world.hud._graphics_settings_panel.technique_opts.size(), 12, "HUD GraphicsSettingsPanel exposes all 12 technique controls")
	world.hud._graphics_panel.visible = true
	_assert_true(world.hud.is_modal_open(), "is_modal_open returns true while Graphics Settings modal is open")
	world.hud._graphics_panel.visible = false
	_assert_true(not world.hud.is_modal_open(), "is_modal_open returns false after closing Graphics Settings modal")

	# Move player to open meadow near (-82, 82) for deterministic close-up clutter check
	var test_pos := Vector3(-82.0, world.get_terrain_height(-82.0, 82.0) + 1.5, 82.0)
	if world.local_player != null:
		world.local_player.global_position = test_pos
	var test_chunk := Vector2i(int(floor(test_pos.x / World.CLUTTER_CHUNK_SIZE)), int(floor(test_pos.z / World.CLUTTER_CHUNK_SIZE)))

	# Low tier assertions
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_LOW, false)
	world.force_refresh_clutter_around(test_pos)
	await get_tree().process_frame
	var low_grass: int = _sum_multimesh_instances(world.find_child("GrassClutter", true, false))
	var low_chunks: int = world._chunk_slot_by_coord.size()
	var low_center_slot: int = int(world._chunk_slot_by_coord.get(test_chunk, -1))
	var low_mesh: Mesh = world._grass_chunks[low_center_slot].multimesh.mesh
	_assert_true(world._grass_mat.get_shader_parameter("ground_blades"), "Short grass follows the terrain")
	_assert_true(world._fiber_materials["tall_grass"].get_shader_parameter("ground_blades"), "Tall grass follows the terrain")
	_assert_true(not world._fiber_materials["reed"].get_shader_parameter("ground_blades"), "Reeds retain waterline placement")
	var low_center_grass: int = world._grass_chunks[low_center_slot].multimesh.instance_count if low_center_slot >= 0 else 0
	var vp: Viewport = world.get_viewport()
	_assert_eq(world._sun_light.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "Low shadows uses 2 splits")
	_assert_true(absf(world._sun_light.directional_shadow_max_distance - 45.0) < 0.1, "Low shadows caps distance at 45m")
	_assert_true(not world._world_env_res.ssao_enabled, "Low SSAO disables SSAO")
	_assert_true(not world._world_env_res.ssil_enabled, "Low SSIL disables SSIL")
	_assert_true(not world._world_env_res.glow_enabled, "Low Post-FX disables glow")
	_assert_eq(vp.msaa_3d, Viewport.MSAA_DISABLED, "Low AA disables MSAA")
	_assert_eq(vp.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED, "Low AA disables FXAA")
	_assert_true(vp.texture_mipmap_bias > 1.5 and vp.anisotropic_filtering_level == Viewport.ANISOTROPY_DISABLED, "Low textures applies mip bias and disables anisotropy")
	_assert_eq(int(world._water_mat.get_shader_parameter("quality_level")), 0, "Low water sets shader quality_level=0")
	_assert_eq(int(world._sky_mat.get_shader_parameter("quality_level")), 0, "Low sky sets shader quality_level=0")
	_assert_eq(int(world._grass_mat.get_shader_parameter("quality_level")), 0, "Low clutter sets foliage shader quality_level=0")
	_assert_true(float(world._grass_mat.get_shader_parameter("wind_strength")) == 0.0, "Low wind disables grass wind sway")
	_assert_true(not world.terrain.material.macro_variation_enabled and not world.terrain.material.dual_scaling_enabled and not world.terrain.material.output_ambient_occlusion and absf(world.terrain.material.displacement_scale) < 0.01, "Low terrain disables macro, dual scaling, AO & displacement")
	var lod0_arr: Array = world._forest_lod_groups.get("lod0", [])
	var tree_mm: MultiMesh = lod0_arr[0].multimesh
	var low_tree: Mesh = tree_mm.mesh
	_assert_true(is_equal_approx(world._sun_light.directional_shadow_split_1, 0.30), "Low sets its own near cascade on preset changes")
	_assert_true(not world._world_env_res.volumetric_fog_enabled and not world._valley_mist.visible, "Low disables volumetric mist")
	_assert_true(not world.terrain.material.projection_enabled, "Low restores standard terrain projection")
	_assert_true(lod0_arr.size() > 0 and absf((lod0_arr[0] as MultiMeshInstance3D).visibility_range_end - 22.0) < 0.1, "Low forest_lod sets LOD0 end to 22m")
	_assert_true(lod0_arr.size() > 0 and (lod0_arr[0] as MultiMeshInstance3D).visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF, "Forest LOD uses GPU dithered self-fade")
	_assert_true(world._horizon_grass_chunks.size() > 0 and not world._horizon_grass_chunks[0].visible, "Low clutter hides horizon grass layer")

	# Verify independent Wind setting does NOT alter clutter radius or quality_level
	GraphicsManager.set_setting("wind", GraphicsManager.QUALITY_HIGH, false)
	_assert_true(float(world._grass_mat.get_shader_parameter("wind_strength")) > 0.2, "Independent wind=High enables grass sway while clutter stays Low")
	_assert_eq(int(world._grass_mat.get_shader_parameter("quality_level")), 0, "Independent wind change keeps clutter shader quality_level=0")
	_assert_eq(world._clutter_active_radius, 2, "Independent wind change keeps clutter active radius=2")

	# Medium tier assertions
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_MEDIUM, false)
	world.force_refresh_clutter_around(test_pos)
	await get_tree().process_frame
	var med_grass: int = _sum_multimesh_instances(world.find_child("GrassClutter", true, false))
	var med_chunks: int = world._chunk_slot_by_coord.size()
	var med_center_slot: int = int(world._chunk_slot_by_coord.get(test_chunk, -1))
	var med_center_grass: int = world._grass_chunks[med_center_slot].multimesh.instance_count if med_center_slot >= 0 else 0
	_assert_eq(world._sun_light.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "Medium shadows uses 4 splits")
	_assert_true(absf(world._sun_light.directional_shadow_max_distance - 110.0) < 0.1, "Medium shadows sets distance to 110m")
	_assert_true(world._world_env_res.ssao_enabled and world._world_env_res.ssil_enabled and world._world_env_res.glow_enabled, "Medium enables SSAO, SSIL, and glow")
	_assert_eq(vp.msaa_3d, Viewport.MSAA_DISABLED, "Medium AA disables MSAA")
	_assert_eq(vp.screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA, "Medium AA enables FXAA")
	_assert_true(vp.texture_mipmap_bias > 0.5 and vp.texture_mipmap_bias < 1.2 and vp.anisotropic_filtering_level == Viewport.ANISOTROPY_4X, "Medium textures applies 1024-tier mip bias and 4x anisotropy")
	_assert_eq(int(world._water_mat.get_shader_parameter("quality_level")), 1, "Medium water sets shader quality_level=1")
	_assert_eq(int(world._sky_mat.get_shader_parameter("quality_level")), 1, "Medium sky sets shader quality_level=1")
	_assert_eq(int(world._grass_mat.get_shader_parameter("quality_level")), 1, "Medium clutter sets foliage shader quality_level=1")
	_assert_true(world.terrain.material.macro_variation_enabled and not world.terrain.material.dual_scaling_enabled and world.terrain.material.output_ambient_occlusion and absf(world.terrain.material.displacement_scale) < 0.01, "Medium terrain enables macro & AO without dual scaling or displacement")
	_assert_true(absf((lod0_arr[0] as MultiMeshInstance3D).visibility_range_end - 100.0) < 0.1, "Medium forest_lod sets LOD0 end to 100m")
	_assert_true(world._horizon_grass_chunks.size() > 0 and world._horizon_grass_chunks[0].visible and absf(world._horizon_grass_chunks[0].visibility_range_end - 280.0) < 0.1, "Medium clutter shows horizon grass to 280m")

	# High tier assertions
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_HIGH, false)
	world.force_refresh_clutter_around(test_pos)
	await get_tree().process_frame
	var high_grass: int = _sum_multimesh_instances(world.find_child("GrassClutter", true, false))
	var high_chunks: int = world._chunk_slot_by_coord.size()
	var high_center_slot: int = int(world._chunk_slot_by_coord.get(test_chunk, -1))
	_assert_true(world._world_env_res.volumetric_fog_enabled and world._valley_mist.visible, "High enables drifting valley mist")
	_assert_true(world.terrain.material.projection_enabled, "High projects textures on steep slopes")
	_assert_true(tree_mm == lod0_arr[0].multimesh and tree_mm.mesh != low_tree, "High switches tree detail on the same harvestable batch")
	var detailed_tree := tree_mm.mesh as ArrayMesh
	var bark_surface := detailed_tree.surface_find_by_name("bark")
	var leaf_surface := detailed_tree.surface_find_by_name("foliage")
	_assert_true(bark_surface >= 0 and detailed_tree.surface_get_arrays(bark_surface)[Mesh.ARRAY_TANGENT] != null, "High bark has tangents for normal maps")
	_assert_true(leaf_surface >= 0 and detailed_tree.surface_get_arrays(leaf_surface)[Mesh.ARRAY_VERTEX] != low_tree.surface_get_arrays(leaf_surface)[Mesh.ARRAY_VERTEX], "High leaf cards differ from Low")
	var high_mesh: Mesh = world._grass_chunks[high_center_slot].multimesh.mesh
	_assert_eq(high_mesh.get_faces().size(), 36 * 5 * 3, "High tuft has 36 curved three-segment blades")
	_assert_true(high_mesh.get_faces().size() > low_mesh.get_faces().size(), "High has more blade geometry per tuft")
	for mesh: Mesh in [low_mesh, high_mesh, world._horizon_grass_chunks[0].multimesh.mesh]:
		var arrays := mesh.surface_get_arrays(0)
		var roots: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var anchored: bool = roots.size() == arrays[Mesh.ARRAY_VERTEX].size()
		for i in range(0, idx.size(), 3):
			anchored = anchored and roots[idx[i]] == roots[idx[i+1]] and roots[idx[i]] == roots[idx[i+2]]
		_assert_true(anchored, "Every blade triangle shares one root coordinate")
	var high_center_grass: int = world._grass_chunks[high_center_slot].multimesh.instance_count if high_center_slot >= 0 else 0
	_assert_true(absf(world._sun_light.directional_shadow_max_distance - 245.0) < 0.1, "High shadows reach past the 205m village camera")
	_assert_true(world._world_env_res.ssao_enabled and world._world_env_res.ssao_light_affect < 0.6 and world._world_env_res.ssao_intensity > 2.4, "High keeps contact shadows without crushing sunlit foliage")
	_assert_true(world._world_env_res.ssil_intensity >= 1.5, "High SSIL uses strong intensity (>=1.5)")
	_assert_eq(vp.msaa_3d, Viewport.MSAA_2X, "High AA enables 2x MSAA")
	_assert_eq(vp.screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA, "High AA retains FXAA")
	_assert_true(absf(vp.texture_mipmap_bias) < 0.01 and vp.anisotropic_filtering_level == Viewport.ANISOTROPY_16X, "High textures uses full 2K mip bias 0.0 and 16x anisotropy")
	_assert_eq(int(world._water_mat.get_shader_parameter("quality_level")), 2, "High water sets shader quality_level=2")
	_assert_eq(int(world._sky_mat.get_shader_parameter("quality_level")), 2, "High sky sets shader quality_level=2")
	_assert_eq(int(world._grass_mat.get_shader_parameter("quality_level")), 2, "High clutter sets foliage shader quality_level=2")
	_assert_true(world.terrain.material.macro_variation_enabled and world.terrain.material.dual_scaling_enabled and world.terrain.material.output_ambient_occlusion and absf(world.terrain.material.displacement_scale - 1.0) < 0.05, "High terrain enables macro, dual scaling, AO & 3D displacement")
	_assert_true(absf((lod0_arr[0] as MultiMeshInstance3D).visibility_range_end - 300.0) < 0.1, "High forest_lod sets LOD0 end to 300m")
	_assert_true(world._horizon_grass_chunks.size() > 0 and world._horizon_grass_chunks[0].visible and absf(world._horizon_grass_chunks[0].visibility_range_end - 830.0) < 0.1, "High clutter shows horizon grass to 830m")
	_assert_true(low_center_grass >= 1000 and low_center_grass == med_center_grass and med_center_grass == high_center_grass, "Close-up center chunk grass density is >=1000 and identical across Low/Med/High (%d == %d == %d)" % [low_center_grass, med_center_grass, high_center_grass])
	_assert_true(low_chunks == 25 and med_chunks == 49 and high_chunks == 81, "Clutter active chunks scale by draw distance (25 / 49 / 81, actual=%d/%d/%d)" % [low_chunks, med_chunks, high_chunks])
	_assert_true(low_grass < med_grass and med_grass < high_grass, "Total streamed grass scales by distance Low < Medium < High (%d < %d < %d)" % [low_grass, med_grass, high_grass])

	# Verify grass & clutter extend smoothly beyond +-500m playable border across the outer visual hills
	_assert_true(not world._is_clutter_excluded(Vector3(-540.0, 18.0, 50.0), false), "Clutter allowed beyond +-500m playable border on outer visual hills")
	_assert_true(world._is_clutter_excluded(Vector3(-638.0, 18.0, 50.0), false), "Clutter still bounded inside Terrain3D +-640m edge")
	_assert_true(absf(world.forest_ecosystem.sample_canopy(-540.0, 50.0)) < 0.001, "Canopy fades to 0.0 on open hills outside forest map bounds")
	var border_pos := Vector3(-495.0, world.get_terrain_height(-495.0, 50.0) + 1.5, 50.0)
	if world.local_player != null:
		world.local_player.global_position = border_pos
	world.force_refresh_clutter_around(border_pos)
	await get_tree().process_frame
	var outer_border_grass: int = 0
	for c_coord in world._chunk_slot_by_coord.keys():
		var cv: Vector2i = c_coord
		if float(cv.x) * World.CLUTTER_CHUNK_SIZE < -500.0:
			var sl: int = int(world._chunk_slot_by_coord[cv])
			outer_border_grass += world._grass_chunks[sl].multimesh.instance_count
	_assert_true(outer_border_grass > 0, "Outer border chunks beyond x=-500m populate real grass instances (actual=%d)" % outer_border_grass)

	world.queue_free()
	await get_tree().process_frame
	NetworkManager.leave_game()

	# Restore original saved settings cleanly
	GraphicsManager.settings = orig_settings.duplicate(true)
	GraphicsManager.resolution_id = orig_res
	GraphicsManager.display_mode = orig_dm
	GraphicsManager.apply_global_render_settings()
	GraphicsManager.save_settings()
	GraphicsManager.settings_changed.emit()


func _sum_multimesh_instances(root_node: Node) -> int:
	if root_node == null:
		return 0
	var total: int = 0
	for c: Node in root_node.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null:
			total += mmi.multimesh.instance_count
	return total


func _test_chunked_world_build() -> void:
	var solo_err: int = NetworkManager.start_solo_test("ChunkTester", GameConfig.TEAM_RED, {}, false)
	_assert_eq(solo_err, OK, "Chunked build test starts solo cleanly")
	var chunked_scene: PackedScene = load("res://scenes/world.tscn") as PackedScene
	var cw: Node = chunked_scene.instantiate()
	cw.set("chunked_build", true)
	get_tree().root.add_child(cw)
	var waited: int = 0
	while not bool(cw.get("_build_complete")) and waited < 3600:
		await get_tree().process_frame
		waited += 1
	_assert_true(bool(cw.get("_build_complete")), "Chunked world build completes (frames=%d)" % waited)
	_assert_true(cw.get("local_player") != null, "Chunked world spawns the local player")
	_assert_true((cw.get("resource_nodes") as Dictionary).size() > 1000, "Chunked world registers resource nodes (actual=%d)" % (cw.get("resource_nodes") as Dictionary).size())
	_assert_true((cw.get("ground_pickups") as Dictionary).size() >= 220, "Chunked world spawns ground pickups (actual=%d)" % (cw.get("ground_pickups") as Dictionary).size())
	var sig_chunked: String = _resource_signature(cw)
	# Depletion synchronization on real world nodes: harvest a canopy tree
	# and a converted forest stone outcrop, apply the receiver-side sync
	# state, and verify respawn. (The two-process mineral_sync harness
	# covers the RPC transport itself.)
	var cw_nodes: Dictionary = cw.get("resource_nodes")
	var canopy_tree: Node = null
	var outcrop_node: Node = null
	var eco = cw.get("forest_ecosystem")
	var outcrop_pos: Vector3 = Vector3.ZERO
	if eco != null and not (eco.get("layer5_outcrops") as Array).is_empty():
		outcrop_pos = (eco.get("layer5_outcrops") as Array)[0]["pos"]
	for node_uid in cw_nodes.keys():
		var rn: Node = cw_nodes[node_uid]
		if canopy_tree == null and String(rn.get("resource_type")) == "wood":
			canopy_tree = rn
		if outcrop_node == null and String(rn.get("resource_type")) == "stone" and rn.global_position.distance_to(outcrop_pos) < 0.1:
			outcrop_node = rn
		if canopy_tree != null and outcrop_node != null:
			break
	_assert_true(canopy_tree != null, "Chunked world has a harvestable canopy tree node")
	if canopy_tree != null:
		var tree_max: int = int(canopy_tree.get("max_hp"))
		var tree_hit: Dictionary = canopy_tree.call("apply_harvest", int(canopy_tree.get("hp")))
		_assert_true(int(tree_hit.get("amount", 0)) > 0 and bool(canopy_tree.get("depleted")), "Canopy tree harvest depletes the node")
		# Restore to healthy first, so the receiver-side sync below is
		# applied independently and its changes are observable.
		canopy_tree.call("set_depleted_state", false, tree_max)
		_assert_true(not bool(canopy_tree.get("depleted")) and int(canopy_tree.get("hp")) == tree_max, "Canopy tree restored to healthy before sync test")
		_assert_true(not bool(canopy_tree.get("_mm_hidden")), "Canopy tree restored multimesh visibility")
		canopy_tree.call("set_depleted_state", true, 0)
		_assert_true(int(canopy_tree.get("hp")) == 0 and bool(canopy_tree.get("depleted")), "Canopy tree sync changes HP and depletion status")
		_assert_true((canopy_tree.get("_collider") as CollisionShape3D).disabled, "Canopy tree sync disables its collider")
		_assert_true(bool(canopy_tree.get("_mm_hidden")), "Canopy tree sync hides its multimesh instances")
		canopy_tree.call("set_depleted_state", false, tree_max)
		_assert_true(int(canopy_tree.get("hp")) == tree_max and not bool(canopy_tree.get("depleted")), "Canopy tree sync restoration restores HP and status")
		_assert_true(not (canopy_tree.get("_collider") as CollisionShape3D).disabled, "Canopy tree sync restoration re-enables collider")
		_assert_true(not bool(canopy_tree.get("_mm_hidden")), "Canopy tree sync restoration restores multimesh visibility")
		canopy_tree.call("set_depleted_state", true, 0)
		canopy_tree.call("_process", ResourceNode.RESPAWN_SECONDS + 1.0)
		_assert_true(not bool(canopy_tree.get("depleted")) and int(canopy_tree.get("hp")) == tree_max, "Canopy tree respawns after depletion timer")
	_assert_true(outcrop_node != null, "Chunked world has a converted forest stone outcrop node")
	if outcrop_node != null:
		var out_max: int = int(outcrop_node.get("max_hp"))
		var out_fx = outcrop_node.get("_fracture")
		var out_hit: Dictionary = outcrop_node.call("apply_harvest", int(outcrop_node.get("hp")))
		_assert_true(int(out_hit.get("amount", 0)) > 0 and bool(outcrop_node.get("depleted")), "Converted outcrop harvest depletes the node")
		# Restore to healthy first, so the receiver-side sync below is
		# applied independently and its changes are observable.
		outcrop_node.call("set_depleted_state", false, out_max)
		_assert_true(not bool(outcrop_node.get("depleted")) and int(outcrop_node.get("hp")) == out_max, "Converted outcrop restored to healthy before sync test")
		_assert_true(not (out_fx.get("cracks")[0] as Node3D).visible, "Converted outcrop restored fracture cracks hidden")
		outcrop_node.call("set_depleted_state", true, 0)
		_assert_true(int(outcrop_node.get("hp")) == 0 and bool(outcrop_node.get("depleted")), "Converted outcrop sync changes HP and depletion status")
		_assert_true((outcrop_node.get("_collider") as CollisionShape3D).disabled, "Converted outcrop sync disables its collider")
		_assert_true((out_fx.get("cracks")[0] as Node3D).visible, "Converted outcrop sync shows fracture cracks")
		outcrop_node.call("set_depleted_state", false, out_max)
		_assert_true(int(outcrop_node.get("hp")) == out_max and not bool(outcrop_node.get("depleted")), "Converted outcrop sync restoration restores HP and status")
		_assert_true(not (outcrop_node.get("_collider") as CollisionShape3D).disabled, "Converted outcrop sync restoration re-enables collider")
		_assert_true(not (out_fx.get("cracks")[0] as Node3D).visible and (out_fx.get("halves")[0] as Node3D).transform == Transform3D.IDENTITY, "Converted outcrop sync restoration restores fracture visuals")
		outcrop_node.call("set_depleted_state", true, 0)
		outcrop_node.call("_process", ResourceNode.RESPAWN_SECONDS + 1.0)
		_assert_true(not bool(outcrop_node.get("depleted")) and int(outcrop_node.get("hp")) == out_max, "Converted outcrop respawns after depletion timer")
	cw.queue_free()
	await get_tree().process_frame
	NetworkManager.leave_game()
	# Host/client consistency: a synchronous build with the same seed must
	# register identical harvestable resource IDs, positions and types as
	# the chunked build. (Layout changed vs earlier builds due to the 4 m
	# presample grid; peers must run matching builds.)
	var solo_err2: int = NetworkManager.start_solo_test("SyncTester", GameConfig.TEAM_RED, {}, false)
	_assert_eq(solo_err2, OK, "Sync build test starts solo cleanly")
	var sw: Node = chunked_scene.instantiate()
	sw.set("chunked_build", false)
	get_tree().root.add_child(sw)
	var waited2: int = 0
	while not bool(sw.get("_build_complete")) and waited2 < 3600:
		await get_tree().process_frame
		waited2 += 1
	_assert_true(bool(sw.get("_build_complete")), "Sync world build completes (frames=%d)" % waited2)
	_assert_eq(_resource_signature(sw), sig_chunked, "Sync and chunked builds produce identical resource IDs, positions and types")
	# Flow field: downstream directions follow each reach (main southward,
	# NW trib south-east, east trib south-west, island ring south on both
	# sides), with per-branch speeds.
	var flow_main: Dictionary = TerrainMath.get_flow_at(-42.0, -500.0)
	_assert_true((flow_main["dir"] as Vector2).y > 0.9, "Main river flow points downstream (south)")
	_assert_eq(float(flow_main["speed"]), 0.9, "Main river flow speed is 0.9 m/s")
	var flow_nw: Dictionary = TerrainMath.get_flow_at(-228.0, -200.0)
	_assert_true((flow_nw["dir"] as Vector2).x > 0.6 and (flow_nw["dir"] as Vector2).y > 0.4, "NW tributary flow points south-east downstream")
	_assert_eq(float(flow_nw["speed"]), 0.6, "Tributary flow speed is 0.6 m/s")
	var flow_east: Dictionary = TerrainMath.get_flow_at(250.0, 11.0)
	_assert_true((flow_east["dir"] as Vector2).x < -0.4 and (flow_east["dir"] as Vector2).y > 0.5, "East tributary flow points south-west downstream")
	var flow_ring_e: Dictionary = TerrainMath.get_flow_at(48.0, 60.0)
	_assert_true((flow_ring_e["dir"] as Vector2).y > 0.9, "Island ring east side flows south")
	_assert_eq(float(flow_ring_e["speed"]), 0.4, "Ring flow speed is 0.4 m/s")
	var flow_ring_w: Dictionary = TerrainMath.get_flow_at(-48.0, 60.0)
	_assert_true((flow_ring_w["dir"] as Vector2).y > 0.9, "Island ring west side flows south")
	_assert_true(absf(float(TerrainMath.get_flow_at(14.0, 136.0)["across"])) < 2.0, "Flow across is ~0 on the south reach centerline")
	# Water reflection setup: no static VRAM-heavy ReflectionProbes; shader
	# quality and SSR track the water tier through the settings signal.
	var probe_count: int = 0
	var node_stack: Array[Node] = [sw]
	while not node_stack.is_empty():
		var cur: Node = node_stack.pop_back()
		if cur is ReflectionProbe:
			probe_count += 1
		for child_node in cur.get_children():
			node_stack.append(child_node)
	_assert_eq(probe_count, 0, "World spawns no static VRAM-heavy ReflectionProbes")
	var water_env: Environment = sw.get("_world_env_res")
	var water_mat: ShaderMaterial = sw.get("_water_mat")
	var orig_water_setting: int = GraphicsManager.get_setting("water")
	GraphicsManager.set_setting("water", GraphicsManager.QUALITY_LOW, false)
	_assert_true(not water_env.ssr_enabled, "SSR stays off on Low water tier")
	_assert_eq(int(water_mat.get_shader_parameter("quality_level")), GraphicsManager.QUALITY_LOW, "Water shader quality_level tracks Low tier")
	GraphicsManager.set_setting("water", GraphicsManager.QUALITY_MEDIUM, false)
	_assert_true(not water_env.ssr_enabled, "SSR stays off on Medium water tier")
	_assert_eq(int(water_mat.get_shader_parameter("quality_level")), GraphicsManager.QUALITY_MEDIUM, "Water shader quality_level tracks Medium tier")
	GraphicsManager.set_setting("water", GraphicsManager.QUALITY_HIGH, false)
	_assert_true(water_env.ssr_enabled, "SSR turns on at High water tier")
	_assert_eq(int(water_mat.get_shader_parameter("quality_level")), GraphicsManager.QUALITY_HIGH, "Water shader quality_level tracks High tier")
	GraphicsManager.set_setting("water", orig_water_setting, false)
	sw.queue_free()
	await get_tree().process_frame
	NetworkManager.leave_game()


func _resource_signature(w: Node) -> String:
	var nodes: Dictionary = w.get("resource_nodes")
	var uids: Array = nodes.keys()
	uids.sort()
	var parts: Array[String] = []
	for uid in uids:
		var n: Node = nodes[uid]
		var p: Vector3 = n.global_position
		parts.append("%s|%s|%.3f,%.3f,%.3f" % [uid, String(n.get("resource_type")), p.x, p.y, p.z])
	return "\n".join(parts)


func _test_world_territory_building_combat_scoring() -> void:
	var world_scene := load("res://scenes/world.tscn") as PackedScene
	var world: World = world_scene.instantiate()
	get_tree().root.add_child(world)
	await get_tree().process_frame

	_assert_eq(world.territory_nodes.size(), 5, "World initializes exactly 5 strategic TerritoryNodes")
	_assert_true(not ("_tp_grant_accum" in world), "Passive 45-second TP timer removed from World")
	_assert_true(absf(world.time_remaining - 3600.0) < 0.01, "World initializes default time_remaining to 1 hour (3600.0s)")

	# 1. Territory Node claim & 2x steal rule
	var citadel: TerritoryNode = world.territory_nodes["citadel"] # 12 stone base
	var red_inv := GameConfig.create_empty_inventory()
	red_inv["stone"] = 11
	var fail_claim := citadel.try_claim(GameConfig.TEAM_RED, red_inv)
	_assert_true(not fail_claim["ok"], "Neutral node claim rejected with < base_cost (11 < 12)")

	red_inv["stone"] = 12
	var ok_claim := citadel.try_claim(GameConfig.TEAM_RED, red_inv)
	_assert_true(ok_claim["ok"] and citadel.owner_team == GameConfig.TEAM_RED, "Neutral node claim succeeds at base_cost (12)")
	_assert_eq(int(red_inv["stone"]), 0, "Neutral claim deducts exact base_cost")

	var blue_inv := GameConfig.create_empty_inventory()
	blue_inv["stone"] = 12
	var fail_steal := citadel.try_claim(GameConfig.TEAM_BLUE, blue_inv)
	_assert_true(not fail_steal["ok"], "Enemy steal rejected with only 1x base_cost (12 < 24)")

	blue_inv["stone"] = 25
	var ok_steal := citadel.try_claim(GameConfig.TEAM_BLUE, blue_inv)
	_assert_true(ok_steal["ok"] and citadel.owner_team == GameConfig.TEAM_BLUE, "Enemy steal succeeds at 2x base_cost (24) and flips ownership")
	_assert_eq(int(blue_inv["stone"]), 1, "Enemy steal deducts 2x base_cost (24)")

	# 2. Perimeter building enforcement
	var unlocked := ["stone_tools", "wood_palisade", "bronze_smelter", "reinforced_wall"]
	blue_inv["wood"] = 20
	blue_inv["stone"] = 20

	var outside_res := world.try_place_structure(GameConfig.TEAM_BLUE, blue_inv, unlocked, "wood_palisade", Vector3(25.0, 0.0, 60.0), 0.0)
	_assert_true(not outside_res["ok"], "Building rejected outside 14m perimeter")

	var water_res := world.try_place_structure(GameConfig.TEAM_BLUE, blue_inv, unlocked, "wood_palisade", Vector3(-48.0, 0.0, 60.0), 0.0)
	_assert_true(not water_res["ok"], "Building rejected inside river water")

	var enemy_node_res := world.try_place_structure(GameConfig.TEAM_RED, red_inv, unlocked, "wood_palisade", Vector3(6.0, 0.0, 60.0), 0.0)
	_assert_true(not enemy_node_res["ok"], "Building rejected inside enemy-owned node perimeter")

	var valid_wall := world.try_place_structure(GameConfig.TEAM_BLUE, blue_inv, unlocked, "wood_palisade", Vector3(7.0, 0.0, 60.0), 0.0)
	_assert_true(valid_wall["ok"], "Building succeeds inside allied 14m perimeter")
	_assert_eq(int(blue_inv["wood"]), 14, "Building deducts 6 wood")
	var masonry_unlocked := ["stone_tools", "wood_palisade", "masonry"]
	var masonry_wall := world.try_place_structure(GameConfig.TEAM_BLUE, blue_inv, masonry_unlocked, "wood_palisade", Vector3(9.5, 0.0, 60.0), 0.0)
	_assert_true(masonry_wall["ok"] and (masonry_wall["structure"] as Structure).max_hp == 230, "Masonry Tier 1 perk adds +50 Max HP to placed Wood Palisade (180 -> 230)")

	# 3. Smelting & Combat/Siege
	var smelter_stats: Dictionary = TechTree.get_structure_stats("smelter")
	_assert_true(str(smelter_stats.get("hotkey", "")) == "6" and str(smelter_stats.get("desc", "")) != "" and smelter_stats.get("cost", {}) == {"stone": 8, "wood": 2}, "Smelter STRUCTURE_DATA defines hotkey '6', desc, and 8 Stone + 2 Wood cost")

	var smelter_res := world.try_place_structure(GameConfig.TEAM_BLUE, blue_inv, unlocked, "smelter", Vector3(-6.0, 0.0, 60.0), 0.0)
	_assert_true(smelter_res["ok"], "Smelter placed inside allied 14m perimeter")

	# Base Camp / Village smelter placement rules (BUG-020)
	var red_smelt_inv := GameConfig.create_empty_inventory()
	red_smelt_inv["stone"] = 20
	red_smelt_inv["wood"] = 10
	red_smelt_inv["copper"] = 2
	red_smelt_inv["tin"] = 1
	var red_pad_reject := world.try_place_structure(GameConfig.TEAM_RED, red_smelt_inv, unlocked, "smelter", Vector3(-GameConfig.CAMP_X, 0.0, GameConfig.CAMP_Z), 0.0)
	_assert_true(not red_pad_reject["ok"], "Stone Smelter rejected directly on own stone spawn pad")
	var red_enemy_reject := world.try_place_structure(GameConfig.TEAM_RED, red_smelt_inv, unlocked, "smelter", Vector3(GameConfig.CAMP_X + 10.0, 0.0, GameConfig.CAMP_Z), 0.0)
	_assert_true(not red_enemy_reject["ok"], "Stone Smelter rejected inside enemy Base Camp / Village")
	var red_wall_base_reject := world.try_place_structure(GameConfig.TEAM_RED, red_smelt_inv, unlocked, "wood_palisade", Vector3(-GameConfig.CAMP_X - 10.0, 0.0, GameConfig.CAMP_Z), 0.0)
	_assert_true(not red_wall_base_reject["ok"], "Wood Palisade remains rejected at own Base Camp (node rings only)")
	var red_base_smelter := world.try_place_structure(GameConfig.TEAM_RED, red_smelt_inv, unlocked, "smelter", Vector3(-GameConfig.CAMP_X - 10.0, 0.0, GameConfig.CAMP_Z), 0.0)
	_assert_true(red_base_smelter["ok"] and (red_base_smelter["structure"] as Structure).linked_node_id == "base_red", "Stone Smelter placed at Crimson Base Camp / Village with linked_node_id=base_red")
	_assert_true(int(red_smelt_inv["stone"]) == 12 and int(red_smelt_inv["wood"]) == 8, "Base Camp Stone Smelter deducts 8 Stone + 2 Wood")
	var red_base_smelt := world.try_smelt_bronze(GameConfig.TEAM_RED, red_smelt_inv, Vector3(-GameConfig.CAMP_X - 9.0, 0.0, GameConfig.CAMP_Z))
	_assert_true(red_base_smelt["ok"] and int(red_smelt_inv["bronze"]) == 2, "Smelting Bronze succeeds within 6m of Base Camp Stone Smelter")

	var blue_base_inv := GameConfig.create_empty_inventory()
	blue_base_inv["stone"] = 10
	blue_base_inv["wood"] = 4
	var blue_base_smelter := world.try_place_structure(GameConfig.TEAM_BLUE, blue_base_inv, unlocked, "smelter", Vector3(GameConfig.CAMP_X + 10.0, 0.0, GameConfig.CAMP_Z), 0.0)
	_assert_true(blue_base_smelter["ok"] and (blue_base_smelter["structure"] as Structure).linked_node_id == "base_blue", "Stone Smelter placed at Cobalt Base Camp / Village with linked_node_id=base_blue")

	blue_inv["copper"] = 2
	blue_inv["tin"] = 1
	var smelt_far := world.try_smelt_bronze(GameConfig.TEAM_BLUE, blue_inv, Vector3(40.0, 0.0, 60.0))
	_assert_true(not smelt_far["ok"], "Smelting rejected when far from allied Smelter")

	var smelt_near := world.try_smelt_bronze(GameConfig.TEAM_BLUE, blue_inv, Vector3(-5.0, 0.0, 60.0))
	_assert_true(smelt_near["ok"] and int(blue_inv["bronze"]) == 2, "Smelting 2 Copper + 1 Tin -> 2 Bronze succeeds near Smelter")

	var wall_uid: String = valid_wall["uid"]
	_assert_true(not world.apply_damage_to_structure(wall_uid, 100), "Wood Palisade survives 100 damage (180 max HP)")
	_assert_true(world.apply_damage_to_structure(wall_uid, 100), "Wood Palisade destroyed when HP hits 0")

	AudioManager.clear_combat_music()
	var target_p: Player = world.players[1]
	target_p.equipped_armor = "bronze_armor" # 50% reduction
	target_p.hp = 100
	world.apply_damage_to_player(1, 40, 1)
	_assert_eq(target_p.hp, 80, "Bronze Armor reduces 40 raw damage to 20 (50% mitigation)")
	_assert_true(AudioManager.is_in_combat_music(), "Player damage activates dynamic combat music")
	AudioManager.clear_combat_music()

	# Base Villages (Age 1 ambient kit behind Crimson & Cobalt spawn pads)
	_assert_true(world.base_villages.has(GameConfig.TEAM_RED) and world.base_villages.has(GameConfig.TEAM_BLUE), "Both Crimson and Cobalt base villages instantiated")
	var red_v: BaseVillage = world.base_villages[GameConfig.TEAM_RED]
	var blue_v: BaseVillage = world.base_villages[GameConfig.TEAM_BLUE]
	_assert_true(red_v.current_age == 1 and blue_v.current_age == 1, "Both base villages start at Age 1")
	var req_keys := ["round_hut", "longhouse", "cottage", "stall", "palisade", "campfire", "drying_rack", "firewood", "clay_pots"]
	var all_keys_ok: bool = true
	for k: String in req_keys:
		if not red_v.has_piece_key(k) or not blue_v.has_piece_key(k):
			all_keys_ok = false
	_assert_true(all_keys_ok, "Both base villages contain all 9 Age 1 model types")
	_assert_true(red_v.get_collider_count() >= 16 and blue_v.get_collider_count() >= 16, "Both base villages have building/palisade collision bodies")
	var red_acc := red_v.get_accent_color()
	var blue_acc := blue_v.get_accent_color()
	_assert_true(red_acc.r > red_acc.b and blue_acc.b > blue_acc.r, "Base village TeamAccent tints Crimson red and Cobalt blue")
	var village_tree_hits: int = 0
	if world.forest_ecosystem != null:
		for tr: Dictionary in world.forest_ecosystem.layer1_trees:
			var tp: Vector3 = tr["pos"]
			if World.is_inside_camp_village(tp.x, tp.z, 0.0):
				village_tree_hits += 1
		for tr: Dictionary in world.forest_ecosystem.layer2_trees:
			var tp: Vector3 = tr["pos"]
			if World.is_inside_camp_village(tp.x, tp.z, 0.0):
				village_tree_hits += 1
	_assert_eq(village_tree_hits, 0, "Zero Layer 1/2 harvestable trees spawn inside base village clearings")

	# 24-Hour Time-of-Day Cycle (Noon -> Sunset -> Midnight -> Sunrise -> Noon)
	_assert_true(absf(world.time_of_day_hours - 12.0) < 0.01 and world.get_time_of_day_label() == "12:00 PM" and not world.is_night_time(), "Match starts at 12:00 PM Noon in daytime")
	_assert_true(absf(World.compute_time_of_day_hours(3600.0, 3600.0) - 12.0) < 0.001, "1h match: 3600s left -> 12:00 PM")
	_assert_true(absf(World.compute_time_of_day_hours(2700.0, 3600.0) - 18.0) < 0.001, "1h match: 2700s left -> 6:00 PM")
	_assert_true(absf(World.compute_time_of_day_hours(1800.0, 3600.0) - 0.0) < 0.001, "1h match: 1800s left -> 12:00 AM")
	_assert_true(absf(World.compute_time_of_day_hours(900.0, 3600.0) - 6.0) < 0.001, "1h match: 900s left -> 6:00 AM")
	_assert_true(absf(World.compute_time_of_day_hours(0.0, 3600.0) - 12.0) < 0.001, "1h match: 0s left -> 12:00 PM")
	_assert_true(absf(World.compute_time_of_day_hours(900.0, 1800.0) - 0.0) < 0.001, "30m match scales cleanly: 900s left -> 12:00 AM")

	world.set_time_of_day_hours(12.0, true)
	var noon_fire_energy: float = red_v._fire_light.light_energy if red_v._fire_light != null else 0.0
	var noon_brazier_energy: float = world._camp_brazier_lights[0].light_energy if world._camp_brazier_lights.size() > 0 else 0.0
	_assert_true(world._sun_light.light_energy > 2.0 and world._sun_light.basis.z.y > 0.5, "Noon sun shines strongly downward from above")
	_assert_true(float(world._sky_mat.get_shader_parameter("star_intensity")) < 0.05, "Noon sky hides night stars")

	world.set_time_of_day_hours(18.0, true)
	var sunset_h: Color = world._sky_mat.get_shader_parameter("sky_horizon_color")
	_assert_true(sunset_h.r > sunset_h.b and world.get_time_of_day_label() == "6:00 PM", "Sunset (6:00 PM) produces warm amber horizon")

	world.set_time_of_day_hours(0.0, true)
	var mid_fire_energy: float = red_v._fire_light.light_energy if red_v._fire_light != null else 0.0
	var mid_brazier_energy: float = world._camp_brazier_lights[0].light_energy if world._camp_brazier_lights.size() > 0 else 0.0
	_assert_true(world.is_night_time() and world.get_time_of_day_label() == "12:00 AM", "Midnight reports night state and 12:00 AM label")
	_assert_true(world._sun_light.basis.z.y > 0.4 and world._sun_light.light_energy >= 0.30 and world._sun_light.light_energy <= 0.70, "Midnight moon shines downward from above with readable intensity")
	_assert_true(float(world._sky_mat.get_shader_parameter("star_intensity")) > 0.8 and float(world._sky_mat.get_shader_parameter("moon_visibility")) > 0.7, "Midnight sky enables stars and moon disc")
	_assert_true(mid_fire_energy > noon_fire_energy and mid_brazier_energy > noon_brazier_energy, "Campfire and spawn braziers brighten at night")
	if world.hud != null and world.hud._clock_lbl != null:
		_assert_eq(world.hud._clock_lbl.text, "12:00 AM", "HUD clock displays 12:00 AM at midnight")

	world.set_time_of_day_hours(6.0, true)
	var sunrise_h: Color = world._sky_mat.get_shader_parameter("sky_horizon_color")
	_assert_true(sunrise_h.r > sunrise_h.b and world.get_time_of_day_label() == "6:00 AM", "Sunrise (6:00 AM) produces warm golden horizon")

	world.set_time_of_day_hours(12.0, false)
	if world.hud != null:
		_assert_true(world.hud._clock_lbl != null and world.hud._clock_lbl.text == "12:00 PM", "HUD clock restores to 12:00 PM at noon")
		_assert_true(world.hud._score_red_lbl.text == "CRIMSON  0" and world.hud._score_blue_lbl.text == "COBALT  0", "HUD score labels start at plain 0 without /300 cap")
		world.hud.refresh_match_bar({GameConfig.TEAM_RED: 12, GameConfig.TEAM_BLUE: 7}, world.time_remaining, world.territory_nodes)
		_assert_true(world.hud._score_red_lbl.text == "CRIMSON  12" and world.hud._score_blue_lbl.text == "COBALT  7", "HUD score labels climb cleanly without /cap suffix")
		world.hud.refresh_match_bar(world.scores, world.time_remaining, world.territory_nodes)
		_assert_true(world.hud._font_display != null and world.hud._font_body != null and world.hud._font_body_bold != null, "Stylized SIL OFL fonts (Cinzel + Alegreya Sans) loaded in HUD")
		_assert_eq(world.hud._hotbar_slots.size(), 7, "Stylized HUD renders 7 visual icon hotbar slots")
		_assert_eq(world.hud._hud_res_counts.size(), 10, "Stylized HUD renders 10 iconized resource counters")
		_assert_eq(world.hud._node_pills.size(), 5, "Stylized HUD renders 5 diamond territory node crests")
		if world.local_player != null:
			world.local_player.active_slot = 4
			world.hud.refresh_hotbar(world.local_player)
			var active_p: PanelContainer = world.hud._hotbar_slots[4]["panel"]
			var idle_p: PanelContainer = world.hud._hotbar_slots[0]["panel"]
			_assert_true(active_p.get_theme_stylebox("panel") == world.hud._slot_style_active and idle_p.get_theme_stylebox("panel") == world.hud._slot_style_normal, "refresh_hotbar applies burnished gold active stylebox to active slot")
			world.local_player.active_slot = 0
			world.hud.refresh_hotbar(world.local_player)

	# Elimination awards kill XP (120 XP -> Lv.1->2 +1 TP + 20 XP remainder)
	target_p.level = 1
	target_p.xp = 0
	target_p.tech_points = 2
	target_p.is_dead = false
	target_p.hp = 10
	target_p.equipped_armor = "none"
	world.apply_damage_to_player(1, 50, 1)
	_assert_true(target_p.level == 2 and target_p.xp == 20 and target_p.tech_points == 3, "Enemy elimination grants 120 XP (Lv.1->2, +1 TP, 20 XP remainder)")

	# 4. Scoring & Win Condition (Point Cap + Timer Expiry)
	_assert_eq(GameConfig.DEFAULT_POINT_CAP, 5000, "GameConfig.DEFAULT_POINT_CAP is 5000")
	_assert_eq(world.point_cap, 5000, "World initializes default point_cap to 5000")
	world.point_cap = 3
	world.scores = {GameConfig.TEAM_RED: 0, GameConfig.TEAM_BLUE: 0}
	world.match_over = false
	world.winner_team = GameConfig.TEAM_NONE
	# Blue currently owns citadel (1 node -> +1 pt/sec)
	world.step_scoring_tick(1.0)
	_assert_eq(int(world.scores[GameConfig.TEAM_BLUE]), 1, "1 owned node awards +1 point per second")
	world.step_scoring_tick(1.0)
	world.step_scoring_tick(1.0)
	_assert_true(world.match_over and world.winner_team == GameConfig.TEAM_BLUE, "Reaching point_cap ends match with owning team as winner")

	# Timer expiry win check
	world.point_cap = 500
	world.match_over = false
	world.winner_team = GameConfig.TEAM_NONE
	world.scores = {GameConfig.TEAM_RED: 45, GameConfig.TEAM_BLUE: 30}
	world.time_remaining = 0.5
	world.step_scoring_tick(1.0)
	_assert_true(world.match_over and world.winner_team == GameConfig.TEAM_RED, "Timer expiry awards win to higher-scoring team")

	world.queue_free()
	await get_tree().process_frame


func _test_texture_compression_policy() -> void:
	# Future-proofing: every 3D texture under terrain/models/textures must
	# stay VRAM-compressed (compress/mode=2). New textures added later fail
	# here until their .import is set, instead of silently bloating the
	# build. Icons/UI under assets/icons and assets/ui are excluded by
	# design (crisp HUD text/sprites, negligible size).
	var roots: Array[String] = ["res://assets/terrain", "res://assets/models", "res://assets/textures"]
	var checked: int = 0
	var stack: Array[String] = []
	stack.append_array(roots)
	while not stack.is_empty():
		var dir_path: String = stack.pop_back()
		var dir := DirAccess.open(dir_path)
		_assert_true(dir != null, "Texture policy can open " + dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var entry: String = dir.get_next()
		while entry != "":
			var full: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				stack.append(full)
			elif entry.ends_with(".png.import"):
				checked += 1
				var text: String = FileAccess.get_file_as_string(full)
				_assert_true(text.contains("compress/mode=2"), "VRAM compressed texture import: " + full)
				# Packed Terrain3D normals store roughness in alpha, so they
				# must NOT use two-channel normal compression (it discards
				# alpha): compress/normal_map=2 keeps full RGBA VRAM data.
				# Conventional normal maps (constant alpha) keep BC5-style
				# two-channel compression via normal_map=1.
				var is_packed_terrain: bool = full.begins_with("res://assets/terrain/textures/t3d_") and "normal" in entry.to_lower()
				var want_normal: String = "compress/normal_map=2" if is_packed_terrain else ("compress/normal_map=1" if "normal" in entry.to_lower() else "compress/normal_map=0")
				_assert_true(text.contains(want_normal), "Normal-map flag matches texture kind: " + full)
			entry = dir.get_next()
		dir.list_dir_end()
	_assert_true(checked >= 250, "Texture policy checked the asset set (%d imports)" % checked)
	# Behavioral coverage: the imported packed terrain textures must keep
	# their alpha data (roughness in normal alpha, height in albedo alpha)
	# after VRAM compression. Import-string checks alone cannot catch a
	# compressor that silently drops a channel, so decompress and compare
	# sampled alpha against the source PNGs.
	for mat_name: String in ["grass", "dirt", "forest", "riverbed", "rock"]:
		for kind: String in ["normal", "albedo"]:
			var rel := "assets/terrain/textures/t3d_%s_%s.png" % [mat_name, kind]
			var src := Image.new()
			_assert_eq(src.load(ProjectSettings.globalize_path("res://" + rel)), OK, "Source PNG loads for alpha compare: " + rel)
			var tex := load("res://" + rel) as Texture2D
			_assert_true(tex != null, "Imported texture loads: " + rel)
			if tex == null:
				continue
			var img: Image = tex.get_image()
			if img.is_compressed():
				img.decompress()
			_assert_eq(img.get_width(), src.get_width(), "Imported width matches source: " + rel)
			var a_min: float = 1.0
			var a_max: float = 0.0
			var diff_sum: float = 0.0
			var diff_max: float = 0.0
			var diff_n: int = 0
			for yy in range(0, src.get_height(), 16):
				for xx in range(0, src.get_width(), 16):
					var sa: float = src.get_pixel(xx, yy).a
					var ia: float = img.get_pixel(xx, yy).a
					a_min = minf(a_min, ia)
					a_max = maxf(a_max, ia)
					var d: float = absf(sa - ia)
					diff_sum += d
					diff_max = maxf(diff_max, d)
					diff_n += 1
			_assert_true(a_max - a_min > 0.08, "Imported alpha varies (packed channel kept): %s range=%.3f" % [rel, a_max - a_min])
			_assert_true(diff_sum / float(maxi(1, diff_n)) < 0.03, "Imported alpha matches source on average: %s" % rel)
			_assert_true(diff_max < 0.15, "Imported alpha matches source within tolerance: %s maxdiff=%.3f" % [rel, diff_max])


func _test_mining() -> void:
	for tool in ["stone_pickaxe", "bronze_pickaxe", "stone_axe", "bronze_axe", "hands"]:
		_assert_eq(TechTree.can_tool_harvest_node(tool, "iron").ok, tool == "bronze_pickaxe", tool + " iron permission")
	for mineral in ["stone", "copper", "tin"]:
		_assert_true(bool(TechTree.can_tool_harvest_node("stone_pickaxe", mineral).ok), "Stone pickaxe keeps access to " + mineral)
	for kind in ["stone", "copper", "tin", "iron", "outcrop"]:
		var mineral: String = "stone" if kind == "outcrop" else kind
		var rock := ResourceNode.new()
		rock.setup("test", mineral, Vector3.ZERO, 0.0, "outcrop" if kind == "outcrop" else "")
		add_child(rock)
		var fx = rock._fracture
		_assert_eq(rock.apply_harvest(rock.hp - 1).amount, 2, kind + " normal yield")
		_assert_true(not fx.cracks[0].visible and not rock.depleted, kind + " intact until final hit")
		var result := rock.apply_harvest(1, 2)
		_assert_true(result.resource == mineral and result.amount == 6, kind + " bronze finishing yield")
		var tween: Tween = fx.sequence
		rock.set_depleted_state(true, 0)
		_assert_true(tween == fx.sequence and rock._collider.disabled and fx.cracks[0].visible, kind + " single fracture on sync")
		_assert_eq(rock.apply_harvest(1).amount, 0, kind + " no repeat payout")
		tween.custom_step(1.0)
		_assert_true(fx.halves[1].position.x - fx.halves[0].position.x > 0.5 and fx.model.visible, kind + " split")
		tween.custom_step(1.0)
		_assert_true(not fx.model.visible and fx.fragments.is_empty(), kind + " debris cleared")
		rock._process(ResourceNode.RESPAWN_SECONDS + 1.0)
		_assert_true(rock.hp == rock.max_hp and not rock._collider.disabled and fx.model.visible, kind + " respawn")
		rock.set_depleted_state(true, 0)
		fx.sequence.custom_step(0.6)
		rock.set_depleted_state(false, rock.max_hp)
		_assert_true(fx.fragments.is_empty() and fx.halves[0].transform == Transform3D.IDENTITY and not fx.cracks[0].visible, kind + " early restore")
		rock.free()


func _check_deposit_seeds(world: World) -> void:
	const QUOTAS := {"stone": 24, "copper": 12, "tin": 8, "bush": 14, "iron": 6}
	var rng := RandomNumberGenerator.new()
	for index in 100:
		var seed_id := 90210 + index * 7919
		rng.seed = seed_id
		var plan := world._plan_mineral_deposits(rng)
		rng.seed = seed_id
		var same := plan == world._plan_mineral_deposits(rng)
		var counts := {}
		var centers: Array[Vector2] = []
		var valid := true
		var nodes := 0
		for dep in plan:
			var c: Vector2 = dep.center2d
			counts[dep.type] = counts.get(dep.type, 0) + 1
			valid = valid and maxf(absf(c.x), absf(c.y)) <= 470.0
			for other in centers:
				valid = valid and c.distance_to(other) >= 52.0
			centers.append(c)
			if dep.type == "bush":
				valid = valid and dep["size"] == 1 and TerrainMath.get_forest_density(c.x, c.y) >= 0.25
			valid = valid and dep.positions.size() == dep["size"] and dep.positions[0] == dep.center
			for pos: Vector3 in dep.positions:
				nodes += 1
				valid = valid and world._is_valid_mineral_spot(pos.x, pos.z)
				valid = valid and is_equal_approx(pos.y, world.get_terrain_height(pos.x, pos.z))
		print("PLAN,", seed_id, ",", nodes, ",", same, ",", valid, ",", counts)
		_assert_true(same and valid and counts == QUOTAS, "Deposit quotas, repeatability, terrain and separation seed %d" % seed_id)
