class_name DistrictBuilder
extends Node3D

const CELL := 8.0
const CELLS := 33
const ROAD_EVERY := 8
const BRIDGE_ROAD := 8
const BRIDGE_FROM := 8
const BRIDGE_TO := 16
const PLAZA_ORIGIN := 8

var graph := RoadGraph.new()
var wander_points := PackedVector3Array()
var front_count := 0
var spawn_pawn := Vector3(12, 0.2, 12)
var spawn_vehicle := Vector3(4, 0.4, 12)
var map_min := Vector2(0, 0)
var map_max := Vector2(CELLS * CELL, CELLS * CELL)

var _grid: GridMap
var _ortho: Array[int] = [0, 0, 0, 0]


func _ready() -> void:
	add_to_group("road_graph_host")
	_build_grid()
	_build_graph()
	_build_buildings_and_nav()
	_place_actors()
	var issues := ColliderAudit.run(self)
	Game.audit_report = issues
	print("Distrito: carriles=%d aceras=%d edificios=%d auditoria=%d" % [graph.lanes.size(), wander_points.size(), front_count, issues.size()])


func _build_grid() -> void:
	_grid = GridMap.new()
	_grid.name = "CityGrid"
	_grid.cell_size = Vector3(CELL, CELL, CELL)
	_grid.cell_center_x = true
	_grid.cell_center_y = false
	_grid.cell_center_z = true
	_grid.collision_layer = Layers.WORLD
	_grid.collision_mask = 0
	_grid.mesh_library = KitLibrary.build()
	add_child(_grid)
	for k in 4:
		var basis := Basis(Vector3.UP, k * PI * 0.5).orthonormalized()
		var index := _grid.get_orthogonal_index_from_basis(basis)
		_ortho[k] = 0 if index < 0 else index
	for iz in CELLS:
		for ix in CELLS:
			var coords := Vector3i(ix, 0, iz)
			if _is_road(ix, iz):
				var placed := _road_item(ix, iz)
				_grid.set_cell_item(coords, placed.x, _ortho[placed.y])
			elif not _is_building(ix, iz):
				_grid.set_cell_item(coords, KitLibrary.SIDEWALK, 0)
	var bridge_mid := int((BRIDGE_FROM + BRIDGE_TO) / 2)
	_grid.set_cell_item(Vector3i(bridge_mid - 1, 0, BRIDGE_ROAD), KitLibrary.RAMP, _ortho[1])
	_grid.set_cell_item(Vector3i(bridge_mid, 0, BRIDGE_ROAD), KitLibrary.BRIDGE, _ortho[1])
	_grid.set_cell_item(Vector3i(bridge_mid + 1, 0, BRIDGE_ROAD), KitLibrary.RAMP, _ortho[3])
	var safety := StaticBody3D.new()
	safety.collision_layer = Layers.WORLD
	safety.collision_mask = 0
	var safety_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(420, 1, 420)
	safety_shape.shape = box
	safety_shape.position = Vector3(128, -4, 128)
	safety.add_child(safety_shape)
	add_child(safety)


func _road_item(ix: int, iz: int) -> Vector2i:
	var needed: Array[Vector3] = []
	for direction: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		if _is_road(ix + int(direction.x), iz + int(direction.z)):
			needed.append(direction)
	var kind := "straight"
	if needed.size() >= 4:
		kind = "cross"
	elif needed.size() == 3:
		kind = "t"
	elif needed.size() == 2 and needed[0].dot(needed[1]) > -0.5:
		kind = "curve"
	var item := KitLibrary.STRAIGHT
	match kind:
		"cross":
			item = KitLibrary.CROSS
		"t":
			item = KitLibrary.TEE
		"curve":
			item = KitLibrary.CURVE
	return Vector2i(item, _rotation_for(kind, needed))


func _rotation_for(kind: String, needed: Array[Vector3]) -> int:
	var local: Array[Vector3] = []
	match kind:
		"cross":
			local = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
		"t":
			local = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)]
		"curve":
			local = [Vector3(-1, 0, 0), Vector3(0, 0, -1)]
		_:
			local = [Vector3(0, 0, 1), Vector3(0, 0, -1)]
	for k in 4:
		var rotated: Array[Vector3] = []
		for direction in local:
			rotated.append(_rotate_dir(direction, k))
		if _same_dirs(rotated, needed):
			return k
	return 0


func _rotate_dir(direction: Vector3, turns: int) -> Vector3:
	var rotated := Basis(Vector3.UP, turns * PI * 0.5) * direction
	return Vector3(roundf(rotated.x), 0, roundf(rotated.z))


