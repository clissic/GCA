class_name MontevideoCity
extends Node3D

const DATA := "res://data/montevideo/ciudad_vieja.json"
const INDEPENDENCIA := "res://data/montevideo/independencia.json"
const MATRIZ := "res://data/montevideo/matriz.json"

const ROOF_TINTS: Array[Color] = [
	Color(0.94, 0.90, 0.82),
	Color(0.96, 0.82, 0.78),
	Color(0.86, 0.88, 0.90),
]
const FACADE_PATHS: Array[String] = [
	"res://assets/textures/library/facade_a.png",
	"res://assets/textures/library/facade_b.png",
	"res://assets/textures/library/facade_c.png",
]

var graph := RoadGraph.new()
var wander_points := PackedVector3Array()
var building_count := 0
var spawn_pawn := Vector3(0, 0.2, 0)
var spawn_vehicle := Vector3(6, 0.45, 0)
var map_min := Vector2(-400, -400)
var map_max := Vector2(400, 400)

var _driveable: Array[Dictionary] = []
var _footprints: Array[PackedVector2Array] = []
var _plaza_polys: Array[PackedVector2Array] = []
var _path_lines: Array[PackedVector3Array] = []
var _sidewalk_seeds: Array[Vector3] = []
var _water_cells: Dictionary = {}
var _tree_spots: Dictionary = {}
var _tree_count := 0
var _palm_count := 0
var _plane_count := 0
var _plaza_shell := PackedVector2Array()
var _matriz_shell := PackedVector2Array()


func _ready() -> void:
	add_to_group("road_graph_host")
	var text := FileAccess.get_file_as_string(DATA)
	var data = JSON.parse_string(text)
	if data == null or not (data is Dictionary):
		push_error("No se pudo leer el mapa de Ciudad Vieja.")
		return
	_build(data as Dictionary)
	_place_actors()
	var issues := ColliderAudit.run(self)
	Game.audit_report = issues
	print("Montevideo: carriles=%d aceras=%d edificios=%d plazas=%d arboles=%d auditoria=%d spawn=(%.0f, %.0f)" % [graph.lanes.size(), wander_points.size(), building_count, _plaza_polys.size(), _tree_count, issues.size(), spawn_pawn.x, spawn_pawn.z])


func _build(data: Dictionary) -> void:
	var buildings: Array = data.get("buildings", [])
	var roads: Array = data.get("roads", [])
	var requested := Vector2.ZERO
	if data.has("spawn"):
		var spawn: Array = data["spawn"]
		if spawn.size() >= 2:
			requested = Vector2(float(spawn[0]), float(spawn[1]))
	var water: Array = data.get("water", [])
	_ground(buildings, roads, water)
	_plazas(data.get("plazas", []))
	_roads(roads)
	_paths(data.get("paths", []))
	_water(water)
	_buildings(buildings)
	_trees(data.get("trees", []))
	_lanes()
	_snap_spawn(requested)


func _ground(buildings: Array, roads: Array, water: Array) -> void:
	var bounds: Array[float] = [1.0e9, -1.0e9, 1.0e9, -1.0e9]
	for item in buildings:
		for raw in (item as Dictionary).get("poly", []):
			_expand(raw, bounds)
	for item in roads:
		for raw in (item as Dictionary).get("pts", []):
			_expand(raw, bounds)
	for cell in water:
		if cell is Array and (cell as Array).size() >= 4:
			var rect: Array = cell
			_expand([rect[0], rect[1]], bounds)
			_expand([rect[2], rect[3]], bounds)
	var min_x := bounds[0]
	var max_x := bounds[1]
	var min_z := bounds[2]
	var max_z := bounds[3]
	if min_x > max_x:
		min_x = -200.0
		max_x = 200.0
		min_z = -200.0
		max_z = 200.0
	min_x -= 40.0
	max_x += 40.0
	min_z -= 40.0
	max_z += 40.0
	map_min = Vector2(min_x, min_z)
	map_max = Vector2(max_x, max_z)
	var size := Vector3(max_x - min_x, 0.8, max_z - min_z)
	var center := Vector3((min_x + max_x) * 0.5, -0.4, (min_z + max_z) * 0.5)
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = "Suelo"
	var box := BoxMesh.new()
	box.size = size
	mesh_node.mesh = box
	mesh_node.position = center
	var material := _textured("res://assets/textures/library/sidewalk.png", Color(1.15, 1.15, 1.15))
	material.uv1_scale = Vector3(size.x / 6.5, size.z / 6.5, 1.0)
	material.uv1_triplanar = true
	mesh_node.material_override = material
	add_child(mesh_node)
	var body := StaticBody3D.new()
	body.name = "Solido"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = size
	shape.shape = solid
	shape.position = center
	body.add_child(shape)
	add_child(body)


func _water(cells: Array) -> void:
	if cells.is_empty():
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.02
	for cell in cells:
		if not (cell is Array):
			continue
		var rect: Array = cell
		if rect.size() < 4:
			continue
		var x0 := float(rect[0])
		var z0 := float(rect[1])
		var x1 := float(rect[2])
		var z1 := float(rect[3])
		_water_cells[Vector2i(floori((x0 + x1) * 0.5 / 16.0), floori((z0 + z1) * 0.5 / 16.0))] = true
		_tri(surface, Vector3(x0, y, z0), Vector3(x0, y, z1), Vector3(x1, y, z1), Vector2(x0 / 24.0, z0 / 24.0), Vector2(x0 / 24.0, z1 / 24.0), Vector2(x1 / 24.0, z1 / 24.0))
		_tri(surface, Vector3(x0, y, z0), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector2(x0 / 24.0, z0 / 24.0), Vector2(x1 / 24.0, z1 / 24.0), Vector2(x1 / 24.0, z0 / 24.0))
	var mesh := surface.commit()
	if mesh == null:
		return
	var node := MeshInstance3D.new()
	node.name = "Agua"
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.13, 0.36, 0.46)
	material.roughness = 0.28
	material.metallic = 0.04
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = material
	add_child(node)


func _expand(raw: Variant, bounds: Array[float]) -> void:
	if not (raw is Array):
		return
	var point: Array = raw
	if point.size() < 2:
		return
	var x := float(point[0])
	var z := float(point[1])
	bounds[0] = minf(bounds[0], x)
	bounds[1] = maxf(bounds[1], x)
	bounds[2] = minf(bounds[2], z)
	bounds[3] = maxf(bounds[3], z)


func _roads(roads: Array) -> void:
	var nav := NavigationRegion3D.new()
	nav.name = "Aceras"
	var mesh := NavigationMesh.new()
	var vertices: Array[Vector3] = []
	var polygons: Array[PackedInt32Array] = []
	for item in roads:
		var road: Dictionary = item
		var width := float(road.get("w", 7.0))
		var kind := str(road.get("kind", ""))
		var pts := _polyline(road.get("pts", []))
		if pts.size() < 2:
			continue
		for i in range(pts.size() - 1):
			_sidewalk(pts[i], pts[i + 1], width, vertices, polygons)
		if _is_driveable(kind):
			_driveable.append({"pts": pts, "w": width, "oneway": str(road.get("oneway", ""))})
	_pave(roads)
	mesh.vertices = PackedVector3Array(vertices)
	for poly in polygons:
		mesh.add_polygon(poly)
	nav.navigation_mesh = mesh
	add_child(nav)


func _pave(roads: Array) -> void:
	var courses: Array[Dictionary] = []
	for item in roads:
		var road: Dictionary = item
		if str(road.get("kind", "")) == "service":
			continue
		var pts := _polyline(road.get("pts", []))
		if pts.size() < 2:
			continue
		courses.append({
			"pts": pts,
			"w": float(road.get("w", 7.0)),
			"p": _road_priority(str(road.get("kind", ""))),
		})
	var kept: Array[Dictionary] = []
	for course in courses:
		var drop := false
		for other in kept:
			if int(other.p) < int(course.p):
				continue
			if _same_course(course, other):
				drop = true
				break
		if not drop:
			kept.append(course)
	var asphalt := SurfaceTool.new()
	asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walk := SurfaceTool.new()
	walk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var claimed: Dictionary = {}
	var ends: Array[Dictionary] = []
	for course in kept:
		var pts: PackedVector3Array = course.pts
		if pts.size() < 2:
			continue
		var last := pts.size() - 1
		ends.append({"course": course, "tip": 0, "at": pts[0]})
		ends.append({"course": course, "tip": last, "at": pts[last]})
	_snap_junctions(ends)
	for course in kept:
		var pts: PackedVector3Array = course.pts
		var width := float(course.w)
		var y := 0.09 + float(course.p) * 0.003
		_road_course(asphalt, pts, width, y)
		for i in range(pts.size() - 1):
			_walk_ribbon(walk, pts[i], pts[i + 1], width, claimed)
	_commit_mesh("Calles", asphalt, _textured("res://assets/textures/road_city.png", Color(1.45, 1.45, 1.45)))
	_commit_mesh("Veredas", walk, _textured("res://assets/textures/library/sidewalk.png", Color(1.15, 1.15, 1.15)))


func _plazas(raw_plazas: Array) -> void:
	_plaza_shell = _ring(_independencia_data().get("plaza", []))
	_matriz_shell = _ring(_matriz_data().get("plaza", []))
	var grass := SurfaceTool.new()
	grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in raw_plazas:
		if not (item is Dictionary):
			continue
		var poly := _ring((item as Dictionary).get("poly", []))
		if poly.size() < 3:
			continue
		if _inside_independencia(_centroid(poly)) or _inside_matriz(_centroid(poly)):
			continue
		var indices := Geometry2D.triangulate_polygon(poly)
		if indices.is_empty():
			poly.reverse()
			indices = Geometry2D.triangulate_polygon(poly)
		if indices.is_empty():
			continue
		_plaza_polys.append(poly)
		for t in range(0, indices.size(), 3):
			var a := poly[indices[t]]
			var b := poly[indices[t + 1]]
			var c := poly[indices[t + 2]]
			_tri(grass, Vector3(a.x, 0.03, a.y), Vector3(b.x, 0.03, b.y), Vector3(c.x, 0.03, c.y), _ground_uv(a), _ground_uv(b), _ground_uv(c))
	_commit_mesh("Plazas", grass, _textured("res://assets/textures/library/grass.png", Color(1.05, 1.12, 1.0)))
	_independencia()
	_matriz()


func _independencia_data() -> Dictionary:
	if not FileAccess.file_exists(INDEPENDENCIA):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(INDEPENDENCIA))
	if parsed is Dictionary:
		return parsed
	return {}


func _inside_independencia(point: Vector2) -> bool:
	return _plaza_shell.size() >= 3 and _contains(_plaza_shell, point)


func _matriz_data() -> Dictionary:
	if not FileAccess.file_exists(MATRIZ):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(MATRIZ))
	if parsed is Dictionary:
		return parsed
	return {}


func _inside_matriz(point: Vector2) -> bool:
	return _matriz_shell.size() >= 3 and _contains(_matriz_shell, point)


func _centroid(poly: PackedVector2Array) -> Vector2:
	var center := Vector2.ZERO
	for point in poly:
		center += point
	return center / float(poly.size())


func _independencia() -> void:
	if _plaza_shell.size() < 3:
		return
	var data := _independencia_data()
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fill_poly(stone, _plaza_shell, 0.02, 7.5)
	var grass := SurfaceTool.new()
	grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in data.get("lawns", []):
		var lawn := _ring(item)
		if lawn.size() >= 3:
			_fill_poly(grass, lawn, 0.05, 1.8)
	var walks := SurfaceTool.new()
	walks.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in data.get("paths", []):
		var line := _polyline(item)
		for i in range(line.size() - 1):
			_plaza_walk(walks, line[i], line[i + 1], 4.4, 0.07)
	_commit_mesh("Independencia", stone, _textured("res://assets/textures/library/sidewalk.png", Color(1.22, 1.18, 1.1)))
	_commit_mesh("Canteros", grass, _textured("res://assets/textures/library/grass.png", Color(1.05, 1.12, 1.0)))
	_commit_mesh("CaminosIndependencia", walks, _textured("res://assets/textures/library/sidewalk.png", Color(0.96, 0.9, 0.8)))
	_independencia_fountains(data.get("fountains", []))
	_independencia_monument(data.get("monument", []))
	_independencia_palms(data.get("trees", []))


func _plaza_walk(surface: SurfaceTool, a: Vector3, b: Vector3, width: float, y: float) -> void:
	var delta := b - a
	delta.y = 0.0
	if delta.length() < 0.2:
		return
	var side := Vector3(-delta.z, 0.0, delta.x).normalized() * (width * 0.5)
	var a_l := Vector3(a.x, y, a.z) + side
	var a_r := Vector3(a.x, y, a.z) - side
	var b_r := Vector3(b.x, y, b.z) - side
	var b_l := Vector3(b.x, y, b.z) + side
	_tri(surface, a_l, b_r, b_l, _world_uv(a_l, 6.5), _world_uv(b_r, 6.5), _world_uv(b_l, 6.5))
	_tri(surface, a_l, a_r, b_r, _world_uv(a_l, 6.5), _world_uv(a_r, 6.5), _world_uv(b_r, 6.5))


