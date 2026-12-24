extends Node

signal lobby_updated
signal connection_succeeded
signal connection_failed(reason: String)
signal server_disconnected
signal match_started

var players: Dictionary = {} # peer_id: int -> {name: String, team: int, gender: String, ready: bool}
var match_settings: Dictionary = {
	"mode": "1v1",
	"point_cap": GameConfig.DEFAULT_POINT_CAP,
	"match_duration_sec": GameConfig.DEFAULT_MATCH_DURATION_SEC,
}
var is_match_running: bool = false
var is_solo_test: bool = false
var local_player_name: String = "Survivor"
var local_player_gender: String = "male"

# Automated CLI loopback test state
var autotest_mp: bool = false
var _autohost_port: int = -1
var _autojoin_ip: String = ""
var _autojoin_port: int = -1
var _autotest_timer: float = 0.0
var _autotest_world_timer: float = 0.0
var _autotest_started_match: bool = false


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_parse_cli_args()


func _parse_cli_args() -> void:
	var args: PackedStringArray = OS.get_cmdline_args()
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var all_args: Array[String] = []
	for a in args:
		all_args.append(a)
	for a in user_args:
		all_args.append(a)

	var i: int = 0
	while i < all_args.size():
		var arg := all_args[i]
		if arg == "--autotest-mp":
			autotest_mp = true
		elif arg == "--autohost" and i + 1 < all_args.size():
			_autohost_port = int(all_args[i + 1])
			i += 1
		elif arg == "--autojoin" and i + 2 < all_args.size():
			_autojoin_ip = all_args[i + 1]
			_autojoin_port = int(all_args[i + 2])
			i += 2
		i += 1

	if _autohost_port > 0:
		call_deferred("_run_autohost")
	elif _autojoin_ip != "" and _autojoin_port > 0:
		call_deferred("_run_autojoin")


func _run_autohost() -> void:
	var err := host_game(_autohost_port, "HostBot", {"mode": "1v1", "point_cap": 100, "match_duration_sec": 300.0})
	print("[AUTOTEST-HOST] host_game(", _autohost_port, ") -> ", err)
	if err != OK:
		get_tree().quit(2)


func _run_autojoin() -> void:
	await get_tree().create_timer(0.5).timeout
	var err := join_game(_autojoin_ip, _autojoin_port, "ClientBot")
	print("[AUTOTEST-CLIENT] join_game(", _autojoin_ip, ":", _autojoin_port, ") -> ", err)
	if err != OK:
		get_tree().quit(3)


func _process(delta: float) -> void:
	if not autotest_mp:
		return
	_autotest_timer += delta
	var in_world := is_match_running and get_tree().current_scene != null and get_tree().current_scene.name == "World"
	if in_world:
		_autotest_world_timer += delta
	if is_host():
		if not _autotest_started_match and players.size() >= 2:
			_autotest_started_match = true
			print("[AUTOTEST-HOST] 2 peers registered: ", players.keys(), " -> starting match")
			start_match()
		if in_world and _autotest_world_timer > 3.0:
			print("[AUTOTEST-HOST] PASS: world loaded with 2 players")
			get_tree().quit(0)
	else:
		if in_world and _autotest_world_timer > 0.8:
			print("[AUTOTEST-CLIENT] PASS: world loaded with peer ", multiplayer.get_unique_id())
			get_tree().quit(0)
	if _autotest_timer > 18.0:
		printerr("[AUTOTEST] TIMEOUT waiting for multiplayer handshake/world")
		get_tree().quit(4)


func get_local_ipv4_addresses() -> PackedStringArray:
	var ips: PackedStringArray = []
	for addr in IP.get_local_addresses():
		if addr.contains(".") and not addr.begins_with("127.") and not addr.begins_with("169.254."):
			if not ips.has(addr):
				ips.append(addr)
	return ips


func is_host() -> bool:
	return multiplayer.has_multiplayer_peer() and multiplayer.is_server()


static func sanitize_gender(g: String) -> String:
	return "female" if g.strip_edges().to_lower() == "female" else "male"


func host_game(port: int, player_name: String, settings: Dictionary = {}) -> Error:
	leave_game()
	local_player_name = player_name.strip_edges()
	if local_player_name.is_empty():
		local_player_name = "Host"
	for k in settings:
		match_settings[k] = settings[k]

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, GameConfig.MAX_PLAYERS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	players.clear()
	players[1] = {
		"name": local_player_name,
		"team": GameConfig.TEAM_RED,
		"gender": sanitize_gender(local_player_gender),
		"ready": true,
	}
	is_match_running = false
	lobby_updated.emit()
	return OK


