class_name TrafficDirector
extends Node

@export var target_count := 16
@export var sim_radius := 80.0
@export var despawn_radius := 110.0

var graph: RoadGraph
var _scene: PackedScene
var _timer := 0.0


func _ready() -> void:
	_scene = load("res://scenes/vehicles/arcade_vehicle.tscn")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var host := get_tree().get_first_node_in_group("road_graph_host")
	if host != null and "graph" in host:
		graph = host.graph
	_maintain()


func _process(delta: float) -> void:
	_timer += delta
	if _timer < 0.45:
		return
	_timer = 0.0
	_maintain()


func _maintain() -> void:
	if graph == null or graph.lanes.is_empty() or not _content_ok():
		return
	var focus := Game.focus_position()
	var alive := 0
	for node in get_tree().get_nodes_in_group("vehicle"):
		if not (node is ArcadeVehicle):
			continue
		var car := node as ArcadeVehicle
		if car.persistent or car.occupied_by != null or car.mode == ArcadeVehicle.Mode.PURSUIT:
			continue
		if car.global_position.distance_to(focus) > despawn_radius:
			car.queue_free()
			continue
		if car.mode == ArcadeVehicle.Mode.LANE:
			alive += 1
	var guard := 0
	while alive < target_count and guard < 36:
		guard += 1
		if _spawn(focus):
			alive += 1


func _spawn(focus: Vector3) -> bool:
	for _try in 28:
		var lane_id := randi() % graph.lanes.size()
		var lane := graph.get_lane(lane_id)
		var distance_along := randf_range(1.0, maxf(2.0, lane.length() - 2.0))
		var point := lane.sample(distance_along)
		var distance := Vector2(point.x, point.z).distance_to(Vector2(focus.x, focus.z))
		if distance < 40.0 or distance > sim_radius:
			continue
		if _occupied(point, 7.0):
			continue
		var spawned := _scene.instantiate()
		if not (spawned is ArcadeVehicle):
			if spawned is Node:
				(spawned as Node).free()
			push_error("No se pudo instanciar el vehículo de tráfico.")
			return false
		var car := spawned as ArcadeVehicle
		get_parent().add_child(car)
		car.global_position = point + Vector3(0, 0.4, 0)
		var ahead := lane.sample(distance_along + 6.0)
		var flat := ahead - point
		flat.y = 0.0
		if flat.length() > 0.2:
			car.look_at(car.global_position + flat, Vector3.UP)
		car.set_traffic(graph, lane_id)
		car.progress = distance_along
		return true
	return false


func _occupied(point: Vector3, radius: float) -> bool:
	for node in get_tree().get_nodes_in_group("vehicle"):
		if node is Node3D and (node as Node3D).global_position.distance_to(point) < radius:
			return true
	return false


func _content_ok() -> bool:
	var streamer := get_tree().get_first_node_in_group("streamer")
	if streamer == null or not ("content_visible" in streamer):
		return true
	return bool(streamer.content_visible)