func _fill_poly(surface: SurfaceTool, poly: PackedVector2Array, y: float, meters: float) -> void:
	var ring := poly.duplicate()
	var indices := Geometry2D.triangulate_polygon(ring)
	if indices.is_empty():
		ring.reverse()
		indices = Geometry2D.triangulate_polygon(ring)
	if indices.is_empty():
		return
	for t in range(0, indices.size(), 3):
		var a := ring[indices[t]]
		var b := ring[indices[t + 1]]
		var c := ring[indices[t + 2]]
		_tri(surface, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), Vector2(a.x / meters, a.y / meters), Vector2(b.x / meters, b.y / meters), Vector2(c.x / meters, c.y / meters))


func _independencia_fountains(raw: Array) -> void:
	var rim := SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in raw:
		var poly := _ring(item)
		if poly.size() < 3:
			continue
		var center := _centroid(poly)
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			_wall_span(rim, a, b, 0.08, 0.72)
		var basin := _inset_ring(poly, 0.85)
		_fill_poly(water, basin, 0.46, 3.0)
		_block(water, Vector3(center.x, 1.15, center.y), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0.35, 1.3, 0.35))
	_commit_mesh("Fuentes", rim, _stone(Color(0.72, 0.7, 0.66)))
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.42, 0.66, 0.72)
	wet.roughness = 0.16
	wet.metallic = 0.28
	wet.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit_mesh("AguaFuentes", water, wet)


func _inset_ring(poly: PackedVector2Array, amount: float) -> PackedVector2Array:
	var center := _centroid(poly)
	var inset := PackedVector2Array()
	for point in poly:
		var delta := point - center
		var length := delta.length()
		if length <= amount + 0.3:
			inset.append(center + delta * 0.45)
		else:
			inset.append(point - delta / length * amount)
	return inset


func _wall_span(surface: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float) -> void:
	var bottom_a := Vector3(a.x, y0, a.y)
	var bottom_b := Vector3(b.x, y0, b.y)
	var top_a := Vector3(a.x, y1, a.y)
	var top_b := Vector3(b.x, y1, b.y)
	var normal := Vector3(a.y - b.y, 0.0, b.x - a.x).normalized()
	_tri_normal(surface, bottom_a, bottom_b, top_b, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), normal)
	_tri_normal(surface, bottom_a, top_b, top_a, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), normal)


func _independencia_monument(raw: Array) -> void:
	if raw.size() < 2:
		return
	var at := Vector2(float(raw[0]), float(raw[1]))
	var forward := Vector2(-1.0, 0.02).normalized()
	var right := Vector2(-forward.y, forward.x)
	var axis_x := Vector3(forward.x, 0.0, forward.y)
	var axis_z := Vector3(right.x, 0.0, right.y)
	var granite := SurfaceTool.new()
	granite.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bronze := SurfaceTool.new()
	bronze.begin(Mesh.PRIMITIVE_TRIANGLES)
	_block(granite, Vector3(at.x, 0.4, at.y), axis_x, axis_z, Vector3(18.0, 0.8, 14.0))
	_frustum(granite, Vector3(at.x, 0.0, at.y), axis_x, axis_z, 0.8, 1.7, Vector2(5.2, 3.6), Vector2(3.4, 2.3))
	var pedestal := at
	_block(granite, Vector3(pedestal.x, 5.3, pedestal.y), axis_x, axis_z, Vector3(3.4, 7.2, 2.5))
	_block(bronze, Vector3(pedestal.x, 3.5, pedestal.y), axis_x, axis_z, Vector3(3.7, 2.2, 2.8))
	var mastaba := at - forward * 7.2
	_frustum(granite, Vector3(mastaba.x, 0.0, mastaba.y), axis_x, axis_z, 0.45, 5.6, Vector2(3.4, 2.6), Vector2(1.35, 1.05))
	var stairs := SurfaceTool.new()
	stairs.begin(Mesh.PRIMITIVE_TRIANGLES)
	_independencia_stairs(stairs, at, forward, right, axis_x, axis_z)
	_commit_mesh("Escalinatas", stairs, _stone(Color(0.4, 0.38, 0.36)))
	_artigas_statue(bronze, at + forward * 0.15, axis_x, axis_z)
	var mesh := granite.commit()
	bronze.commit(mesh)
	var node := MeshInstance3D.new()
	node.name = "Artigas"
	node.mesh = mesh
	node.set_surface_override_material(0, _stone(Color(0.67, 0.65, 0.62)))
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.42, 0.32, 0.18)
	metal.metallic = 0.62
	metal.roughness = 0.42
	metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.set_surface_override_material(1, metal)
	add_child(node)
	var body := get_node_or_null("Solido") as StaticBody3D
	if body == null:
		return
	_monument_hit(body, at, axis_x, axis_z, Vector3(3.6, 9.0, 2.7), 4.6)
	_monument_hit(body, mastaba, axis_x, axis_z, Vector3(6.4, 5.4, 4.8), 2.8)


func _independencia_stairs(surface: SurfaceTool, at: Vector2, forward: Vector2, right: Vector2, axis_x: Vector3, axis_z: Vector3) -> void:
	for side_index in 2:
		var side := -1.0 if side_index == 0 else 1.0
		var origin: Vector2 = at + right * side * 5.1
		for step in 7:
			var along := forward * (float(step) - 3.0) * 0.9
			var spot: Vector2 = origin + along
			var height := 1.7 - float(step) * 0.16
			_block(surface, Vector3(spot.x, 0.8 + height * 0.5, spot.y), axis_x, axis_z, Vector3(0.82, height, 3.2))
		var cheek_a: Vector2 = origin - forward * 3.4
		var cheek_b: Vector2 = origin + forward * 3.4
		_block(surface, Vector3((cheek_a.x + cheek_b.x) * 0.5, 1.55, (cheek_a.y + cheek_b.y) * 0.5) + axis_z * side * 1.7, axis_x, axis_z, Vector3(7.4, 1.5, 0.42))


func _artigas_statue(surface: SurfaceTool, at: Vector2, axis_x: Vector3, axis_z: Vector3) -> void:
	var base := Vector3(at.x, 0.0, at.y)
	_block(surface, base + Vector3.UP * 10.5, axis_x, axis_z, Vector3(3.6, 1.35, 0.9))
	_block(surface, base + axis_x * 1.55 + Vector3.UP * 11.15, axis_x, axis_z, Vector3(1.15, 0.7, 0.42))
	_block(surface, base + axis_x * 2.15 + Vector3.UP * 11.45, axis_x, axis_z, Vector3(0.85, 0.42, 0.32))
	_block(surface, base - axis_x * 1.7 + Vector3.UP * 10.7, axis_x, axis_z, Vector3(0.7, 0.28, 0.22))
	for sx in [-0.55, 0.55]:
		for sz in [-0.28, 0.28]:
			_block(surface, base + axis_x * sx + axis_z * sz + Vector3.UP * 9.15, axis_x, axis_z, Vector3(0.28, 1.5, 0.26))
	_block(surface, base + Vector3.UP * 12.15, axis_x, axis_z, Vector3(0.7, 1.35, 0.85))
	_block(surface, base + Vector3.UP * 13.15, axis_x, axis_z, Vector3(1.15, 0.55, 1.25))
	_block(surface, base + axis_x * 0.15 + Vector3.UP * 13.7, axis_x, axis_z, Vector3(0.38, 0.42, 0.38))
	_block(surface, base + axis_x * 0.15 + Vector3.UP * 14.05, axis_x, axis_z, Vector3(0.7, 0.16, 0.7))


func _monument_hit(body: StaticBody3D, at: Vector2, axis_x: Vector3, axis_z: Vector3, size: Vector3, y: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var hit := CollisionShape3D.new()
	hit.shape = shape
	hit.transform = Transform3D(Basis(axis_x, Vector3.UP, axis_z), Vector3(at.x, y, at.y))
	body.add_child(hit)


func _frustum(surface: SurfaceTool, origin: Vector3, axis_x: Vector3, axis_z: Vector3, y0: float, y1: float, bottom: Vector2, top: Vector2) -> void:
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		low.append(origin + axis_x * corner.x * bottom.x + axis_z * corner.y * bottom.y + Vector3.UP * y0)
		high.append(origin + axis_x * corner.x * top.x + axis_z * corner.y * top.y + Vector3.UP * y1)
	for i in 4:
		var j := (i + 1) % 4
		var normal := ((low[j] - low[i]).cross(high[i] - low[i])).normalized()
		_tri_normal(surface, low[i], low[j], high[j], Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), normal)
		_tri_normal(surface, low[i], high[j], high[i], Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), normal)
	_tri_normal(surface, high[0], high[1], high[2], Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector3.UP)
	_tri_normal(surface, high[0], high[2], high[3], Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), Vector3.UP)


func _block(surface: SurfaceTool, center: Vector3, axis_x: Vector3, axis_z: Vector3, size: Vector3) -> void:
	var hx := axis_x * size.x * 0.5
	var hy := Vector3.UP * size.y * 0.5
	var hz := axis_z * size.z * 0.5
	var corners: Array[Vector3] = [
		center - hx - hy - hz, center + hx - hy - hz, center + hx - hy + hz, center - hx - hy + hz,
		center - hx + hy - hz, center + hx + hy - hz, center + hx + hy + hz, center - hx + hy + hz,
	]
	_quad(surface, corners[4], corners[5], corners[6], corners[7], Vector3.UP)
	_quad(surface, corners[0], corners[3], corners[2], corners[1], Vector3.DOWN)
	_quad(surface, corners[0], corners[1], corners[5], corners[4], -axis_z)
	_quad(surface, corners[2], corners[3], corners[7], corners[6], axis_z)
	_quad(surface, corners[1], corners[2], corners[6], corners[5], axis_x)
	_quad(surface, corners[3], corners[0], corners[4], corners[7], -axis_x)


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	_tri_normal(surface, a, b, c, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), normal)
	_tri_normal(surface, a, c, d, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), normal)


func _independencia_palms(raw: Array) -> void:
	var spots: Array[Vector3] = []
	for item in raw:
		if not (item is Array):
			continue
		var point: Array = item
		if point.size() < 2:
			continue
		var at := Vector2(float(point[0]), float(point[1]))
		if not _inside_independencia(at):
			continue
		var key := Vector2i(roundi(at.x / 5.5), roundi(at.y / 5.5))
		if _tree_spots.has(key):
			continue
		_tree_spots[key] = true
		spots.append(Vector3(at.x, 0.0, at.y))
	if spots.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = _palm_mesh()
	multi.instance_count = spots.size()
	for index in spots.size():
		var at := spots[index]
		var yaw := float(absi(int(at.x * 9.0 + at.z)) % 628) / 100.0
		var tall := 0.86 + float(absi(int(at.z * 5.0 - at.x)) % 30) / 100.0
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(1.0, tall, 1.0))
		multi.set_instance_transform(index, Transform3D(basis, at))
	var node := MultiMeshInstance3D.new()
	node.name = "Palmeras"
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sumar_vegetacion(node)
	_palm_count = spots.size()


func _matriz() -> void:
	if _matriz_shell.size() < 3:
		return
	var data := _matriz_data()
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fill_poly(stone, _matriz_shell, 0.02, 6.5)
	var ring := _ring(data.get("ring", []))
	if ring.size() >= 3:
		_fill_poly(stone, ring, 0.07, 3.5)
	var grass := SurfaceTool.new()
	grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in data.get("lawns", []):
		var lawn := _ring(item)
		if lawn.size() >= 3:
			_fill_poly(grass, lawn, 0.05, 1.6)
	var walks := SurfaceTool.new()
	walks.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in data.get("paths", []):
		var line := _polyline(item)
		for i in range(line.size() - 1):
			_plaza_walk(walks, line[i], line[i + 1], 5.6, 0.09)
	_commit_mesh("Matriz", stone, _textured("res://assets/textures/library/sidewalk.png", Color(1.12, 1.08, 1.0)))
	_commit_mesh("CespedMatriz", grass, _textured("res://assets/textures/library/grass.png", Color(1.02, 1.1, 0.96)))
	_commit_mesh("CaminosMatriz", walks, _textured("res://assets/textures/library/sidewalk.png", Color(0.86, 0.84, 0.8)))
	var fountain: Array = data.get("fountain", [])
	if fountain.size() >= 2:
		_matriz_fountain(Vector2(float(fountain[0]), float(fountain[1])))
	_matriz_benches(data.get("benches", []))
	_matriz_lamps(data.get("lamps", []))
	_matriz_planes(data.get("trees", []))
	_matriz_palms(data.get("palms", []))