func join_game(ip: String, port: int, player_name: String) -> Error:
	leave_game()
	local_player_name = player_name.strip_edges()
	if local_player_name.is_empty():
		local_player_name = "Survivor"

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip.strip_edges(), port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func start_solo_test(player_name: String, team: int, settings: Dictionary = {}, auto_start_match: bool = true, gender: String = "") -> Error:
	leave_game()
	local_player_name = player_name.strip_edges()
	if local_player_name.is_empty():
		local_player_name = "Survivor"
	if gender != "":
		local_player_gender = sanitize_gender(gender)
	for k in settings:
		match_settings[k] = settings[k]

	var chosen_team := GameConfig.TEAM_BLUE if team == GameConfig.TEAM_BLUE else GameConfig.TEAM_RED
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("127.0.0.1")
	var last_err: Error = ERR_CANT_CREATE
	for offset in range(16):
		var port := GameConfig.DEFAULT_PORT + offset
		last_err = peer.create_server(port, 1)
		if last_err == OK:
			break
	if last_err != OK:
		return last_err

	multiplayer.multiplayer_peer = peer
	is_solo_test = true
	players.clear()
	players[1] = {
		"name": local_player_name,
		"team": chosen_team,
		"gender": sanitize_gender(local_player_gender),
		"ready": true,
	}
	is_match_running = false
	lobby_updated.emit()
	if auto_start_match:
		start_match()
	return OK


func leave_game() -> void:
	if multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	players.clear()
	is_match_running = false
	is_solo_test = false
	lobby_updated.emit()


func _pick_balanced_team() -> int:
	var red_count: int = 0
	var blue_count: int = 0
	for pid in players:
		if int(players[pid].get("team", GameConfig.TEAM_NONE)) == GameConfig.TEAM_RED:
			red_count += 1
		elif int(players[pid].get("team", GameConfig.TEAM_NONE)) == GameConfig.TEAM_BLUE:
			blue_count += 1
	return GameConfig.TEAM_BLUE if blue_count <= red_count else GameConfig.TEAM_RED


func _on_peer_connected(id: int) -> void:
	if is_host() and is_match_running:
		# Late joiners during an active match aren't supported in prototype lobby
		multiplayer.multiplayer_peer.disconnect_peer(id)


func _on_peer_disconnected(id: int) -> void:
	if players.has(id):
		players.erase(id)
	if is_host():
		_broadcast_lobby()
	lobby_updated.emit()


func _on_connected_to_server() -> void:
	register_player.rpc_id(1, local_player_name, sanitize_gender(local_player_gender))
	connection_succeeded.emit()


func _on_connection_failed() -> void:
	leave_game()
	connection_failed.emit("Could not connect to host. Check IP, port, and firewall.")


func _on_server_disconnected() -> void:
	leave_game()
	server_disconnected.emit()
	if get_tree().current_scene and get_tree().current_scene.scene_file_path != "res://scenes/main_menu_live.tscn":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/main_menu_live.tscn")


@rpc("any_peer", "reliable")
func register_player(p_name: String, p_gender: String = "male") -> void:
	if not is_host():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	var clean_name := p_name.strip_edges().left(20)
	if clean_name.is_empty():
		clean_name = "Player %d" % sender_id
	players[sender_id] = {
		"name": clean_name,
		"team": _pick_balanced_team(),
		"gender": sanitize_gender(p_gender),
		"ready": true,
	}
	_broadcast_lobby()


@rpc("any_peer", "call_local", "reliable")
func request_toggle_gender() -> void:
	if not is_host():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	if not players.has(sender_id):
		return
	var cur: String = sanitize_gender(str(players[sender_id].get("gender", "male")))
	players[sender_id]["gender"] = "female" if cur == "male" else "male"
	_broadcast_lobby()


@rpc("any_peer", "call_local", "reliable")
func request_switch_team() -> void:
	if not is_host():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	if not players.has(sender_id):
		return
	var current_team: int = int(players[sender_id]["team"])
	players[sender_id]["team"] = GameConfig.TEAM_BLUE if current_team == GameConfig.TEAM_RED else GameConfig.TEAM_RED
	_broadcast_lobby()


func update_match_settings(settings: Dictionary) -> void:
	if not is_host():
		return
	for k in settings:
		match_settings[k] = settings[k]
	_broadcast_lobby()


func _broadcast_lobby() -> void:
	if not is_host():
		return
	sync_lobby.rpc(players, match_settings)
	lobby_updated.emit()


@rpc("authority", "call_local", "reliable")
func sync_lobby(new_players: Dictionary, new_settings: Dictionary) -> void:
	players = new_players.duplicate(true)
	match_settings = new_settings.duplicate(true)
	lobby_updated.emit()


func start_match() -> void:
	if not is_host() or is_match_running:
		return
	is_match_running = true
	# Per-round world seed: generated on the host and carried in
	# match_settings, so every peer re-plans identical randomized
	# mineral deposits when loading the world.
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.randomize()
	match_settings["world_seed"] = seed_rng.randi_range(1, 2147483646)
	match_settings["chunked_world_build"] = true
	start_match_rpc.rpc(players, match_settings)


@rpc("authority", "call_local", "reliable")
func start_match_rpc(final_players: Dictionary, final_settings: Dictionary) -> void:
	players = final_players.duplicate(true)
	match_settings = final_settings.duplicate(true)
	is_match_running = true
	match_started.emit()
	get_tree().change_scene_to_file("res://scenes/world.tscn")
