class_name RoadGraph
extends Resource

var lanes: Array[RoadLane] = []
var _slots: Dictionary = {}


func get_lane(id: int) -> RoadLane:
	if id < 0 or id >= lanes.size():
		return null
	return lanes[id]


func try_reserve(key: int, who: Node) -> bool:
	var owner: Object = _slots.get(key)
	if owner == null or not is_instance_valid(owner) or owner == who:
		_slots[key] = who
		return true
	return false


func release(key: int, who: Node) -> void:
	if _slots.get(key) == who:
		_slots.erase(key)


func slot_owner(key: int) -> Object:
	var owner: Object = _slots.get(key)
	if owner != null and is_instance_valid(owner):
		return owner
	return null


func nearest_point(from: Vector3, min_distance: float) -> Vector3:
	var best := from
	var best_distance := 1.0e9
	for lane in lanes:
		for point in lane.points:
			var distance := Vector2(point.x, point.z).distance_to(Vector2(from.x, from.z))
			if distance < min_distance:
				continue
			if distance < best_distance:
				best_distance = distance
				best = point
	return best


static func build_rect_loop(origin: Vector3, size: Vector2) -> RoadGraph:
	var graph := RoadGraph.new()
	var x0 := origin.x
	var z0 := origin.z
	var x1 := origin.x + size.x
	var z1 := origin.z + size.y
	var y := origin.y
	var specs := [
		[Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(1, 0, 0)],
		[Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(0, 0, 1)],
		[Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3(-1, 0, 0)],
		[Vector3(x0, y, z1), Vector3(x0, y, z0), Vector3(0, 0, -1)],
	]
	for i in specs.size():
		var lane := RoadLane.new()
		lane.id = i
		lane.points = PackedVector3Array([specs[i][0], specs[i][1]])
		lane.direction = specs[i][2]
		lane.next_ids = [posmod(i + 1, specs.size())]
		graph.lanes.append(lane)
	return graph