func _matriz_fountain(at: Vector2) -> void:
	var marble := SurfaceTool.new()
	marble.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := PackedVector2Array()
	var basin := PackedVector2Array()
	var sides := 14
	for i in sides:
		var angle := TAU * float(i) / float(sides)
		rim.append(at + Vector2(cos(angle), sin(angle)) * 4.5)
		basin.append(at + Vector2(cos(angle), sin(angle)) * 3.75)
	for i in sides:
		_wall_span(marble, rim[i], rim[(i + 1) % sides], 0.1, 0.82)
	_fill_poly(water, basin, 0.46, 2.2)
	var axis_x := Vector3(1, 0, 0)
	var axis_z := Vector3(0, 0, 1)
	_block(marble, Vector3(at.x, 1.7, at.y), axis_x, axis_z, Vector3(1.2, 2.4, 1.2))
	_matriz_bowl(marble, at, 2.75, 1.9, 0.32)
	_block(marble, Vector3(at.x, 3.4, at.y), axis_x, axis_z, Vector3(0.72, 0.95, 0.72))
	_matriz_bowl(marble, at, 3.85, 1.2, 0.24)
	_block(marble, Vector3(at.x, 4.35, at.y), axis_x, axis_z, Vector3(0.42, 0.7, 0.42))
	_matriz_bowl(marble, at, 4.7, 0.68, 0.16)
	_block(marble, Vector3(at.x, 5.15, at.y), axis_x, axis_z, Vector3(0.32, 0.55, 0.24))
	for i in 4:
		var angle := TAU * float(i) / 4.0 + 0.35
		var spot := at + Vector2(cos(angle), sin(angle)) * 4.05
		_block(marble, Vector3(spot.x, 1.2, spot.y), axis_x, axis_z, Vector3(0.62, 0.75, 0.4))
	_commit_mesh("FuenteMatriz", marble, _stone(Color(0.92, 0.9, 0.86)))
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.42, 0.66, 0.74)
	wet.roughness = 0.14
	wet.metallic = 0.24
	wet.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit_mesh("AguaMatriz", water, wet)
	var body := get_node_or_null("Solido") as StaticBody3D
	if body == null:
		return
	var shape := CylinderShape3D.new()
	shape.radius = 4.45
	shape.height = 0.95
	var hit := CollisionShape3D.new()
	hit.shape = shape
	hit.position = Vector3(at.x, 0.5, at.y)
	body.add_child(hit)


func _matriz_bowl(surface: SurfaceTool, at: Vector2, y: float, radius: float, thick: float) -> void:
	var lower := _circle(at, radius, Vector2.RIGHT, y, 10)
	var upper := _circle(at, radius * 0.9, Vector2.RIGHT, y + thick, 10)
	_wall_ring(surface, lower, upper, at)
	var top := Vector3(at.x, y + thick, at.y)
	for i in upper.size():
		var a := upper[i]
		var b := upper[(i + 1) % upper.size()]
		_tri_normal(surface, a, b, top, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), Vector3.UP)


func _matriz_benches(raw: Array) -> void:
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in raw:
		if not (item is Array):
			continue
		var point: Array = item
		if point.size() < 4:
			continue
		var at := Vector2(float(point[0]), float(point[1]))
		var facing := Vector2(float(point[2]), float(point[3]))
		if facing.length() < 0.2:
			continue
		facing = facing.normalized()
		var side := Vector2(-facing.y, facing.x)
		var axis_x := Vector3(side.x, 0.0, side.y)
		var axis_z := Vector3(facing.x, 0.0, facing.y)
		_block(wood, Vector3(at.x, 0.48, at.y), axis_x, axis_z, Vector3(1.6, 0.08, 0.46))
		var back := at - facing * 0.2
		_block(wood, Vector3(back.x, 0.74, back.y), axis_x, axis_z, Vector3(1.6, 0.46, 0.07))
		for along_index in 2:
			for depth_index in 2:
				var along := -0.62 if along_index == 0 else 0.62
				var depth := -0.15 if depth_index == 0 else 0.15
				var leg := at + side * along + facing * depth
				_block(iron, Vector3(leg.x, 0.22, leg.y), axis_x, axis_z, Vector3(0.06, 0.44, 0.06))
	_commit_mesh("BancosMadera", wood, _stone(Color(0.45, 0.28, 0.14)))
	_commit_mesh("BancosHierro", iron, _stone(Color(0.16, 0.16, 0.17)))


func _matriz_lamps(raw: Array) -> void:
	var iron := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axis_x := Vector3(1, 0, 0)
	var axis_z := Vector3(0, 0, 1)
	for item in raw:
		if not (item is Array):
			continue
		var point: Array = item
		if point.size() < 2:
			continue
		var at := Vector2(float(point[0]), float(point[1]))
		_block(iron, Vector3(at.x, 1.55, at.y), axis_x, axis_z, Vector3(0.14, 3.1, 0.14))
		_matriz_globe(glow, Vector3(at.x, 3.28, at.y), 0.32)
	_commit_mesh("FarolesMatriz", iron, _stone(Color(0.1, 0.1, 0.11)))
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(0.96, 0.93, 0.82)
	lamp.emission_enabled = true
	lamp.emission = Color(0.9, 0.82, 0.6)
	lamp.emission_energy_multiplier = 0.45
	lamp.roughness = 0.32
	lamp.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit_mesh("GlobosMatriz", glow, lamp)


func _matriz_globe(surface: SurfaceTool, center: Vector3, radius: float) -> void:
	var sides := 6
	var top := center + Vector3.UP * radius
	var bottom := center - Vector3.UP * radius * 0.65
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var p0 := center + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1 := center + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		_tri_normal(surface, p0, p1, top, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), Vector3.UP)
		_tri_normal(surface, p1, p0, bottom, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), Vector3.DOWN)


func _matriz_planes(raw: Array) -> void:
	var spots: Array[Vector3] = []
	for item in raw:
		if not (item is Array):
			continue
		var point: Array = item
		if point.size() < 2:
			continue
		var at := Vector2(float(point[0]), float(point[1]))
		if not _inside_matriz(at):
			continue
		var key := Vector2i(roundi(at.x / 5.5), roundi(at.y / 5.5))
		if _tree_spots.has(key):
			continue
		_tree_spots[key] = true
		spots.append(Vector3(at.x, 0.0, at.y))
	if spots.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = _plane_mesh()
	multi.instance_count = spots.size()
	for index in spots.size():
		var at := spots[index]
		var yaw := float(absi(int(at.x * 11.0 + at.z * 5.0)) % 628) / 100.0
		var scale := 1.05 + float(absi(int(at.z * 3.0 - at.x)) % 28) / 100.0
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale, scale, scale))
		multi.set_instance_transform(index, Transform3D(basis, at))
		multi.set_instance_color(index, Color(0.94, 1.0, 0.92))
	var node := MultiMeshInstance3D.new()
	node.name = "Platanos"
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = material
	_sumar_vegetacion(node)
	_plane_count = spots.size()


func _plane_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.62, 0.66, 0.58)
	var shade := Color(0.08, 0.3, 0.1)
	var leaf := Color(0.2, 0.46, 0.16)
	var tip := Color(0.42, 0.62, 0.24)
	var sides := 6
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var outward := Vector3(cos((a0 + a1) * 0.5), 0.05, sin((a0 + a1) * 0.5))
		var p0 := Vector3(cos(a0) * 0.36, 0.0, sin(a0) * 0.36)
		var p1 := Vector3(cos(a1) * 0.36, 0.0, sin(a1) * 0.36)
		var t0 := Vector3(cos(a0) * 0.2, 7.1, sin(a0) * 0.2)
		var t1 := Vector3(cos(a1) * 0.2, 7.1, sin(a1) * 0.2)
		_tri_color(surface, p0, p1, t1, bark, outward)
		_tri_color(surface, p0, t1, t0, bark, outward)
	_foliage(surface, Vector3(0.0, 7.5, 0.0), 2.55, shade, leaf)
	_foliage(surface, Vector3(1.35, 7.85, 0.4), 1.7, leaf, tip)
	_foliage(surface, Vector3(-1.2, 7.95, -0.5), 1.55, leaf, tip)
	_foliage(surface, Vector3(0.15, 8.85, 0.05), 1.35, tip, Color(0.55, 0.72, 0.32))
	return surface.commit()


func _matriz_palms(raw: Array) -> void:
	var spots: Array[Vector3] = []
	for item in raw:
		if not (item is Array):
			continue
		var point: Array = item
		if point.size() < 2:
			continue
		var at := Vector2(float(point[0]), float(point[1]))
		if not _inside_matriz(at):
			continue
		var key := Vector2i(roundi(at.x / 5.5), roundi(at.y / 5.5))
		if _tree_spots.has(key):
			continue
		_tree_spots[key] = true
		spots.append(Vector3(at.x, 0.0, at.y))
	if spots.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = _palm_mesh()
	multi.instance_count = spots.size()
	for index in spots.size():
		var at := spots[index]
		var yaw := float(absi(int(at.x * 7.0 - at.z)) % 628) / 100.0
		var basis := Basis(Vector3.UP, yaw)
		multi.set_instance_transform(index, Transform3D(basis, at))
	var node := MultiMeshInstance3D.new()
	node.name = "PalmerasMatriz"
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sumar_vegetacion(node)
	_palm_count += spots.size()


func _palm_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.45, 0.32, 0.16)
	var leaf := Color(0.2, 0.48, 0.16)
	var tip := Color(0.45, 0.62, 0.22)
	var sides := 6
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var r0 := 0.42
		var r1 := 0.28
		var p0 := Vector3(cos(a0) * r0, 0.05, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, 0.05, sin(a1) * r0)
		var t0 := Vector3(cos(a0) * r1, 8.4, sin(a0) * r1)
		var t1 := Vector3(cos(a1) * r1, 8.4, sin(a1) * r1)
		surface.set_color(bark)
		_tri_normal(surface, p0, p1, t1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector3(cos(a0), 0, sin(a0)))
		surface.set_color(bark)
		_tri_normal(surface, p0, t1, t0, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), Vector3(cos(a0), 0, sin(a0)))
	for i in 8:
		var angle := TAU * float(i) / 8.0
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var crown := Vector3(0.0, 8.35, 0.0)
		var mid := dir * 1.7 + Vector3(0.0, 8.7, 0.0)
		var end := dir * 3.1 + Vector3(0.0, 7.55, 0.0)
		var side := Vector3(-dir.z, 0.0, dir.x) * 0.42
		surface.set_color(leaf)
		_tri_normal(surface, crown, mid + side, end, Vector2(0, 1), Vector2(0.5, 0.4), Vector2(1, 0), Vector3.UP)
		surface.set_color(tip)
		_tri_normal(surface, crown, end, mid - side, Vector2(0, 1), Vector2(1, 0), Vector2(0.5, 0.4), Vector3.UP)
	var mesh := surface.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.86
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	return mesh


func _paths(raw_paths: Array) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in raw_paths:
		if not (item is Dictionary):
			continue
		var pts := _polyline((item as Dictionary).get("pts", []))
		if pts.size() < 2:
			continue
		var inside := false
		for point in pts:
			if _in_plaza(Vector2(point.x, point.z)):
				inside = true
				break
		if not inside:
			continue
		_path_lines.append(pts)
		for i in range(pts.size() - 1):
			_ribbon(surface, pts[i], pts[i + 1], 2.2, 0.06)
	_commit_mesh("Caminos", surface, _textured("res://assets/textures/library/path.png", Color(1.2, 1.16, 1.08)))


