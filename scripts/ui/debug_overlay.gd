extends CanvasLayer

var _label: Label
var _visible_overlay := false
var _graph_mesh: MeshInstance3D
var _show_graph := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_label = Label.new()
	_label.position = Vector2(16, 430)
	_label.visible = false
	_label.add_theme_font_size_override("font_size", 14)
	add_child(_label)
	_graph_mesh = MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.95, 0.85, 0.2)
	_graph_mesh.material_override = material
	_graph_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	call_deferred("_attach_graph")


func _attach_graph() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if _graph_mesh.get_parent() == null:
		scene.add_child(_graph_mesh)
	_graph_mesh.visible = false


func _process(_delta: float) -> void:
	if not _visible_overlay:
		return
	var controlled := Game.controlled
	var mode := "ninguno"
	var speed := 0.0
	var pos := Vector3.ZERO
	if controlled is Node3D and is_instance_valid(controlled):
		pos = (controlled as Node3D).global_position
		if controlled is CharacterBody3D:
			var body := controlled as CharacterBody3D
			speed = Vector2(body.velocity.x, body.velocity.z).length()
		if controlled is OnFootPawn:
			mode = "a pie"
		elif controlled is ArcadeVehicle:
			mode = "vehículo"
	var layers := "world, vehicle, pawn, pedestrian, projectile, sensor, trigger"
	var audit := "sin trimesh" if Game.audit_report.is_empty() else "trimesh: %d" % Game.audit_report.size()
	_label.text = "Posesión: %s\nRapidez: %.2f m/s\nPosición: %.1f, %.1f, %.1f\nCapas: %s\nAuditoría: %s\nF3 overlay  F4 colisiones  F6 auto  F7 teleport  F8 grafo  C cámara" % [
		mode, speed, pos.x, pos.y, pos.z, layers, audit
	]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_toggle"):
		_visible_overlay = not _visible_overlay
		_label.visible = _visible_overlay
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_collisions"):
		get_tree().debug_collisions_hint = not get_tree().debug_collisions_hint
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_spawn_vehicle"):
		_spawn_vehicle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_teleport"):
		_teleport()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_graph"):
		_show_graph = not _show_graph
		_rebuild_graph()
		get_viewport().set_input_as_handled()


func _spawn_vehicle() -> void:
	var focus := Game.focus_position()
	var car := (load("res://scenes/vehicles/arcade_vehicle.tscn") as PackedScene).instantiate() as ArcadeVehicle
	get_tree().current_scene.add_child(car)
	car.global_position = focus + Vector3(4.5, 0.4, 0)
	var host := get_tree().get_first_node_in_group("road_graph_host")
	if host != null and "graph" in host and host.graph != null and not host.graph.lanes.is_empty():
		car.set_traffic(host.graph, 0)


func _teleport() -> void:
	var body := Game.controlled
	if not (body is Node3D) or not is_instance_valid(body):
		return
	var node := body as Node3D
	node.global_position += Vector3(0, 0.2, -20)
	if node is CharacterBody3D:
		(node as CharacterBody3D).velocity = Vector3.ZERO
	var camera := get_viewport().get_camera_3d()
	if camera is CameraRig:
		(camera as CameraRig).snap()


func _rebuild_graph() -> void:
	if _graph_mesh == null:
		return
	_graph_mesh.visible = _show_graph
	if not _show_graph:
		return
	var host := get_tree().get_first_node_in_group("road_graph_host")
	if host == null or not ("graph" in host) or host.graph == null:
		return
	var immediate := ImmediateMesh.new()
	immediate.surface_begin(Mesh.PRIMITIVE_LINES)
	for lane in host.graph.lanes:
		for i in range(lane.points.size() - 1):
			var a: Vector3 = lane.points[i] + Vector3(0, 0.35, 0)
			var b: Vector3 = lane.points[i + 1] + Vector3(0, 0.35, 0)
			immediate.surface_add_vertex(a)
			immediate.surface_add_vertex(b)
	immediate.surface_end()
	_graph_mesh.mesh = immediate