func _same_dirs(a: Array[Vector3], b: Array[Vector3]) -> bool:
	if a.size() != b.size():
		return false
	for direction in a:
		var found := false
		for other in b:
			if direction.distance_to(other) < 0.1:
				found = true
				break
		if not found:
			return false
	return true


func _build_graph() -> void:
	for iz in _line_indices():
		_add_axis_lanes(true, iz)
	for ix in _line_indices():
		_add_axis_lanes(false, ix)
	_link_lanes()


func _add_axis_lanes(along_x: bool, line: int) -> void:
	var indices := _line_indices()
	for i in range(indices.size() - 1):
		var a := indices[i]
		var b := indices[i + 1]
		if along_x:
			_add_segment(Vector2i(a, line), Vector2i(b, line), Vector3(1, 0, 0), 2.0)
			_add_segment(Vector2i(b, line), Vector2i(a, line), Vector3(-1, 0, 0), -2.0)
		else:
			_add_segment(Vector2i(line, a), Vector2i(line, b), Vector3(0, 0, 1), -2.0)
			_add_segment(Vector2i(line, b), Vector2i(line, a), Vector3(0, 0, -1), 2.0)


func _add_segment(start_cell: Vector2i, end_cell: Vector2i, direction: Vector3, lateral: float) -> void:
	var lane := RoadLane.new()
	lane.id = graph.lanes.size()
	lane.direction = direction
	lane.start_cell = start_cell
	lane.end_cell = end_cell
	var start := _center(start_cell.x, start_cell.y)
	var finish := _center(end_cell.x, end_cell.y)
	var side := Vector3(-direction.z, 0, direction.x) * lateral
	# lateral ya trae el signo del carril derecho. side usa el vector perpendicular
	# solo si lateral es una distancia con signo respecto de +derecha de `direction`.
	if absf(direction.x) > 0.5:
		side = Vector3(0, 0, lateral)
	else:
		side = Vector3(lateral, 0, 0)
	var from := start + side
	var to := finish + side
	var mid := (from + to) * 0.5
	if _segment_is_bridge(start_cell, end_cell):
		mid.y = 3.0
		lane.points = PackedVector3Array([from, mid, to])
	else:
		lane.points = PackedVector3Array([from, to])
	graph.lanes.append(lane)


func _segment_is_bridge(a: Vector2i, b: Vector2i) -> bool:
	if a.y != BRIDGE_ROAD or b.y != BRIDGE_ROAD:
		return false
	var lo := mini(a.x, b.x)
	var hi := maxi(a.x, b.x)
	return lo == BRIDGE_FROM and hi == BRIDGE_TO


func _link_lanes() -> void:
	for lane in graph.lanes:
		for other in graph.lanes:
			if other == lane or other.start_cell != lane.end_cell:
				continue
			var turn := _turn(lane.direction, other.direction)
			if turn == "straight" or turn == "right":
				lane.next_ids.append(other.id)
		if lane.next_ids.is_empty():
			for other in graph.lanes:
				if other != lane and other.start_cell == lane.end_cell:
					lane.next_ids.append(other.id)


func _turn(from: Vector3, to: Vector3) -> String:
	if from.dot(to) > 0.5:
		return "straight"
	if from.cross(to).y < -0.5:
		return "right"
	if from.cross(to).y > 0.5:
		return "left"
	return "uturn"


func _build_buildings_and_nav() -> void:
	var buildings := Node3D.new()
	buildings.name = "Buildings"
	add_child(buildings)
	var packed := load("res://scenes/world/building.tscn") as PackedScene
	var nav := NavigationRegion3D.new()
	nav.name = "Sidewalks"
	add_child(nav)
	var mesh := NavigationMesh.new()
	var vertices: Array[Vector3] = []
	var index: Dictionary = {}
	var polygons: Array[PackedInt32Array] = []
	var fronts := 0
	for iz in CELLS:
		for ix in CELLS:
			if _is_building(ix, iz):
				var mask := _street_mask(ix, iz)
				var building := packed.instantiate() as FadeBuilding
				building.street_mask = mask
				building.style = _facade_style(ix, iz, mask)
				building.position = _center(ix, iz)
				buildings.add_child(building)
				fronts += 1
				_add_sidewalk_nav(ix, iz, mask, vertices, index, polygons)
			elif _is_walkable_plaza(ix, iz):
				var center := _center(ix, iz)
				wander_points.append(center + Vector3(0, 0.12, 0))
				var half := 3.7
				var corners: Array[Vector3] = [
					center + Vector3(-half, 0.05, -half),
					center + Vector3(-half, 0.05, half),
					center + Vector3(half, 0.05, half),
					center + Vector3(half, 0.05, -half),
				]
				var poly := PackedInt32Array()
				for corner in corners:
					poly.append(_vertex_id(vertices, index, corner))
				polygons.append(poly)
	mesh.vertices = PackedVector3Array(vertices)
	for poly in polygons:
		mesh.add_polygon(poly)
	nav.navigation_mesh = mesh
	_add_crossings(nav)
	_place_lamps()
	_place_monument()
	front_count = fronts