func _trees(raw_trees: Array) -> void:
	var spots: Array[Vector3] = []
	for poly in _plaza_polys:
		var bounds := _poly_bounds(poly)
		var x := bounds.position.x + 2.2
		while x < bounds.position.x + bounds.size.x - 1.6:
			var z := bounds.position.y + 2.2
			while z < bounds.position.y + bounds.size.y - 1.6:
				var point := Vector2(x, z)
				if not _inside_independencia(point) and not _inside_matriz(point) and _contains(poly, point) and not _near_path(point, 1.6):
					_add_tree(spots, Vector3(point.x, 0.0, point.y))
				z += 4.8
			x += 4.8
	for item in raw_trees:
		if not (item is Array):
			continue
		var point: Array = item
		if point.size() < 2:
			continue
		var planted := Vector2(float(point[0]), float(point[1]))
		if _inside_independencia(planted) or _inside_matriz(planted):
			continue
		_add_tree(spots, Vector3(planted.x, 0.0, planted.y))
	for seed in _sidewalk_seeds:
		_add_tree(spots, seed)
	if spots.is_empty():
		_tree_count = _palm_count + _plane_count
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = _tree_mesh()
	multi.instance_count = spots.size()
	for index in spots.size():
		var at := spots[index]
		var yaw := float(absi(int(at.x * 13.0 + at.z * 7.0)) % 628) / 100.0
		var scale := 0.95 + float(absi(int(at.x * 3.0 - at.z)) % 45) / 100.0
		var tall := 1.15 + float(absi(int(at.z * 5.0 + at.x)) % 50) / 100.0
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale, scale * tall, scale))
		multi.set_instance_transform(index, Transform3D(basis, at))
		var shade := float(absi(int(at.x * 9.0 + at.z * 4.0)) % 18) / 100.0
		multi.set_instance_color(index, Color(0.92 - shade, 1.0, 0.9 - shade * 0.4))
	var node := MultiMeshInstance3D.new()
	node.name = "Arboles"
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.92
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = material
	_sumar_vegetacion(node)
	_tree_count = spots.size() + _palm_count + _plane_count


func _sumar_vegetacion(node: MultiMeshInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_to_group("vegetacion")
	Game.aplicar_corte_vegetacion(node)
	add_child(node)


func _add_tree(spots: Array[Vector3], at: Vector3) -> void:
	if spots.size() >= 4600:
		return
	var flat := Vector2(at.x, at.z)
	if _inside_matriz(flat):
		return
	var key := Vector2i(roundi(flat.x / 5.5), roundi(flat.y / 5.5))
	if _tree_spots.has(key):
		return
	if _water_cells.has(Vector2i(floori(flat.x / 16.0), floori(flat.y / 16.0))):
		return
	for poly in _footprints:
		if _contains(poly, flat):
			return
	_tree_spots[key] = true
	spots.append(Vector3(at.x, 0.0, at.z))


func _tree_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.32, 0.2, 0.11)
	var shade := Color(0.08, 0.28, 0.1)
	var leaf := Color(0.16, 0.42, 0.14)
	var tip := Color(0.34, 0.55, 0.2)
	_trunk(surface, bark)
	_foliage(surface, Vector3(0.0, 3.15, 0.0), 1.85, shade, leaf)
	_foliage(surface, Vector3(0.85, 3.55, 0.35), 1.25, leaf, tip)
	_foliage(surface, Vector3(-0.7, 3.7, -0.45), 1.15, leaf, tip)
	_foliage(surface, Vector3(0.15, 4.35, -0.15), 1.05, tip, Color(0.5, 0.68, 0.28))
	return surface.commit()


func _note_end(nodes: Dictionary, at: Vector3, other: Vector3, width: float) -> void:
	var key := "%d,%d" % [roundi(at.x / 3.0), roundi(at.z / 3.0)]
	var dir := other - at
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	dir = dir.normalized()
	if not nodes.has(key):
		nodes[key] = {"pos": at, "r": width * 0.5, "dirs": [dir]}
		return
	var node: Dictionary = nodes[key]
	node.r = maxf(float(node.r), width * 0.5)
	(node.dirs as Array).append(dir)


func _junction_radius(nodes: Dictionary, at: Vector3) -> float:
	var key := "%d,%d" % [roundi(at.x / 3.0), roundi(at.z / 3.0)]
	if not nodes.has(key):
		return 0.0
	var node: Dictionary = nodes[key]
	var dirs: Array = node.dirs
	if dirs.size() < 2:
		return 0.0
	if dirs.size() == 2 and (dirs[0] as Vector3).dot(dirs[1] as Vector3) < -0.9:
		return 0.0
	return float(node.r)


func _same_course(course: Dictionary, other: Dictionary) -> bool:
	var pts: PackedVector3Array = course.pts
	var line: PackedVector3Array = other.pts
	if pts.size() < 2 or line.size() < 2:
		return false
	var dir_a := pts[pts.size() - 1] - pts[0]
	var dir_b := line[line.size() - 1] - line[0]
	dir_a.y = 0.0
	dir_b.y = 0.0
	if dir_a.length() < 1.0 or dir_b.length() < 1.0:
		return false
	if absf(dir_a.normalized().dot(dir_b.normalized())) < 0.84:
		return false
	var near := 0
	for point in pts:
		var best := 1.0e9
		for i in range(line.size() - 1):
			best = minf(best, _dist_point_seg(point, line[i], line[i + 1]))
		if best < 3.4:
			near += 1
	return float(near) >= float(pts.size()) * 0.75


func _road_course(surface: SurfaceTool, pts: PackedVector3Array, width: float, y: float) -> void:
	var count := pts.size()
	if count < 2:
		return
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	var half := width * 0.5
	for i in count:
		var prev_dir := Vector3.ZERO
		var next_dir := Vector3.ZERO
		if i > 0:
			prev_dir = pts[i] - pts[i - 1]
			prev_dir.y = 0.0
		if i + 1 < count:
			next_dir = pts[i + 1] - pts[i]
			next_dir.y = 0.0
		if prev_dir.length() < 0.05:
			prev_dir = next_dir
		if next_dir.length() < 0.05:
			next_dir = prev_dir
		if prev_dir.length() < 0.05:
			prev_dir = Vector3(0.0, 0.0, -1.0)
			next_dir = prev_dir
		prev_dir = prev_dir.normalized()
		next_dir = next_dir.normalized()
		var side := Vector3(-prev_dir.z, 0.0, prev_dir.x) + Vector3(-next_dir.z, 0.0, next_dir.x)
		if side.length() < 0.08:
			side = Vector3(-next_dir.z, 0.0, next_dir.x)
		side = side.normalized()
		var scale := half
		var denom := side.dot(Vector3(-next_dir.z, 0.0, next_dir.x))
		if absf(denom) > 0.35:
			scale = clampf(half / denom, half * 0.55, half * 1.8)
		var at := Vector3(pts[i].x, y, pts[i].z)
		left.append(at + side * scale)
		right.append(at - side * scale)
	if left.size() != count:
		return
	var travelled := 0.0
	var tile := maxf(width, 6.0)
	for i in count - 1:
		var span := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
		if span < 0.2:
			continue
		var v0 := travelled / tile
		var v1 := (travelled + span) / tile
		_tri(surface, left[i], left[i + 1], right[i + 1], Vector2(0.0, v0), Vector2(0.0, v1), Vector2(1.0, v1))
		_tri(surface, left[i], right[i + 1], right[i], Vector2(0.0, v0), Vector2(1.0, v1), Vector2(1.0, v0))
		travelled += span


func _snap_junctions(ends: Array[Dictionary]) -> void:
	var nodes: Array[Dictionary] = []
	for item in ends:
		var end: Dictionary = item
		var at: Vector3 = end.at
		var joined := false
		for node in nodes:
			var pos: Vector3 = node.pos
			if Vector2(pos.x, pos.z).distance_to(Vector2(at.x, at.z)) > 8.0:
				continue
			var count := int(node.n) + 1
			node.pos = (pos * float(count - 1) + at) / float(count)
			node.n = count
			(node.members as Array).append(end)
			joined = true
			break
		if not joined:
			nodes.append({"pos": at, "n": 1, "members": [end]})
	for node in nodes:
		if int(node.n) < 2:
			continue
		var pos: Vector3 = node.pos
		for member in node.members:
			var end: Dictionary = member
			var course: Dictionary = end.course
			var pts: PackedVector3Array = course.pts
			var tip := int(end.tip)
			pts[tip] = Vector3(pos.x, pts[tip].y, pos.z)
			course.pts = pts


func _road_ribbon(surface: SurfaceTool, a: Vector3, b: Vector3, width: float, y: float) -> void:
	var delta := b - a
	delta.y = 0.0
	var length := delta.length()
	if length < 0.2:
		return
	var side := Vector3(-delta.z, 0.0, delta.x).normalized() * (width * 0.5)
	var along := length / maxf(width, 6.0)
	var a_l := Vector3(a.x, y, a.z) + side
	var a_r := Vector3(a.x, y, a.z) - side
	var b_r := Vector3(b.x, y, b.z) - side
	var b_l := Vector3(b.x, y, b.z) + side
	var u0 := 0.0
	var u1 := 1.0
	_tri(surface, a_l, b_l, b_r, Vector2(u0, 0.0), Vector2(u0, along), Vector2(u1, along))
	_tri(surface, a_l, b_r, a_r, Vector2(u0, 0.0), Vector2(u1, along), Vector2(u1, 0.0))


func _ribbon(surface: SurfaceTool, a: Vector3, b: Vector3, width: float, y: float) -> void:
	var delta := b - a
	delta.y = 0.0
	if delta.length() < 0.2:
		return
	var side := Vector3(-delta.z, 0.0, delta.x).normalized() * (width * 0.5)
	var a_l := Vector3(a.x, y, a.z) + side
	var a_r := Vector3(a.x, y, a.z) - side
	var b_r := Vector3(b.x, y, b.z) - side
	var b_l := Vector3(b.x, y, b.z) + side
	_tri(surface, a_l, b_l, b_r, _world_uv(a_l), _world_uv(b_l), _world_uv(b_r))
	_tri(surface, a_l, b_r, a_r, _world_uv(a_l), _world_uv(b_r), _world_uv(a_r))


func _walk_ribbon(surface: SurfaceTool, a: Vector3, b: Vector3, width: float, claimed: Dictionary) -> void:
	var delta := b - a
	delta.y = 0.0
	var length := delta.length()
	if length < 0.8:
		return
	var dir := delta / length
	var side := Vector3(-dir.z, 0.0, dir.x)
	var inner := width * 0.5 + 0.25
	var outer := inner + 2.05
	var cursor := 0.0
	while cursor < length:
		var step := minf(1.6, length - cursor)
		var from := a + dir * cursor
		var to := a + dir * (cursor + step)
		for sign_value in [-1.0, 1.0]:
			var sign := float(sign_value)
			var mid := (from + to) * 0.5 + side * sign * ((inner + outer) * 0.5)
			var key := Vector2i(roundi(mid.x / 1.5), roundi(mid.z / 1.5))
			if claimed.has(key):
				continue
			claimed[key] = true
			var offset := side * sign
			var y := 0.045
			var a0 := Vector3(from.x, y, from.z) + offset * inner
			var b0 := Vector3(to.x, y, to.z) + offset * inner
			var b1 := Vector3(to.x, y, to.z) + offset * outer
			var a1 := Vector3(from.x, y, from.z) + offset * outer
			_tri(surface, a0, b0, b1, _world_uv(a0, 6.5), _world_uv(b0, 6.5), _world_uv(b1, 6.5))
			_tri(surface, a0, b1, a1, _world_uv(a0, 6.5), _world_uv(b1, 6.5), _world_uv(a1, 6.5))
			if sign > 0.0 and int(cursor) % 16 == 0:
				_sidewalk_seeds.append(Vector3(mid.x, 0.0, mid.z))
		cursor += step


func _disc(surface: SurfaceTool, center: Vector3, radius: float, y: float) -> void:
	var hub := Vector3(center.x, y, center.z)
	var previous := hub + Vector3(radius, 0.0, 0.0)
	for i in 8:
		var angle := TAU * float(i + 1) / 8.0
		var point := hub + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		_tri(surface, hub, previous, point, _world_uv(hub), _world_uv(previous), _world_uv(point))
		previous = point


func _commit_mesh(node_name: String, surface: SurfaceTool, material: Material) -> void:
	var mesh := surface.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	add_child(node)


func _ground_uv(point: Vector2) -> Vector2:
	return Vector2(point.x / 1.8, point.y / 1.8)


func _world_uv(point: Vector3, meters: float = 1.7) -> Vector2:
	return Vector2(point.x / meters, point.z / meters)


func _road_priority(kind: String) -> int:
	match kind:
		"primary":
			return 5
		"secondary":
			return 4
		"tertiary":
			return 3
		"residential", "unclassified", "living_street":
			return 2
		"pedestrian":
			return 1
		_:
			return 0


func _dist_point_seg(point: Vector3, a: Vector3, b: Vector3) -> float:
	var delta := b - a
	delta.y = 0.0
	var span := delta.length_squared()
	if span < 0.01:
		return Vector2(point.x, point.z).distance_to(Vector2(a.x, a.z))
	var t := clampf(((point.x - a.x) * delta.x + (point.z - a.z) * delta.z) / span, 0.0, 1.0)
	var closest := Vector2(a.x, a.z) + Vector2(delta.x, delta.z) * t
	return Vector2(point.x, point.z).distance_to(closest)


func _in_plaza(point: Vector2) -> bool:
	for poly in _plaza_polys:
		if _contains(poly, point):
			return true
	return false


func _near_path(point: Vector2, reach: float) -> bool:
	for line in _path_lines:
		for i in range(line.size() - 1):
			if _dist_point_seg(Vector3(point.x, 0.0, point.y), line[i], line[i + 1]) < reach:
				return true
	return false


