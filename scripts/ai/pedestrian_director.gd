class_name PedestrianDirector
extends Node

@export var target_count := 24
@export var sim_radius := 80.0
@export var despawn_radius := 110.0

var _scene: PackedScene
var _points := PackedVector3Array()
var _timer := 0.0


func _ready() -> void:
	_scene = load("res://scenes/ai/pedestrian.tscn")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var host := get_tree().get_first_node_in_group("road_graph_host")
	if host != null and "wander_points" in host:
		_points = host.wander_points
	_maintain()


func _process(delta: float) -> void:
	_timer += delta
	if _timer < 0.45:
		return
	_timer = 0.0
	_maintain()


func _maintain() -> void:
	if _points.is_empty() or not _content_ok():
		return
	var focus := Game.focus_position()
	var alive := 0
	for node in get_tree().get_nodes_in_group("pedestrian"):
		if not (node is Pedestrian):
			continue
		var ped := node as Pedestrian
		if ped.oficial:
			continue
		if ped.state == Pedestrian.State.DEAD:
			continue
		if ped.global_position.distance_to(focus) > despawn_radius:
			ped.queue_free()
			continue
		alive += 1
	var guard := 0
	while alive < target_count and guard < 48:
		guard += 1
		if _spawn(focus):
			alive += 1


func _spawn(focus: Vector3) -> bool:
	for _try in 28:
		var point := _points[randi() % _points.size()]
		var distance := Vector2(point.x, point.z).distance_to(Vector2(focus.x, focus.z))
		if distance < 40.0 or distance > sim_radius:
			continue
		var spawned := _scene.instantiate()
		if not (spawned is Pedestrian):
			if spawned is Node:
				(spawned as Node).free()
			push_error("No se pudo instanciar el peatón.")
			return false
		var ped := spawned as Pedestrian
		get_parent().add_child(ped)
		ped.global_position = point + Vector3(0, 0.15, 0)
		ped.setup(_points)
		return true
	return false


func _content_ok() -> bool:
	var streamer := get_tree().get_first_node_in_group("streamer")
	if streamer == null or not ("content_visible" in streamer):
		return true
	return bool(streamer.content_visible)