func _add_sidewalk_nav(ix: int, iz: int, mask: int, vertices: Array[Vector3], index: Dictionary, polygons: Array[PackedInt32Array]) -> void:
	var origin := _center(ix, iz)
	for rect in MeshFactory.sidewalk_rects(mask):
		var x0 := rect.x
		var z0 := rect.y
		var x1 := rect.z
		var z1 := rect.w
		var corners: Array[Vector3] = [
			origin + Vector3(x0, 0.05, z0),
			origin + Vector3(x0, 0.05, z1),
			origin + Vector3(x1, 0.05, z1),
			origin + Vector3(x1, 0.05, z0),
		]
		var poly := PackedInt32Array()
		for corner in corners:
			poly.append(_vertex_id(vertices, index, corner))
		polygons.append(poly)
		wander_points.append(origin + Vector3((x0 + x1) * 0.5, 0.12, (z0 + z1) * 0.5))
	for tri in MeshFactory.ochava_tris(mask):
		var poly_tri := PackedInt32Array()
		for point in tri:
			poly_tri.append(_vertex_id(vertices, index, origin + Vector3(point.x, 0.05, point.y)))
		polygons.append(poly_tri)


func _add_crossings(nav: NavigationRegion3D) -> void:
	var middle := int(ROAD_EVERY / 2)
	for line in _line_indices():
		for ix in CELLS:
			if ix % ROAD_EVERY != middle:
				continue
			_link_cells(nav, ix, line - 1, Vector3(0, 0, 1), ix, line + 1, Vector3(0, 0, -1))
		for iz in CELLS:
			if iz % ROAD_EVERY != middle:
				continue
			_link_cells(nav, line - 1, iz, Vector3(1, 0, 0), line + 1, iz, Vector3(-1, 0, 0))


func _link_cells(nav: NavigationRegion3D, ax: int, az: int, a_dir: Vector3, bx: int, bz: int, b_dir: Vector3) -> void:
	if not _has_crossing_side(ax, az) or not _has_crossing_side(bx, bz):
		return
	var link := NavigationLink3D.new()
	link.start_position = _anchor_toward(ax, az, a_dir)
	link.end_position = _anchor_toward(bx, bz, b_dir)
	link.bidirectional = true
	link.enter_cost = 1.4
	nav.add_child(link)


func _has_crossing_side(ix: int, iz: int) -> bool:
	return _is_building(ix, iz) or _is_walkable_plaza(ix, iz)


func _anchor_toward(ix: int, iz: int, direction: Vector3) -> Vector3:
	var center := _center(ix, iz)
	if _is_walkable_plaza(ix, iz):
		return center + Vector3(0, 0.12, 0)
	var best := center + Vector3(0, 0.12, 0)
	var best_dot := -1000.0
	for rect in MeshFactory.sidewalk_rects(_street_mask(ix, iz)):
		var mid := Vector3((rect.x + rect.z) * 0.5, 0.12, (rect.y + rect.w) * 0.5)
		var score := mid.dot(direction)
		if score > best_dot:
			best_dot = score
			best = center + mid
	return best


func _place_lamps() -> void:
	var lamps := PackedVector3Array()
	for iz in CELLS:
		for ix in CELLS:
			var mask := _street_mask(ix, iz)
			if _is_building(ix, iz) and mask != 0 and (ix + iz) % 3 == 0:
				lamps.append(_anchor_toward(ix, iz, _primary_street(mask)) + _primary_street(mask) * 0.7)
			elif _is_walkable_plaza(ix, iz) and mask != 0 and (ix + iz) % 2 == 0:
				lamps.append(_center(ix, iz) + _primary_street(mask) * 2.6)
	PropField.build(self, lamps)


