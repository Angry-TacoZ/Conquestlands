extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var gc = root.get_node("GameConfig")
	gc.automated_test_mode = true
	var nm = root.get_node("NetworkManager")
	nm.start_solo_test("Perf", gc.TEAM_RED, {}, false)
	var world = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var t0 := Time.get_ticks_usec()
	world.hud._map_view.bake_from_world(world)
	var bake_ms := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	world.force_refresh_clutter_around(Vector3(-400.0, 10.5, 0.0))
	var full_ms := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	world._update_clutter_streaming(Vector3(-368.0, 10.5, 0.0))
	var step_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("[PERF] map_bake_ms=%.1f full_clutter_refresh_ms=%.1f one_chunk_step_ms=%.1f" % [bake_ms, full_ms, step_ms])
	world.queue_free()
	await process_frame
	nm.leave_game()
	quit(0)