func _poly_bounds(poly: PackedVector2Array) -> Rect2:
	var min_x := poly[0].x
	var max_x := poly[0].x
	var min_z := poly[0].y
	var max_z := poly[0].y
	for point in poly:
		min_x = minf(min_x, point.x)
		max_x = maxf(max_x, point.x)
		min_z = minf(min_z, point.y)
		max_z = maxf(max_z, point.y)
	return Rect2(Vector2(min_x, min_z), Vector2(max_x - min_x, max_z - min_z))


func _tri_color(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, normal: Vector3) -> void:
	surface.set_normal(normal)
	surface.set_color(color)
	surface.add_vertex(a)
	surface.set_normal(normal)
	surface.set_color(color)
	surface.add_vertex(b)
	surface.set_normal(normal)
	surface.set_color(color)
	surface.add_vertex(c)


func _sidewalk(a: Vector3, b: Vector3, width: float, vertices: Array[Vector3], polygons: Array[PackedInt32Array]) -> void:
	var delta := b - a
	delta.y = 0.0
	if delta.length() < 0.8:
		return
	var dir := delta.normalized()
	var side := Vector3(-dir.z, 0.0, dir.x)
	var inner := width * 0.5 + 0.35
	var outer := inner + 2.1
	for sign_value in [-1.0, 1.0]:
		var sign := float(sign_value)
		var offset := side * sign
		var y := 0.08
		var corners: Array[Vector3] = [
			Vector3(a.x, y, a.z) + offset * inner,
			Vector3(b.x, y, b.z) + offset * inner,
			Vector3(b.x, y, b.z) + offset * outer,
			Vector3(a.x, y, a.z) + offset * outer,
		]
		var poly := PackedInt32Array()
		for corner in corners:
			poly.append(vertices.size())
			vertices.append(corner)
		polygons.append(poly)
		var mid := (corners[0] + corners[2]) * 0.5
		mid.y = 0.12
		if sign > 0.0 and wander_points.size() < 480:
			if wander_points.is_empty() or wander_points[wander_points.size() - 1].distance_to(mid) > 18.0:
				wander_points.append(mid)


func _buildings(buildings: Array) -> void:
	var roofs: Array[SurfaceTool] = []
	var bands: Array[SurfaceTool] = []
	for i in 3:
		var roof := SurfaceTool.new()
		roof.begin(Mesh.PRIMITIVE_TRIANGLES)
		roofs.append(roof)
		var band := SurfaceTool.new()
		band.begin(Mesh.PRIMITIVE_TRIANGLES)
		bands.append(band)
	var body := get_node("Solido") as StaticBody3D
	for item in buildings:
		var building: Dictionary = item
		var poly := _ring(building.get("poly", []))
		if poly.size() < 3 or _area(poly) < 18.0 or _area(poly) > 14000.0:
			continue
		var height := clampf(float(building.get("h", 9.6)), 2.8, 125.0)
		var building_name := str(building.get("name", ""))
		if building_name == "Palacio Salvo":
			if _palacio_salvo(body, poly, height):
				_footprints.append(poly)
				building_count += 1
			continue
		if building_name == "Teatro Solís":
			if _teatro_solis(body, poly, height):
				_footprints.append(poly)
				building_count += 1
			continue
		if building_name == "Catedral Metropolitana":
			if _catedral(body, poly):
				_footprints.append(poly)
				building_count += 1
			continue
		if building_name == "Torre Ejecutiva":
			if _torre_ejecutiva(body, poly, height):
				_footprints.append(poly)
				building_count += 1
			continue
		if building_name == "Torre Ejecutiva Edificio Anexo":
			if _torre_anexo(body, poly, height):
				_footprints.append(poly)
				building_count += 1
			continue
		if building_name == "Torre Ejecutiva Puente":
			if _torre_puente(poly):
				building_count += 1
			continue
		if building_name == "Radisson Victoria Plaza Torre Norte":
			if _radisson_norte(body, poly, height):
				_footprints.append(poly)
				building_count += 1
			continue
		if building_name == "Radisson Victoria Plaza Torre Sur":
			if _radisson_sur(body, poly, height):
				_footprints.append(poly)
				building_count += 1
			continue
		if building_name == "Radisson Victoria Plaza Puente":
			if _radisson_puente(poly):
				building_count += 1
			continue
		var style := absi(int(poly[0].x * 3.0 + poly[0].y * 5.0)) % 3
		if not _extrude(roofs[style], bands[style], poly, height, style):
			continue
		var shape := _prism(poly, height)
		if shape == null:
			continue
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		_footprints.append(poly)
		building_count += 1
	var holder := Node3D.new()
	holder.name = "Edificios"
	add_child(holder)
	for style in 3:
		var mesh := roofs[style].commit()
		if mesh == null:
			continue
		bands[style].commit(mesh)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.add_to_group("city_roof")
		if mesh.get_surface_count() > 0:
			node.set_surface_override_material(0, _roof_material(style))
		if mesh.get_surface_count() > 1:
			node.set_surface_override_material(1, _textured(FACADE_PATHS[style], Color.WHITE))
		holder.add_child(node)


func _radisson_norte(body: StaticBody3D, poly: PackedVector2Array, height: float) -> bool:
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := SurfaceTool.new()
	metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not _fill_poly_ok(roof, poly, height - 0.3):
		return false
	var centroid := _centroid(poly)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var length := a.distance_to(b)
		if length < 0.4:
			continue
		_wall_span(glass, a, b, 0.05, height - 0.35)
		var outward := _edge_out(a, b, centroid)
		var y := 4.4
		while y < height - 1.5:
			_ledge(metal, a, b, y, outward, 0.28, 0.16)
			y += 4.4
		if length > 8.0:
			_screen(metal, a, b, outward, 4.6, height - 1.2)
	return _finish_tower(body, poly, height, glass, roof, metal, "RadissonNorte", _blue_glass(), _stone(Color(0.9, 0.91, 0.93)))


func _radisson_sur(body: StaticBody3D, poly: PackedVector2Array, height: float) -> bool:
	var brick := SurfaceTool.new()
	brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var windows := SurfaceTool.new()
	windows.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not _fill_poly_ok(stone, poly, height - 0.25):
		return false
	var centroid := _centroid(poly)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var length := a.distance_to(b)
		if length < 0.4:
			continue
		_wall_span(stone, a, b, 0.05, 8.2)
		_wall_span(brick, a, b, 8.2, height - 0.3)
		var outward := _edge_out(a, b, centroid)
		var y := 9.4
		while y < height - 1.4:
			_ledge(windows, a, b, y, outward, 0.18, 1.15)
			y += 3.05
		if length > 8.0:
			_screen(brick, a, b, outward, 8.4, height - 1.0)
		if outward.y > 0.65 and length > 16.0:
			_portico(stone, stone, a, b, outward)
	var mesh := brick.commit()
	stone.commit(mesh)
	windows.commit(mesh)
	var node := MeshInstance3D.new()
	node.name = "RadissonSur"
	node.mesh = mesh
	node.set_surface_override_material(0, _stone(Color(0.58, 0.3, 0.22)))
	node.set_surface_override_material(1, _stone(Color(0.8, 0.74, 0.66)))
	var dark := _stone(Color(0.16, 0.18, 0.2))
	dark.roughness = 0.35
	dark.metallic = 0.2
	node.set_surface_override_material(2, dark)
	add_child(node)
	var shape := _prism(poly, height)
	if shape != null:
		var hit := CollisionShape3D.new()
		hit.shape = shape
		body.add_child(hit)
	return true


func _radisson_puente(poly: PackedVector2Array) -> bool:
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not _fill_poly_ok(deck, poly, 17.2):
		return false
	_fill_poly_ok(deck, poly, 7.4)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if a.distance_to(b) < 0.4:
			continue
		_wall_span(glass, a, b, 7.55, 17.0)
	var mesh := glass.commit()
	deck.commit(mesh)
	var node := MeshInstance3D.new()
	node.name = "RadissonPuente"
	node.mesh = mesh
	node.set_surface_override_material(0, _blue_glass())
	node.set_surface_override_material(1, _stone(Color(0.82, 0.84, 0.86)))
	add_child(node)
	return true


func _finish_tower(body: StaticBody3D, poly: PackedVector2Array, height: float, glass: SurfaceTool, roof: SurfaceTool, metal: SurfaceTool, node_name: String, glass_mat: Material, metal_mat: Material) -> bool:
	var mesh := glass.commit()
	roof.commit(mesh)
	metal.commit(mesh)
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.set_surface_override_material(0, glass_mat)
	node.set_surface_override_material(1, _stone(Color(0.86, 0.88, 0.9)))
	node.set_surface_override_material(2, metal_mat)
	add_child(node)
	var shape := _prism(poly, height)
	if shape != null:
		var hit := CollisionShape3D.new()
		hit.shape = shape
		body.add_child(hit)
	return true


func _blue_glass() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.38, 0.58, 0.78)
	material.metallic = 0.55
	material.roughness = 0.08
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _torre_ejecutiva(body: StaticBody3D, poly: PackedVector2Array, height: float) -> bool:
	return _presidencia(body, poly, height, true)


func _torre_anexo(body: StaticBody3D, poly: PackedVector2Array, height: float) -> bool:
	return _presidencia(body, poly, height, false)


func _presidencia(body: StaticBody3D, poly: PackedVector2Array, height: float, tower: bool) -> bool:
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var concrete := SurfaceTool.new()
	concrete.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := SurfaceTool.new()
	metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not _fill_poly_ok(concrete, poly, height - 0.35):
		return false
	var centroid := _centroid(poly)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var span := b - a
		var length := span.length()
		if length < 0.4:
			continue
		_wall_span(glass, a, b, 0.05, height - 0.4)
		var outward := _edge_out(a, b, centroid)
		var y := 8.6 if tower else 3.2
		var step := 3.35 if tower else 3.25
		while y < height - 1.1:
			_ledge(concrete, a, b, y, outward, 0.42, 0.26)
			y += step
		var front := outward.dot(Vector2(0.0, -1.0))
		var screen := false
		if tower and absf(outward.y) > 0.72 and length > 10.0:
			screen = true
		elif not tower and absf(outward.x) > 0.7 and length > 8.0:
			screen = true
		if screen:
			_screen(metal, a, b, outward, 8.8 if tower else 3.3, height - 1.4)
		if tower and front > 0.72 and length > 14.0:
			_portico(stone, concrete, a, b, outward)
	var mesh := glass.commit()
	concrete.commit(mesh)
	metal.commit(mesh)
	if tower:
		stone.commit(mesh)
	var node := MeshInstance3D.new()
	node.name = "TorreEjecutiva" if tower else "TorreAnexo"
	node.mesh = mesh
	node.set_surface_override_material(0, _glass_mat())
	node.set_surface_override_material(1, _stone(Color(0.78, 0.76, 0.73)))
	node.set_surface_override_material(2, _metal_mat())
	if tower:
		node.set_surface_override_material(3, _stone(Color(0.88, 0.86, 0.82)))
	add_child(node)
	var shape := _prism(poly, height)
	if shape != null:
		var hit := CollisionShape3D.new()
		hit.shape = shape
		body.add_child(hit)
	return true


func _torre_puente(poly: PackedVector2Array) -> bool:
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var concrete := SurfaceTool.new()
	concrete.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not _fill_poly_ok(concrete, poly, 14.0):
		return false
	_fill_poly_ok(concrete, poly, 6.5)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if a.distance_to(b) < 0.4:
			continue
		_wall_span(glass, a, b, 6.6, 13.85)
	var mesh := glass.commit()
	concrete.commit(mesh)
	var node := MeshInstance3D.new()
	node.name = "TorrePuente"
	node.mesh = mesh
	node.set_surface_override_material(0, _glass_mat())
	node.set_surface_override_material(1, _stone(Color(0.76, 0.75, 0.72)))
	add_child(node)
	return true


func _fill_poly_ok(surface: SurfaceTool, poly: PackedVector2Array, y: float) -> bool:
	var ring := poly.duplicate()
	var indices := Geometry2D.triangulate_polygon(ring)
	if indices.is_empty():
		ring.reverse()
		indices = Geometry2D.triangulate_polygon(ring)
	if indices.is_empty():
		return false
	for t in range(0, indices.size(), 3):
		var a := ring[indices[t]]
		var b := ring[indices[t + 1]]
		var c := ring[indices[t + 2]]
		_tri(surface, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), Vector2(a.x, a.y) / 4.0, Vector2(b.x, b.y) / 4.0, Vector2(c.x, c.y) / 4.0)
	return true


