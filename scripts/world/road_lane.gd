class_name RoadLane
extends Resource

var id := -1
var points := PackedVector3Array()
var next_ids: Array[int] = []
var direction := Vector3.FORWARD
var start_cell := Vector2i.ZERO
var end_cell := Vector2i.ZERO
var width := 8.0
var margin := 1.2
var anchor_start := Vector3.ZERO
var anchor_end := Vector3.ZERO


func length() -> float:
	var total := 0.0
	for i in range(points.size() - 1):
		total += points[i].distance_to(points[i + 1])
	return total


func sample(distance: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	if points.size() == 1:
		return points[0]
	var remaining := maxf(distance, 0.0)
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var segment := a.distance_to(b)
		if remaining <= segment or i == points.size() - 2:
			var t := 0.0 if segment < 0.001 else clampf(remaining / segment, 0.0, 1.0)
			return a.lerp(b, t)
		remaining -= segment
	return points[points.size() - 1]


func sample_ahead(distance: float, ahead: float) -> Vector3:
	return sample(distance + ahead)


func tangent(distance: float) -> Vector3:
	var back := sample(maxf(distance - 2.0, 0.0))
	var ahead := sample(distance + 2.0)
	var dir := ahead - back
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		if direction.length_squared() > 0.0001:
			return direction
		return Vector3(0, 0, -1)
	return dir.normalized()


func project(from: Vector3) -> Dictionary:
	var best_along := 0.0
	var best_point := sample(0.0)
	var best_lateral := Vector2(from.x, from.z).distance_to(Vector2(best_point.x, best_point.z))
	if points.size() < 2:
		return {"along": best_along, "point": best_point, "lateral": best_lateral}
	var travelled := 0.0
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var seg := b - a
		seg.y = 0.0
		var seg_len := seg.length()
		if seg_len < 0.001:
			continue
		var rel := from - a
		rel.y = 0.0
		var t := clampf(rel.dot(seg) / (seg_len * seg_len), 0.0, 1.0)
		var point := a.lerp(b, t)
		var lateral := Vector2(from.x - point.x, from.z - point.z).length()
		if lateral < best_lateral:
			best_lateral = lateral
			best_point = point
			best_along = travelled + seg_len * t
		travelled += seg_len
	return {"along": best_along, "point": best_point, "lateral": best_lateral}
