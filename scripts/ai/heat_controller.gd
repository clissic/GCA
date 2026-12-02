class_name HeatController
extends Node

var heat := 0.0
var level := 0
var grace := 0.0
var _pursuer: ArcadeVehicle
var _respawn := 0.0

const DECAY := 5.0


func _ready() -> void:
	add_to_group("heat")
	EventBus.damaged.connect(_on_damaged)
	EventBus.weapon_fired.connect(_on_fired)
	EventBus.died.connect(_on_died)


func _process(delta: float) -> void:
	if grace > 0.0:
		grace -= delta
	else:
		heat = maxf(0.0, heat - DECAY * delta)
	heat = minf(heat, 100.0)
	var new_level := _level_for(heat)
	if new_level != level:
		level = new_level
		EventBus.heat_changed.emit(level)
	if level == 0:
		_drop_pursuer()
		return
	if _pursuer != null and is_instance_valid(_pursuer):
		return
	_respawn -= delta
	if _respawn <= 0.0:
		_spawn_pursuer()
		_respawn = 5.0


func calm() -> void:
	apply_heat(0.0)


func apply_heat(value: float) -> void:
	heat = clampf(value, 0.0, 100.0)
	grace = 2.2 if heat > 0.0 else 0.0
	var new_level := _level_for(heat)
	if new_level != level:
		level = new_level
		EventBus.heat_changed.emit(level)
	if level == 0:
		_drop_pursuer()


func _level_for(value: float) -> int:
	if value <= 0.0:
		return 0
	return clampi(int((value - 0.01) / 25.0) + 1, 1, 4)


func _drop_pursuer() -> void:
	if _pursuer != null and is_instance_valid(_pursuer):
		_pursuer.queue_free()
	_pursuer = null


func _on_damaged(target: Node, _amount: float, source: Node) -> void:
	if not _player_caused(source) or target == null:
		return
	grace = 2.2
	if target.is_in_group("pedestrian"):
		heat += 16.0
	elif target.is_in_group("vehicle") and not target.is_in_group("player_vehicle"):
		heat += 8.0


func _on_fired(_origin: Vector3, by: Node) -> void:
	if _player_caused(by):
		heat += 1.4
		grace = 2.2


func _on_died(target: Node, _source: Node) -> void:
	if target == _pursuer:
		_pursuer = null
		_respawn = 4.0


func _spawn_pursuer() -> void:
	if Game.player == null:
		return
	var host := get_tree().get_first_node_in_group("road_graph_host")
	var graph: RoadGraph = null
	if host != null and "graph" in host:
		graph = host.graph
	var point := Game.player.global_position + Vector3(0, 0, 42)
	if graph != null and not graph.lanes.is_empty():
		point = graph.nearest_point(Game.player.global_position, 40.0)
	var spawned := (load("res://scenes/vehicles/arcade_vehicle.tscn") as PackedScene).instantiate()
	if not (spawned is ArcadeVehicle):
		if spawned is Node:
			(spawned as Node).free()
		push_error("No se pudo instanciar el vehículo de persecución.")
		return
	var car := spawned as ArcadeVehicle
	get_parent().add_child(car)
	car.global_position = point + Vector3(0, 0.45, 0)
	var flat := Game.player.global_position - car.global_position
	flat.y = 0.0
	if flat.length() > 0.2:
		car.look_at(car.global_position + flat, Vector3.UP)
	if graph == null:
		graph = RoadGraph.new()
	car.set_pursuit(graph)
	_pursuer = car


func _player_caused(source: Node) -> bool:
	if source == null:
		return false
	if source.is_in_group("player") or source.is_in_group("player_vehicle"):
		return true
	var parent_node := source.get_parent()
	return parent_node != null and parent_node.is_in_group("player_vehicle")