func _edge_out(a: Vector2, b: Vector2, centroid: Vector2) -> Vector2:
	var away := (a + b) * 0.5 - centroid
	if away.length() < 0.05:
		return Vector2(0.0, -1.0)
	return away.normalized()


func _ledge(surface: SurfaceTool, a: Vector2, b: Vector2, y: float, outward: Vector2, depth: float, thick: float) -> void:
	var along := b - a
	var length := along.length()
	if length < 0.4:
		return
	var axis_x := Vector3(along.x / length, 0.0, along.y / length)
	var axis_z := Vector3(outward.x, 0.0, outward.y)
	var mid := (a + b) * 0.5 + outward * (depth * 0.5)
	_block(surface, Vector3(mid.x, y, mid.y), axis_x, axis_z, Vector3(length, thick, depth))


func _screen(surface: SurfaceTool, a: Vector2, b: Vector2, outward: Vector2, y0: float, y1: float) -> void:
	var along := b - a
	var length := along.length()
	var count := maxi(int(length / 3.1), 2)
	var axis_x := Vector3(along.x / length, 0.0, along.y / length)
	var axis_z := Vector3(outward.x, 0.0, outward.y)
	for i in count:
		var point := a.lerp(b, (float(i) + 0.5) / float(count)) + outward * 0.72
		_block(surface, Vector3(point.x, (y0 + y1) * 0.5, point.y), axis_x, axis_z, Vector3(0.12, y1 - y0, 0.7))


func _portico(stone: SurfaceTool, beam: SurfaceTool, a: Vector2, b: Vector2, outward: Vector2) -> void:
	var length := a.distance_to(b)
	var count := maxi(int(length / 4.1), 4)
	for i in count:
		var point := a.lerp(b, (float(i) + 0.5) / float(count)) + outward * 1.25
		_solis_column(stone, point, 0.46, 7.35)
	var along := b - a
	var axis_x := Vector3(along.x / length, 0.0, along.y / length)
	var axis_z := Vector3(outward.x, 0.0, outward.y)
	var mid := (a + b) * 0.5 + outward * 0.7
	_block(beam, Vector3(mid.x, 7.55, mid.y), axis_x, axis_z, Vector3(length, 0.7, 1.7))


func _glass_mat() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.58, 0.72, 0.78)
	material.metallic = 0.42
	material.roughness = 0.16
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _metal_mat() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.78, 0.8, 0.82)
	material.metallic = 0.72
	material.roughness = 0.32
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _teatro_solis(body: StaticBody3D, poly: PackedVector2Array, _height: float) -> bool:
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var band := SurfaceTool.new()
	band.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not _extrude(roof, band, poly, 15.5, 0):
		return false
	var centroid := Vector2.ZERO
	for point in poly:
		centroid += point
	centroid /= float(poly.size())
	var hall := PackedVector2Array()
	for point in poly:
		hall.append(centroid.lerp(point, 0.56))
	var hall_roof := SurfaceTool.new()
	hall_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hall_band := SurfaceTool.new()
	hall_band.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hall_ok := _extrude(hall_roof, hall_band, hall, 23.0, 0)
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	_solis_portico(stone, poly, centroid)
	var mesh := roof.commit()
	band.commit(mesh)
	if hall_ok:
		hall_roof.commit(mesh)
		hall_band.commit(mesh)
	stone.commit(mesh)
	var node := MeshInstance3D.new()
	node.name = "TeatroSolis"
	node.mesh = mesh
	node.add_to_group("city_roof")
	node.set_surface_override_material(0, _roof_material(0))
	node.set_surface_override_material(1, _textured(FACADE_PATHS[0], Color(1.02, 0.98, 0.92)))
	if hall_ok:
		node.set_surface_override_material(2, _roof_material(0))
		node.set_surface_override_material(3, _textured(FACADE_PATHS[2], Color(0.96, 0.95, 0.93)))
		node.set_surface_override_material(4, _stone(Color(0.93, 0.9, 0.82)))
	else:
		node.set_surface_override_material(2, _stone(Color(0.93, 0.9, 0.82)))
	add_child(node)
	var podium_shape := _prism(poly, 15.5)
	if podium_shape != null:
		var podium_hit := CollisionShape3D.new()
		podium_hit.shape = podium_shape
		body.add_child(podium_hit)
	var hall_shape := _prism(hall, 23.0)
	if hall_shape != null:
		var hall_hit := CollisionShape3D.new()
		hall_hit.shape = hall_shape
		body.add_child(hall_hit)
	return true


func _solis_portico(surface: SurfaceTool, poly: PackedVector2Array, centroid: Vector2) -> void:
	var door := Vector2(562.83, 76.94)
	var index := 0
	var best := 1.0e9
	for i in poly.size():
		var distance := poly[i].distance_squared_to(door)
		if distance < best:
			best = distance
			index = i
	var a := poly[(index + poly.size() - 1) % poly.size()]
	var b := poly[(index + 1) % poly.size()]
	var span := b - a
	var length := span.length()
	if length < 6.0:
		return
	var along := span / length
	var mid := (a + b) * 0.5
	var inward := centroid - mid
	if inward.length() < 0.2:
		return
	inward = inward.normalized()
	var outward := -inward
	var out3 := Vector3(outward.x, 0.0, outward.y)
	for i in 6:
		var t := (float(i) + 0.5) / 6.0
		var base := a.lerp(b, t) + outward * 1.65
		_solis_column(surface, base, 0.48, 13.1)
	var y := 13.15
	var left := Vector3(a.x, y, a.y) + out3 * 1.85
	var right := Vector3(b.x, y, b.y) + out3 * 1.85
	var apex := Vector3(mid.x, y + 4.6, mid.y) + out3 * 1.85
	var thick := out3 * 1.15
	_tri_normal(surface, left, right, apex, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), out3)
	_tri_normal(surface, left - thick, apex - thick, right - thick, Vector2(0, 0), Vector2(0.5, 1), Vector2(1, 0), -out3)
	_tri_normal(surface, left, apex, apex - thick, Vector2(0, 0), Vector2(1, 1), Vector2(1, 0), Vector3(-along.y, 0, along.x))
	_tri_normal(surface, left, apex - thick, left - thick, Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector3(-along.y, 0, along.x))
	_tri_normal(surface, right, apex - thick, apex, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector3(along.y, 0, -along.x))
	_tri_normal(surface, right, right - thick, apex - thick, Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Vector3(along.y, 0, -along.x))


func _solis_column(surface: SurfaceTool, at: Vector2, radius: float, height: float) -> void:
	var sides := 6
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var p0 := Vector3(at.x + cos(a0) * radius, 0.15, at.y + sin(a0) * radius)
		var p1 := Vector3(at.x + cos(a1) * radius, 0.15, at.y + sin(a1) * radius)
		var t0 := Vector3(p0.x, height, p0.z)
		var t1 := Vector3(p1.x, height, p1.z)
		var normal := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		_tri_normal(surface, p0, p1, t1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), normal)
		_tri_normal(surface, p0, t1, t0, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), normal)


func _catedral(body: StaticBody3D, poly: PackedVector2Array) -> bool:
	if poly.size() < 4:
		return false
	var centroid := Vector2.ZERO
	for point in poly:
		centroid += point
	centroid /= float(poly.size())
	var toward := Vector2(343.13, -32.94) - centroid
	if toward.length() < 1.0:
		return false
	toward = toward.normalized()
	var axis := Vector2.ZERO
	var best := 0.0
	for i in poly.size():
		var edge := poly[(i + 1) % poly.size()] - poly[i]
		if edge.length() > best:
			best = edge.length()
			axis = edge
	if axis.length() < 1.0:
		return false
	axis = axis.normalized()
	if axis.dot(toward) < 0.0:
		axis = -axis
	var right := Vector2(-axis.y, axis.x)
	var axis_x := Vector3(axis.x, 0.0, axis.y)
	var axis_z := Vector3(right.x, 0.0, right.y)
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tile := SurfaceTool.new()
	tile.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := SurfaceTool.new()
	dark.begin(Mesh.PRIMITIVE_TRIANGLES)
	_block(stone, _nave_point(axis, right, 232.6, 121.05, 8.2), axis_x, axis_z, Vector3(66.2, 16.4, 29.4))
	_block(roof, _nave_point(axis, right, 232.6, 121.05, 16.55), axis_x, axis_z, Vector3(66.8, 0.32, 30.0))
	_block(stone, _nave_point(axis, right, 268.0, 121.25, 8.7), axis_x, axis_z, Vector3(8.8, 17.4, 40.6))
	_block(stone, _nave_point(axis, right, 269.0, 104.6, 14.2), axis_x, axis_z, Vector3(7.5, 28.4, 7.3))
	_block(stone, _nave_point(axis, right, 269.0, 137.9, 14.2), axis_x, axis_z, Vector3(7.5, 28.4, 7.3))
	_block(stone, _nave_point(axis, right, 269.0, 104.6, 29.4), axis_x, axis_z, Vector3(6.2, 3.0, 6.0))
	_block(stone, _nave_point(axis, right, 269.0, 137.9, 29.4), axis_x, axis_z, Vector3(6.2, 3.0, 6.0))
	_block(dark, _nave_point(axis, right, 272.65, 104.6, 29.3), axis_x, axis_z, Vector3(0.35, 2.1, 1.5))
	_block(dark, _nave_point(axis, right, 272.65, 137.9, 29.3), axis_x, axis_z, Vector3(0.35, 2.1, 1.5))
	for i in 6:
		var across := lerpf(113.6, 128.7, (float(i) + 0.5) / 6.0)
		_column_span(stone, _nave_flat(axis, right, 271.55, across), 0.5, 1.2, 14.6)
	_block(stone, _nave_point(axis, right, 271.15, 121.15, 15.3), axis_x, axis_z, Vector3(1.7, 1.2, 18.2))
	_catedral_pediment(stone, axis, right)
	for step in 4:
		var rise := 0.28 * float(4 - step)
		var along := 272.7 - float(step) * 0.55
		_block(stone, _nave_point(axis, right, along, 121.15, rise * 0.5), axis_x, axis_z, Vector3(0.55, rise, 19.5))
	_block(dark, _nave_point(axis, right, 272.4, 121.15, 2.85), axis_x, axis_z, Vector3(0.28, 4.3, 2.3))
	_block(dark, _nave_point(axis, right, 272.4, 116.5, 2.25), axis_x, axis_z, Vector3(0.24, 3.1, 1.45))
	_block(dark, _nave_point(axis, right, 272.4, 125.8, 2.25), axis_x, axis_z, Vector3(0.24, 3.1, 1.45))
	for index in 7:
		var along_window := 208.5 + float(index) * 7.2
		_block(dark, _nave_point(axis, right, along_window, 106.2, 8.7), axis_x, axis_z, Vector3(1.05, 3.3, 0.28))
		_block(dark, _nave_point(axis, right, along_window, 135.9, 8.7), axis_x, axis_z, Vector3(1.05, 3.3, 0.28))
	for index in 6:
		var pier := 211.0 + float(index) * 8.0
		_block(stone, _nave_point(axis, right, pier, 136.5, 8.2), axis_x, axis_z, Vector3(1.25, 16.2, 0.65))
	_catedral_dome(tile, _nave_flat(axis, right, 247.5, 121.05), 16.6, 6.3, 5.8, 8.6)
	_catedral_dome(tile, _nave_flat(axis, right, 269.0, 104.6), 30.7, 3.05, 2.2, 4.2)
	_catedral_dome(tile, _nave_flat(axis, right, 269.0, 137.9), 30.7, 3.05, 2.2, 4.2)
	_block(stone, _nave_point(axis, right, 271.2, 121.15, 20.55), axis_x, axis_z, Vector3(0.22, 1.35, 0.14))
	_block(stone, _nave_point(axis, right, 271.2, 121.15, 20.95), axis_x, axis_z, Vector3(0.14, 0.2, 0.78))
	var mesh := stone.commit()
	roof.commit(mesh)
	tile.commit(mesh)
	dark.commit(mesh)
	var node := MeshInstance3D.new()
	node.name = "Catedral"
	node.mesh = mesh
	node.set_surface_override_material(0, _stone(Color(0.9, 0.87, 0.79)))
	node.set_surface_override_material(1, _stone(Color(0.4, 0.38, 0.36)))
	var glaze := StandardMaterial3D.new()
	glaze.albedo_color = Color(0.73, 0.82, 0.86)
	glaze.roughness = 0.36
	glaze.metallic = 0.1
	glaze.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.set_surface_override_material(2, glaze)
	node.set_surface_override_material(3, _stone(Color(0.12, 0.11, 0.1)))
	add_child(node)
	_box_hit(body, _nave_point(axis, right, 232.6, 121.05, 8.2), axis_x, axis_z, Vector3(66.2, 16.4, 29.4))
	_box_hit(body, _nave_point(axis, right, 268.0, 121.25, 9.0), axis_x, axis_z, Vector3(8.8, 18.0, 40.6))
	_box_hit(body, _nave_point(axis, right, 269.0, 104.6, 16.0), axis_x, axis_z, Vector3(7.5, 32.0, 7.3))
	_box_hit(body, _nave_point(axis, right, 269.0, 137.9, 16.0), axis_x, axis_z, Vector3(7.5, 32.0, 7.3))
	return true


