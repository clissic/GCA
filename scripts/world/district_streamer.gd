class_name DistrictStreamer
extends Node

signal sector_loaded(id: Vector2i)
signal sector_unloaded(id: Vector2i)

@export var content_path: NodePath
@export var sector_size := 128.0
@export var neighbor_radius := 1

var loaded: Dictionary = {}
var content_root: Node3D
var content_visible := true

var _timer := 0.0


func _ready() -> void:
	add_to_group("streamer")
	content_root = get_node(content_path) as Node3D
	call_deferred("_bootstrap")


func _process(delta: float) -> void:
	_timer += delta
	if _timer < 0.4:
		return
	_timer = 0.0
	update_focus(Game.focus_position())


func sector_id_at(world_pos: Vector3) -> Vector2i:
	return Vector2i(floori(world_pos.x / sector_size), floori(world_pos.z / sector_size))


func update_focus(world_pos: Vector3) -> void:
	var center := sector_id_at(world_pos)
	var needed: Dictionary = {}
	for z in range(center.y - neighbor_radius, center.y + neighbor_radius + 1):
		for x in range(center.x - neighbor_radius, center.x + neighbor_radius + 1):
			needed[Vector2i(x, z)] = true
	for id in needed.keys():
		if not loaded.has(id):
			_load(id)
	var remove: Array = []
	for id in loaded.keys():
		if not needed.has(id):
			remove.append(id)
	for id in remove:
		_unload(id)
	_refresh_content()


func _bootstrap() -> void:
	update_focus(Game.focus_position() if Game.player != null else Vector3(32, 0, 32))


func _load(id: Vector2i) -> void:
	var holder := Node3D.new()
	holder.name = "Sector_%d_%d" % [id.x, id.y]
	add_child(holder)
	loaded[id] = holder
	sector_loaded.emit(id)


func _unload(id: Vector2i) -> void:
	var holder: Node = loaded[id]
	loaded.erase(id)
	if is_instance_valid(holder):
		holder.queue_free()
	sector_unloaded.emit(id)


func _refresh_content() -> void:
	if content_root == null:
		return
	var active := false
	for id in loaded.keys():
		if _has_content(id):
			active = true
			break
	if active == content_visible:
		return
	content_visible = active
	content_root.visible = active
	_set_simulation(content_root, not active)


func _has_content(id: Vector2i) -> bool:
	return id.x >= 0 and id.x <= 1 and id.y >= 0 and id.y <= 1


func _set_simulation(node: Node, disabled: bool) -> void:
	if node is CollisionObject3D:
		var body := node as CollisionObject3D
		if disabled:
			if not body.has_meta(&"saved_layer"):
				body.set_meta(&"saved_layer", body.collision_layer)
				body.set_meta(&"saved_mask", body.collision_mask)
			body.collision_layer = 0
			body.collision_mask = 0
		elif body.has_meta(&"saved_layer"):
			body.collision_layer = int(body.get_meta(&"saved_layer"))
			body.collision_mask = int(body.get_meta(&"saved_mask"))
	elif node is GridMap:
		var grid := node as GridMap
		if disabled:
			if not grid.has_meta(&"saved_layer"):
				grid.set_meta(&"saved_layer", grid.collision_layer)
			grid.collision_layer = 0
		elif grid.has_meta(&"saved_layer"):
			grid.collision_layer = int(grid.get_meta(&"saved_layer"))
	for child in node.get_children():
		_set_simulation(child, disabled)
