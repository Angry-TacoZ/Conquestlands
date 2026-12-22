extends World
## Two headless processes. Use the real authority RPC and unmodified 35 s timers.
var host: bool
var elapsed := 0.0
var stage := 0

func _ready() -> void:
	host = OS.get_cmdline_user_args().has("host")
	_resources_root = Node3D.new()
	add_child(_resources_root)
	for kind in GameConfig.MINERALS:
		var node := ResourceNode.new()
		node.setup(kind, kind, Vector3(resource_nodes.size() * 5, 0, 0))
		_resources_root.add_child(node)
		resource_nodes[kind] = node
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("127.0.0.1")
	var err := peer.create_server(7876, 1) if host else peer.create_client("127.0.0.1", 7876)
	if err != OK:
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer

func _process(dt: float) -> void:
	elapsed += dt
	if elapsed > 50.0:
		push_error("Timed out at mining sync stage %d" % stage)
		get_tree().quit(1)
		return
	if stage == 0:
		if host and multiplayer.get_peers().size() == 1:
			for node: ResourceNode in resource_nodes.values():
				node.apply_harvest(node.hp)
				sync_resource_node.rpc(node.node_uid, true, 0)
		if not resource_nodes.iron.depleted:
			return
		elapsed = 0.0
		stage = 1
	if stage == 1 and elapsed > 0.9:
		_check(true, true)
	elif stage == 2 and elapsed > 2.0:
		_check(true, false)
	elif stage == 3 and elapsed > ResourceNode.RESPAWN_SECONDS + 0.5:
		_check(false, true)
	elif stage == 4 and elapsed > ResourceNode.RESPAWN_SECONDS + (2.0 if host else 1.0):
		get_tree().quit()

func _check(depleted: bool, shown: bool) -> void:
	for node: ResourceNode in resource_nodes.values():
		var fx = node._fracture
		var ok := node.depleted == depleted and node._collider.disabled == depleted
		ok = ok and node.hp == (0 if depleted else node.max_hp) and fx.model.visible == shown
		if shown:
			ok = ok and (fx.halves[1].position.x > 0.25 if depleted else fx.halves[1].transform == Transform3D.IDENTITY)
		if not ok:
			push_error("Unexpected %s at stage %d" % [node.resource_type, stage])
			get_tree().quit(1)
			return
	print("PASS ", "host" if host else "client", " stage=", stage, " depleted=", depleted, " visible=", shown, " kinds=", resource_nodes.keys())
	stage += 1