func _nave_flat(axis: Vector2, right: Vector2, along: float, across: float) -> Vector2:
	return axis * along + right * across


func _nave_point(axis: Vector2, right: Vector2, along: float, across: float, y: float) -> Vector3:
	var flat := _nave_flat(axis, right, along, across)
	return Vector3(flat.x, y, flat.y)


func _column_span(surface: SurfaceTool, at: Vector2, radius: float, y0: float, y1: float) -> void:
	var sides := 8
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var p0 := Vector3(at.x + cos(a0) * radius, y0, at.y + sin(a0) * radius)
		var p1 := Vector3(at.x + cos(a1) * radius, y0, at.y + sin(a1) * radius)
		var t0 := Vector3(p0.x, y1, p0.z)
		var t1 := Vector3(p1.x, y1, p1.z)
		var normal := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		_tri_normal(surface, p0, p1, t1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), normal)
		_tri_normal(surface, p0, t1, t0, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), normal)


func _catedral_pediment(surface: SurfaceTool, axis: Vector2, right: Vector2) -> void:
	var outward := Vector3(axis.x, 0.0, axis.y)
	var along := Vector3(right.x, 0.0, right.y)
	var left := _nave_point(axis, right, 271.7, 112.6, 15.9)
	var right_point := _nave_point(axis, right, 271.7, 129.7, 15.9)
	var apex := _nave_point(axis, right, 271.7, 121.15, 19.55)
	var thick := -outward * 1.05
	_tri_normal(surface, left, right_point, apex, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), outward)
	_tri_normal(surface, left + thick, apex + thick, right_point + thick, Vector2(0, 0), Vector2(0.5, 1), Vector2(1, 0), -outward)
	_tri_normal(surface, left, apex, apex + thick, Vector2(0, 0), Vector2(1, 1), Vector2(1, 0), along)
	_tri_normal(surface, left, apex + thick, left + thick, Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), along)
	_tri_normal(surface, right_point, apex + thick, apex, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), -along)
	_tri_normal(surface, right_point, right_point + thick, apex + thick, Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), -along)


func _catedral_dome(surface: SurfaceTool, center: Vector2, y0: float, radius: float, drum: float, rise: float) -> void:
	var facing := Vector2.RIGHT
	_wall_ring(surface, _circle(center, radius, facing, y0, 12), _circle(center, radius, facing, y0 + drum, 12), center)
	var prev := _circle(center, radius * 0.96, facing, y0 + drum, 12)
	for step in 4:
		var t := float(step + 1) / 4.0
		var ang := t * PI * 0.5
		var y := y0 + drum + sin(ang) * rise
		if step == 3:
			var tip := Vector3(center.x, y, center.y)
			for i in prev.size():
				var a := prev[i]
				var b := prev[(i + 1) % prev.size()]
				var outward := Vector3(a.x - center.x, 0.4, a.z - center.y).normalized()
				_tri_normal(surface, a, b, tip, Vector2(float(i), 0.2), Vector2(float(i + 1), 0.2), Vector2(float(i) + 0.5, 1.0), outward)
			break
		var nxt := _circle(center, cos(ang) * radius * 0.96, facing, y, 12)
		_wall_ring(surface, prev, nxt, center)
		prev = nxt
	var crown := y0 + drum + rise
	_block(surface, Vector3(center.x, crown + 0.7, center.y), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0.16, 1.15, 0.1))
	_block(surface, Vector3(center.x, crown + 1.05, center.y), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0.1, 0.16, 0.62))


func _box_hit(body: StaticBody3D, center: Vector3, axis_x: Vector3, axis_z: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var hit := CollisionShape3D.new()
	hit.shape = shape
	hit.transform = Transform3D(Basis(axis_x, Vector3.UP, axis_z).orthonormalized(), center)
	body.add_child(hit)


func _palacio_salvo(body: StaticBody3D, poly: PackedVector2Array, podium: float) -> bool:
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var band := SurfaceTool.new()
	band.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not _extrude(roof, band, poly, podium, 0):
		return false
	var facing := Vector2(-1.0, -0.15).normalized()
	var anchor := _salvo_anchor(poly, facing)
	var center := Vector2(anchor.x, anchor.y)
	var fit := anchor.z / 9.0
	var shaft := SurfaceTool.new()
	shaft.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dome := SurfaceTool.new()
	dome.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := podium - 0.45
	var rises: Array[float] = [6.2, 22.0, 3.4, 11.5, 5.2]
	var halves: Array[float] = [9.0, 7.45, 8.25, 7.15, 6.05]
	var cuts: Array[float] = [0.16, 0.16, 0.16, 0.2, 0.36]
	for index in rises.size():
		var next_y := y + rises[index]
		var wide := halves[index] * fit
		var lower := _chamfer(center, wide, facing, y, cuts[index])
		var upper := _chamfer(center, wide, facing, next_y, cuts[index])
		_wall_ring(shaft, lower, upper, center)
		if index + 1 < rises.size():
			_ledge_of(dome, upper, _chamfer(center, halves[index + 1] * fit, facing, next_y, cuts[index + 1]))
		y = next_y
	var dome_r := 6.35 * fit
	_ledge_of(dome, _chamfer(center, halves[halves.size() - 1] * fit, facing, y, cuts[cuts.size() - 1]), _circle(center, dome_r, facing, y, 8))
	_salvo_dome(dome, center, y, dome_r, 13.0, facing)
	var mesh := roof.commit()
	band.commit(mesh)
	shaft.commit(mesh)
	dome.commit(mesh)
	var node := MeshInstance3D.new()
	node.name = "PalacioSalvo"
	node.mesh = mesh
	node.add_to_group("city_roof")
	node.set_surface_override_material(0, _roof_material(0))
	node.set_surface_override_material(1, _textured(FACADE_PATHS[0], Color(0.96, 0.93, 0.86)))
	node.set_surface_override_material(2, _textured(FACADE_PATHS[0], Color(0.98, 0.95, 0.88)))
	node.set_surface_override_material(3, _stone(Color(0.9, 0.87, 0.78)))
	add_child(node)
	var podium_shape := _prism(poly, podium)
	if podium_shape != null:
		var podium_hit := CollisionShape3D.new()
		podium_hit.shape = podium_shape
		body.add_child(podium_hit)
	var tower := PackedVector2Array()
	for point in _chamfer(center, anchor.z, facing, 0.0, 0.16):
		tower.append(Vector2(point.x, point.z))
	var tower_shape := _prism(tower, 100.0)
	if tower_shape != null:
		var tower_hit := CollisionShape3D.new()
		tower_hit.shape = tower_shape
		body.add_child(tower_hit)
	return true


func _salvo_anchor(poly: PackedVector2Array, facing: Vector2) -> Vector3:
	var centroid := Vector2.ZERO
	for point in poly:
		centroid += point
	centroid /= float(poly.size())
	var plaza := Vector2(695.0, -44.0)
	var corner := poly[0]
	var best := corner.distance_squared_to(plaza)
	for point in poly:
		var distance := point.distance_squared_to(plaza)
		if distance < best:
			best = distance
			corner = point
	var half := 10.5
	while half >= 6.5:
		var along := 0.18
		while along <= 0.62:
			var at := corner.lerp(centroid, along)
			if _points_inside(poly, _chamfer(at, half, facing, 0.0, 0.16)):
				return Vector3(at.x, at.y, half)
			along += 0.025
		half -= 0.25
	var fallback := corner.lerp(centroid, 0.42)
	return Vector3(fallback.x, fallback.y, 6.5)


func _chamfer(center: Vector2, half: float, facing: Vector2, y: float, cut: float) -> PackedVector3Array:
	var forward := facing.normalized()
	var side := Vector2(-forward.y, forward.x)
	var trim := half * cut
	var locals: Array[Vector2] = [
		Vector2(-half + trim, half),
		Vector2(half - trim, half),
		Vector2(half, half - trim),
		Vector2(half, -half + trim),
		Vector2(half - trim, -half),
		Vector2(-half + trim, -half),
		Vector2(-half, -half + trim),
		Vector2(-half, half - trim),
	]
	var ring := PackedVector3Array()
	for local in locals:
		var world := center + side * local.x + forward * local.y
		ring.append(Vector3(world.x, y, world.y))
	return ring


func _points_inside(poly: PackedVector2Array, ring: PackedVector3Array) -> bool:
	for point in ring:
		if not _contains(poly, Vector2(point.x, point.z)):
			return false
	return true


func _ledge_of(surface: SurfaceTool, outer: PackedVector3Array, inner: PackedVector3Array) -> void:
	var count := mini(outer.size(), inner.size())
	for i in count:
		var a := outer[i]
		var b := outer[(i + 1) % count]
		var c := inner[(i + 1) % count]
		var d := inner[i]
		_tri_normal(surface, a, b, c, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z), Vector3.UP)
		_tri_normal(surface, a, c, d, Vector2(a.x, a.z), Vector2(c.x, c.z), Vector2(d.x, d.z), Vector3.UP)


func _circle(center: Vector2, radius: float, facing: Vector2, y: float, sides: int) -> PackedVector3Array:
	var ring := PackedVector3Array()
	var angle0 := atan2(facing.y, facing.x) - PI / float(sides)
	for i in sides:
		var angle := angle0 + TAU * float(i) / float(sides)
		var rib := 1.0
		if sides > 8 and i % 2 == 0:
			rib = 1.045
		ring.append(Vector3(center.x + cos(angle) * radius * rib, y, center.y + sin(angle) * radius * rib))
	return ring


func _wall_ring(surface: SurfaceTool, lower: PackedVector3Array, upper: PackedVector3Array, center: Vector2) -> void:
	var count := lower.size()
	for i in count:
		var a := lower[i]
		var b := lower[(i + 1) % count]
		var c := upper[(i + 1) % count]
		var d := upper[i]
		var mid := (a + b) * 0.5
		var outward := Vector3(mid.x - center.x, 0.0, mid.z - center.y).normalized()
		var u1 := a.distance_to(b) / 3.4
		var v0 := a.y / 3.6
		var v1 := d.y / 3.6
		_tri_normal(surface, a, b, c, Vector2(0.0, v0), Vector2(u1, v0), Vector2(u1, v1), outward)
		_tri_normal(surface, a, c, d, Vector2(0.0, v0), Vector2(u1, v1), Vector2(0.0, v1), outward)


func _salvo_dome(surface: SurfaceTool, center: Vector2, y0: float, radius: float, height: float, facing: Vector2) -> void:
	var sides := 12
	var rings := 6
	var prev := _circle(center, radius, facing, y0, sides)
	for step in rings:
		var t := float(step + 1) / float(rings)
		var ang := t * PI * 0.5
		var y := y0 + sin(ang) * height
		var rad := cos(ang) * radius * (1.0 + 0.1 * sin(t * PI))
		if step == rings - 1:
			var apex := Vector3(center.x, y0 + height, center.y)
			for i in sides:
				var a := prev[i]
				var b := prev[(i + 1) % sides]
				var outward := Vector3(a.x - center.x, 0.35, a.z - center.y).normalized()
				_tri_normal(surface, a, b, apex, Vector2(float(i), 0.2), Vector2(float(i + 1), 0.2), Vector2(float(i) + 0.5, 1.0), outward)
			break
		var nxt := _circle(center, rad, facing, y, sides)
		_wall_ring(surface, prev, nxt, center)
		prev = nxt
	var neck := y0 + height - 0.2
	var cap := neck + 4.2
	var lantern_r := radius * 0.28
	_wall_ring(surface, _circle(center, lantern_r, facing, neck, 8), _circle(center, lantern_r, facing, cap, 8), center)
	var tip := Vector3(center.x, cap + 3.4, center.y)
	var lip := _circle(center, lantern_r * 0.72, facing, cap, 8)
	for i in 8:
		var a := lip[i]
		var b := lip[(i + 1) % 8]
		_tri_normal(surface, a, b, tip, Vector2(float(i), 0.0), Vector2(float(i + 1), 0.0), Vector2(0.5, 1.0), Vector3.UP)