func _place_monument() -> void:
	var marker := StaticBody3D.new()
	marker.name = "Monumento"
	marker.collision_layer = Layers.WORLD
	marker.collision_mask = 0
	var mid_cell := PLAZA_ORIGIN + int(ROAD_EVERY / 2)
	marker.position = _center(mid_cell, mid_cell)
	var mesh := MeshInstance3D.new()
	mesh.mesh = MeshFactory.monument()
	marker.add_child(mesh)
	var shape_node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.4, 5.0, 3.4)
	shape_node.shape = box
	shape_node.position.y = 2.5
	marker.add_child(shape_node)
	add_child(marker)


func _primary_street(mask: int) -> Vector3:
	if (mask & MeshFactory.SOUTH) != 0:
		return Vector3(0, 0, -1)
	if (mask & MeshFactory.EAST) != 0:
		return Vector3(1, 0, 0)
	if (mask & MeshFactory.NORTH) != 0:
		return Vector3(0, 0, 1)
	return Vector3(-1, 0, 0)


func _place_actors() -> void:
	spawn_pawn = _center(1, 1) + Vector3(-2.8, 0.2, -2.8)
	spawn_vehicle = _center(0, 1) + Vector3(0, 0.45, 0)
	var parent_node := get_parent()
	if parent_node == null:
		return
	var pawn := parent_node.get_node_or_null("Pawn")
	if pawn is Node3D:
		(pawn as Node3D).global_position = spawn_pawn
	var car := parent_node.get_node_or_null("ParkedCar")
	if car is Node3D:
		(car as Node3D).global_position = spawn_vehicle


func _vertex_id(vertices: Array[Vector3], index: Dictionary, point: Vector3) -> int:
	var key := "%d,%d" % [roundi(point.x * 10.0), roundi(point.z * 10.0)]
	if index.has(key):
		return int(index[key])
	var id := vertices.size()
	vertices.append(point)
	index[key] = id
	return id


func _center(ix: int, iz: int) -> Vector3:
	if _grid != null:
		return to_global(_grid.map_to_local(Vector3i(ix, 0, iz)))
	return Vector3(ix * CELL + CELL * 0.5, 0.0, iz * CELL + CELL * 0.5)


func _is_road(ix: int, iz: int) -> bool:
	if ix < 0 or iz < 0 or ix >= CELLS or iz >= CELLS:
		return false
	return ix % ROAD_EVERY == 0 or iz % ROAD_EVERY == 0


func _is_building(ix: int, iz: int) -> bool:
	if ix < 0 or iz < 0 or ix >= CELLS or iz >= CELLS:
		return false
	if _is_road(ix, iz) or _is_plaza(ix, iz):
		return false
	return true


func _is_plaza(ix: int, iz: int) -> bool:
	if ix < 0 or iz < 0 or ix >= CELLS or iz >= CELLS or _is_road(ix, iz):
		return false
	return _block_origin(ix) == PLAZA_ORIGIN and _block_origin(iz) == PLAZA_ORIGIN


func _is_walkable_plaza(ix: int, iz: int) -> bool:
	if not _is_plaza(ix, iz):
		return false
	var garden := int(ROAD_EVERY / 2)
	var cx := PLAZA_ORIGIN + garden
	var cz := PLAZA_ORIGIN + garden
	return absi(ix - cx) > 1 or absi(iz - cz) > 1


func _street_mask(ix: int, iz: int) -> int:
	var mask := 0
	if _is_road(ix + 1, iz):
		mask |= MeshFactory.EAST
	if _is_road(ix - 1, iz):
		mask |= MeshFactory.WEST
	if _is_road(ix, iz + 1):
		mask |= MeshFactory.NORTH
	if _is_road(ix, iz - 1):
		mask |= MeshFactory.SOUTH
	return mask


func _facade_style(ix: int, iz: int, mask: int) -> int:
	if mask == 0:
		return 3
	var east := (mask & MeshFactory.EAST) != 0
	var west := (mask & MeshFactory.WEST) != 0
	var north := (mask & MeshFactory.NORTH) != 0
	var south := (mask & MeshFactory.SOUTH) != 0
	var corner := (east and north) or (east and south) or (west and north) or (west and south)
	var roll := absi(ix * 13 + iz * 7)
	if corner and roll % 3 != 0:
		return 2
	if roll % 2 == 0:
		return 1
	return 0


func _block_origin(index: int) -> int:
	return index - posmod(index, ROAD_EVERY)


func _is_sidewalk(ix: int, iz: int) -> bool:
	return _is_walkable_plaza(ix, iz)


func _line_indices() -> Array[int]:
	var values: Array[int] = []
	var i := 0
	while i < CELLS:
		values.append(i)
		i += ROAD_EVERY
	return values
