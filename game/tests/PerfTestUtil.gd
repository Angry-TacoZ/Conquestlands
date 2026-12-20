extends RefCounted

## Shared helper for uncapped framerate benchmarking in test/capture scenes.
## Disables VSync and Engine.max_fps for the active test process without
## modifying gameplay defaults in project.godot or GraphicsManager.gd.


static func configure_background_test_window() -> void:
	var ml := Engine.get_main_loop() as SceneTree
	if ml != null and ml.root != null:
		var gc := ml.root.get_node_or_null("GameConfig")
		if gc != null:
			gc.set("automated_test_mode", true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)


static func uncap_framerate(tag: String) -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vsync_mode: int = DisplayServer.window_get_vsync_mode()
	print("[%s] Uncapped mode: vsync=%d (0=DISABLED) max_fps=%d" % [tag, vsync_mode, Engine.max_fps])


static func measure_steady_fps(
	tree: SceneTree,
	warmup_frames: int = 30,
	min_frames: int = 60,
	min_usec: int = 500000,
	max_usec: int = 2000000
) -> Dictionary:
	for _w in range(warmup_frames):
		await tree.process_frame

	var deltas: Array[int] = []
	var t0: int = Time.get_ticks_usec()
	var prev: int = t0
	while true:
		await tree.process_frame
		var now: int = Time.get_ticks_usec()
		deltas.append(now - prev)
		prev = now
		var elapsed: int = now - t0
		if (deltas.size() >= min_frames and elapsed >= min_usec) or elapsed >= max_usec:
			break

	var n: int = maxi(deltas.size(), 1)
	var avg_ms: float = float(prev - t0) / (1000.0 * float(n))
	var fps: float = 1000.0 / maxf(avg_ms, 0.001)

	var sorted: Array[int] = deltas.duplicate()
	sorted.sort()
	var p95_idx: int = clampi(int(floor(float(sorted.size() - 1) * 0.95)), 0, sorted.size() - 1)
	var p95_ms: float = float(sorted[p95_idx]) / 1000.0

	const MIB: float = 1048576.0
	var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vram_mb: float = float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / MIB
	var tex_mb: float = float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / MIB
	var buf_mb: float = float(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) / MIB

	return {
		"fps": fps,
		"avg_ms": avg_ms,
		"p95_ms": p95_ms,
		"frames": deltas.size(),
		"draws": draws,
		"prims": prims,
		"vram_mb": vram_mb,
		"tex_mb": tex_mb,
		"buf_mb": buf_mb,
	}
