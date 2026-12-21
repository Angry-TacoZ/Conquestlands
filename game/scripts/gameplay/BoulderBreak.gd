extends RefCounted
## Local presentation only. ResourceNode owns HP, collision and the respawn timer.
const CRACK_TIME := 0.34
const SPLIT_TIME := 0.48
const HOLD_TIME := 0.53
const CLEAR_TIME := 0.32

const ORE_COLORS := {"iron": Color("92533c"), "tin": Color("c5e6ff"), "copper": Color("e98b4a")}

var kind: String
var model: Node3D
var halves: Array[Node3D] = []
var cracks: Array[Node3D] = []
var fragments: Array[MeshInstance3D] = []
var sequence: Tween
var broken := false


func _init(instance: Node3D, resource: String) -> void:
	kind = resource
	model = instance
	for suffix in ["left", "right"]:
		var half := model.find_child(kind + "_" + suffix, true, false) as Node3D
		halves.append(half)
		var crack := half.get_node(kind + "_cracks_" + suffix) as Node3D
		cracks.append(crack)
		crack.hide()


func set_broken(value: bool) -> void:
	# The local host sees both the harvest and its call_local RPC.
	if value == broken:
		return
	broken = value
	if sequence:
		sequence.kill()
	for crack in cracks:
		crack.visible = broken
	if not broken:
		_cleanup()
		for half in halves:
			half.transform = Transform3D.IDENTITY
		model.show()
		return
	sequence = model.create_tween()
	sequence.tween_method(_open, 0.0, 0.085, CRACK_TIME).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	sequence.tween_callback(_scatter)
	sequence.tween_method(_open, 0.085, 1.0, SPLIT_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	sequence.parallel().tween_method(_fly, 0.0, 1.0, SPLIT_TIME + 0.17)
	sequence.tween_interval(HOLD_TIME - 0.17)
	sequence.tween_method(_clear, 0.0, 1.0, CLEAR_TIME)
	sequence.tween_callback(_cleanup)


func _open(amount: float) -> void:
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var half := halves[i]
		half.position = Vector3(side * 0.33, 0.08, side * 0.09) * amount
		half.rotation = Vector3(0, side * 0.19, -side * 0.13) * amount


func _scatter() -> void:
	var stone := SphereMesh.new()
	stone.radial_segments = 5
	stone.rings = 2
	stone.material = StandardMaterial3D.new()
	stone.material.albedo_color = Color("78818d")
	var ore := stone
	if ORE_COLORS.has(kind):
		ore = stone.duplicate()
		ore.material = stone.material.duplicate()
		ore.material.albedo_color = ORE_COLORS[kind]
	for i in 12:
		var chip := MeshInstance3D.new()
		chip.mesh = ore if i % 3 == 0 else stone
		chip.scale = Vector3(1.25, 0.67, 0.94) * (0.09 + (i % 4) * 0.034)
		model.add_child(chip)
		fragments.append(chip)


func _fly(t: float) -> void:
	for i in fragments.size():
		var chip := fragments[i]
		var radial := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		chip.position = radial * (0.24 + t * (1.14 + 0.22 * (i % 3)))
		chip.position.y = 0.07 + (1.0 - t) * (0.66 + (1.55 + (i % 4) * 0.6) * t)
		chip.rotation = Vector3(i, 3, -4) * t


func _clear(amount: float) -> void:
	for half in halves:
		half.position.y = 0.08 - amount * amount * 2.15
	for chip in fragments:
		chip.position.y = 0.07 - 0.4 * amount


func _cleanup() -> void:
	model.hide()
	for chip in fragments:
		chip.queue_free()
	fragments.clear()
