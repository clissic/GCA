extends Node

@export var focus_height := 1.2
@export var block_radius := 6.8


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var focus := Game.controlled
	if camera == null or focus == null:
		return
	var from := camera.global_position
	var to := focus.global_position + Vector3(0, focus_height, 0)
	# En la vista cenital el personaje queda al lado del techo, no debajo.
	var overhead := camera.global_rotation.x < deg_to_rad(-88.0)
	for node in get_tree().get_nodes_in_group("city_roof"):
		if node is MeshInstance3D:
			var roof_mat := (node as MeshInstance3D).get_surface_override_material(0)
			if roof_mat is ShaderMaterial:
				roof_mat.set_shader_parameter("focus", focus.global_position)
				roof_mat.set_shader_parameter("fade_on", 0.0 if overhead else 1.0)
	for node in get_tree().get_nodes_in_group("fade_building"):
		if node.has_method("set_fade"):
			var amount := 0.0
			if not overhead and _blocks(from, to, node):
				amount = 0.82
			node.set_fade(amount)


func _blocks(from: Vector3, to: Vector3, building: Node) -> bool:
	if not (building is Node3D):
		return false
	var body := building as Node3D
	var height := 8.0
	if "height" in building:
		height = float(building.height)
	var flat := Vector2(to.x - from.x, to.z - from.z)
	var length_sq := flat.length_squared()
	if length_sq < 0.01:
		return false
	var along := Vector2(body.global_position.x - from.x, body.global_position.z - from.z)
	var t := clampf(along.dot(flat) / length_sq, 0.0, 1.0)
	if t < 0.08 or t > 0.8:
		return false
	var closest := Vector2(from.x, from.z) + flat * t
	if closest.distance_to(Vector2(body.global_position.x, body.global_position.z)) > block_radius:
		return false
	var ray_y := lerpf(from.y, to.y, t)
	return body.global_position.y + height > ray_y