func _stone(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.78
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _extrude(roof: SurfaceTool, band: SurfaceTool, poly: PackedVector2Array, height: float, _style: int) -> bool:
	var ring := poly.duplicate()
	var indices := Geometry2D.triangulate_polygon(ring)
	if indices.is_empty():
		ring.reverse()
		indices = Geometry2D.triangulate_polygon(ring)
	if indices.is_empty():
		return false
	var y := height - 0.5
	for t in range(0, indices.size(), 3):
		var a := ring[indices[t]]
		var b := ring[indices[t + 1]]
		var c := ring[indices[t + 2]]
		_tri(roof, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), _roof_uv(a), _roof_uv(b), _roof_uv(c))
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		_wall(band, a, b, height, ring)
	return true


func _wall(band: SurfaceTool, a: Vector2, b: Vector2, height: float, ring: PackedVector2Array) -> void:
	var edge := b - a
	var length := edge.length()
	if length < 0.15:
		return
	var outward := Vector2(-edge.y, edge.x).normalized()
	if _contains(ring, (a + b) * 0.5 + outward * 0.45):
		outward = -outward
	var u0 := 0.0
	var u1 := length / 3.2
	var normal := Vector3(outward.x, 0.0, outward.y)
	var cornice_y := height - 0.62
	var v0 := 0.02 / 3.2
	var v1 := cornice_y / 3.2
	var lip_y := cornice_y - 0.28
	var parapet_y := height - 0.08
	var ground_a := Vector3(a.x, 0.02, a.y)
	var ground_b := Vector3(b.x, 0.02, b.y)
	var top_a := Vector3(a.x, cornice_y, a.y)
	var top_b := Vector3(b.x, cornice_y, b.y)
	_tri_normal(band, ground_a, ground_b, top_b, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), normal)
	_tri_normal(band, ground_a, top_b, top_a, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), normal)
	var lip := normal * 0.34
	var outer_a := top_a + lip
	var outer_b := top_b + lip
	var outer_low_a := Vector3(outer_a.x, lip_y, outer_a.z)
	var outer_low_b := Vector3(outer_b.x, lip_y, outer_b.z)
	_tri_normal(band, top_a, top_b, outer_b, Vector2(u0, 0.86), Vector2(u1, 0.86), Vector2(u1, 0.92), Vector3.UP)
	_tri_normal(band, top_a, outer_b, outer_a, Vector2(u0, 0.86), Vector2(u1, 0.92), Vector2(u0, 0.92), Vector3.UP)
	_tri_normal(band, outer_low_a, outer_low_b, outer_b, Vector2(u0, 0.8), Vector2(u1, 0.8), Vector2(u1, 0.9), normal)
	_tri_normal(band, outer_low_a, outer_b, outer_a, Vector2(u0, 0.8), Vector2(u1, 0.9), Vector2(u0, 0.9), normal)
	var rim := normal * 0.14
	var rim_a := top_a + rim
	var rim_b := top_b + rim
	var cap_a := Vector3(rim_a.x, parapet_y, rim_a.z)
	var cap_b := Vector3(rim_b.x, parapet_y, rim_b.z)
	_tri_normal(band, rim_a, rim_b, cap_b, Vector2(u0, 0.9), Vector2(u1, 0.9), Vector2(u1, 1.0), normal)
	_tri_normal(band, rim_a, cap_b, cap_a, Vector2(u0, 0.9), Vector2(u1, 1.0), Vector2(u0, 1.0), normal)
	var cap_in_a := Vector3(a.x, parapet_y, a.y)
	var cap_in_b := Vector3(b.x, parapet_y, b.y)
	_tri_normal(band, cap_in_a, cap_in_b, cap_b, Vector2(u0, 0.94), Vector2(u1, 0.94), Vector2(u1, 1.0), Vector3.UP)
	_tri_normal(band, cap_in_a, cap_b, cap_a, Vector2(u0, 0.94), Vector2(u1, 1.0), Vector2(u0, 1.0), Vector3.UP)


func _prism(poly: PackedVector2Array, height: float) -> ConvexPolygonShape3D:
	var ring := _decimate(poly, 24)
	if ring.size() < 3:
		return null
	var points := PackedVector3Array()
	for point in ring:
		points.append(Vector3(point.x, 0.0, point.y))
		points.append(Vector3(point.x, height, point.y))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape


func _trunk(surface: SurfaceTool, bark: Color) -> void:
	var sides := 6
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var outward := Vector3(cos((a0 + a1) * 0.5), 0.1, sin((a0 + a1) * 0.5)).normalized()
		var p0 := Vector3(cos(a0) * 0.28, 0.0, sin(a0) * 0.28)
		var p1 := Vector3(cos(a1) * 0.28, 0.0, sin(a1) * 0.28)
		var t0 := Vector3(cos(a0) * 0.16, 3.05, sin(a0) * 0.16)
		var t1 := Vector3(cos(a1) * 0.16, 3.05, sin(a1) * 0.16)
		_tri_color(surface, p0, p1, t1, bark, outward)
		_tri_color(surface, p0, t1, t0, bark, outward)


func _foliage(surface: SurfaceTool, center: Vector3, radius: float, dark: Color, light: Color) -> void:
	var sides := 7
	var belly := center + Vector3(0.0, -radius * 0.35, 0.0)
	var crown := center + Vector3(0.0, radius * 0.72, 0.0)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var mid := (a0 + a1) * 0.5
		var bulge := 1.0 + 0.12 * sin(a0 * 2.0)
		var rim0 := center + Vector3(cos(a0) * radius * bulge, radius * 0.05, sin(a0) * radius * bulge)
		var rim1 := center + Vector3(cos(a1) * radius * bulge, radius * 0.05, sin(a1) * radius * bulge)
		var outward := Vector3(cos(mid), 0.25, sin(mid)).normalized()
		_tri_color(surface, belly, rim1, rim0, dark, Vector3(0.0, -1.0, 0.0))
		_tri_color(surface, rim0, rim1, crown, light, outward)


func _lanes() -> void:
	var built: Array[RoadLane] = []
	for road in _driveable:
		var pts: PackedVector3Array = road["pts"]
		var oneway := str(road.get("oneway", ""))
		var width := float(road.get("w", 8.0))
		if oneway != "-1":
			var forward := _lane(pts, width)
			if forward != null:
				built.append(forward)
		if oneway != "yes":
			var back := pts.duplicate()
			back.reverse()
			var reverse := _lane(back, width)
			if reverse != null:
				built.append(reverse)
	for lane in built:
		var end := lane.anchor_end
		var incoming := lane.points[lane.points.size() - 1] - lane.points[lane.points.size() - 2]
		incoming.y = 0.0
		if incoming.length() < 0.01:
			continue
		incoming = incoming.normalized()
		for other in built:
			if other == lane:
				continue
			if end.distance_to(other.anchor_start) > 9.0:
				continue
			var outgoing := other.points[1] - other.points[0]
			outgoing.y = 0.0
			if outgoing.length() < 0.01:
				continue
			if incoming.dot(outgoing.normalized()) < -0.25:
				continue
			lane.next_ids.append(other.id)


func _lane(pts: PackedVector3Array, width: float) -> RoadLane:
	if pts.size() < 2:
		return null
	var lane := RoadLane.new()
	lane.id = graph.lanes.size()
	lane.width = width
	lane.anchor_start = pts[0]
	lane.anchor_end = pts[pts.size() - 1]
	lane.points = _shift_right(pts, width)
	lane.margin = _lane_margin(width)
	lane.direction = lane.points[1] - lane.points[0]
	lane.direction.y = 0.0
	if lane.direction.length() > 0.01:
		lane.direction = lane.direction.normalized()
	graph.lanes.append(lane)
	return lane


func _lane_inset(width: float) -> float:
	var room := width * 0.5 - 1.2
	if room < 0.75:
		return clampf(width * 0.16, 0.35, maxf(width * 0.5 - 0.85, 0.35))
	return clampf(width * 0.22, 1.0, room)


func _lane_margin(width: float) -> float:
	var curb := width * 0.5 - _lane_inset(width) - 0.85
	return clampf(curb, 0.45, 1.6)


func _shift_right(pts: PackedVector3Array, width: float) -> PackedVector3Array:
	var inset := _lane_inset(width)
	var shifted := PackedVector3Array()
	var count := pts.size()
	for i in count:
		var dir := Vector3.ZERO
		if i < count - 1:
			dir += pts[i + 1] - pts[i]
		if i > 0:
			dir += pts[i] - pts[i - 1]
		dir.y = 0.0
		if dir.length() < 0.01:
			shifted.append(pts[i])
			continue
		dir = dir.normalized()
		# +X es el este y +Z el norte, así que la mano derecha es el sur.
		var right := Vector3(dir.z, 0.0, -dir.x)
		shifted.append(pts[i] + right * inset)
	return shifted


func _snap_spawn(requested: Vector2) -> void:
	var best := Vector3(requested.x, 0.2, requested.y)
	var best_road := Vector3(requested.x + 7.0, 0.45, requested.y)
	var best_distance := 1.0e9
	var found := false
	for road in _driveable:
		var pts: PackedVector3Array = road["pts"]
		var width := float(road["w"])
		for i in range(pts.size() - 1):
			var mid := (pts[i] + pts[i + 1]) * 0.5
			var distance := Vector2(mid.x, mid.z).distance_to(requested)
			if distance >= best_distance:
				continue
			var delta := pts[i + 1] - pts[i]
			delta.y = 0.0
			if delta.length() < 0.2:
				continue
			var side := Vector3(-delta.z, 0.0, delta.x).normalized()
			best = mid + side * (width * 0.5 + 1.5)
			best.y = 0.2
			best_road = mid
			best_road.y = 0.45
			best_distance = distance
			found = true
	if not found and not wander_points.is_empty():
		best = wander_points[0]
	spawn_pawn = best
	spawn_vehicle = best_road


func _place_actors() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var pawn := parent_node.get_node_or_null("Pawn")
	if pawn is Node3D:
		(pawn as Node3D).global_position = spawn_pawn
	var car := parent_node.get_node_or_null("ParkedCar")
	if car is Node3D:
		(car as Node3D).global_position = spawn_vehicle


func _polyline(raw: Variant) -> PackedVector3Array:
	var pts := PackedVector3Array()
	if not (raw is Array):
		return pts
	for item in raw:
		if not (item is Array):
			continue
		var point: Array = item
		if point.size() < 2:
			continue
		var next := Vector3(float(point[0]), 0.05, float(point[1]))
		if pts.is_empty() or pts[pts.size() - 1].distance_to(next) > 0.3:
			pts.append(next)
	return pts


func _ring(raw: Variant) -> PackedVector2Array:
	var poly := PackedVector2Array()
	if not (raw is Array):
		return poly
	for item in raw:
		if not (item is Array):
			continue
		var point: Array = item
		if point.size() < 2:
			continue
		var next := Vector2(float(point[0]), float(point[1]))
		if poly.is_empty() or poly[poly.size() - 1].distance_to(next) > 0.05:
			poly.append(next)
	if poly.size() >= 2 and poly[0].distance_to(poly[poly.size() - 1]) < 0.05:
		poly.remove_at(poly.size() - 1)
	return poly


func _decimate(poly: PackedVector2Array, max_count: int) -> PackedVector2Array:
	if poly.size() <= max_count:
		return poly
	var out := PackedVector2Array()
	var step := float(poly.size()) / float(max_count)
	var cursor := 0.0
	while out.size() < max_count:
		out.append(poly[int(cursor) % poly.size()])
		cursor += step
	return out


func _area(poly: PackedVector2Array) -> float:
	var total := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		total += a.x * b.y - b.x * a.y
	return absf(total) * 0.5


func _contains(poly: PackedVector2Array, point: Vector2) -> bool:
	var inside := false
	var j := poly.size() - 1
	for i in poly.size():
		var a := poly[i]
		var b := poly[j]
		if ((a.y > point.y) != (b.y > point.y)) and point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		j = i
	return inside


func _is_driveable(kind: String) -> bool:
	return kind in ["primary", "secondary", "tertiary", "residential", "unclassified", "living_street"]


func _roof_uv(point: Vector2) -> Vector2:
	return Vector2(point.x / 2.4, point.y / 2.4)


func _tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	_tri_normal(surface, a, b, c, ua, ub, uc, Vector3.UP)


func _tri_normal(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, normal: Vector3) -> void:
	surface.set_normal(normal)
	surface.set_uv(ua)
	surface.add_vertex(a)
	surface.set_normal(normal)
	surface.set_uv(ub)
	surface.add_vertex(b)
	surface.set_normal(normal)
	surface.set_uv(uc)
	surface.add_vertex(c)


func _roof_material(style: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/city_roof.gdshader")
	material.set_shader_parameter("albedo_tex", load("res://assets/textures/library/roof.png"))
	material.set_shader_parameter("tint", ROOF_TINTS[style])
	material.set_shader_parameter("fade_on", 1.0)
	return material


func _textured(path: String, tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	var texture := load(path)
	if texture is Texture2D:
		material.albedo_texture = texture
	material.albedo_color = tint
	material.roughness = 0.94
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return material
