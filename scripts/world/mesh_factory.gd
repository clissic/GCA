class_name MeshFactory
extends RefCounted

const LOT := 4.0
const WALK := 2.4
const OCHAVA := 2.2
const EAST := 1
const WEST := 2
const NORTH := 4
const SOUTH := 8

static var _cache: Dictionary = {}


static func road_straight() -> ArrayMesh:
	return _slab("road_straight", "res://assets/textures/road_straight.png")


static func road_cross() -> ArrayMesh:
	return _slab("road_cross", "res://assets/textures/road_cross.png")


static func road_curve() -> ArrayMesh:
	return _slab("road_curve", "res://assets/textures/road_curve.png")


static func road_t() -> ArrayMesh:
	return _slab("road_t", "res://assets/textures/road_t.png")


static func sidewalk() -> ArrayMesh:
	return _slab("sidewalk", "res://assets/textures/library/sidewalk.png")


static func ramp_mesh() -> ArrayMesh:
	if _cache.has("ramp"):
		return _cache["ramp"]
	var top := _std("res://assets/textures/road_ramp.png")
	var side := _color(Color(0.28, 0.27, 0.26))
	var st := _begin(top)
	var low_l := Vector3(-4, 0, -4)
	var low_r := Vector3(4, 0, -4)
	var high_r := Vector3(4, 3, 4)
	var high_l := Vector3(-4, 3, 4)
	_quad(st, low_l, low_r, high_r, high_l, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	var sides := _begin(side)
	var low_lb := Vector3(-4, -0.35, -4)
	var low_rb := Vector3(4, -0.35, -4)
	var high_rb := Vector3(4, 2.65, 4)
	var high_lb := Vector3(-4, 2.65, 4)
	_quad(sides, low_l, low_lb, low_rb, low_r, Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
	_quad(sides, high_r, high_rb, high_lb, high_l, Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
	_quad(sides, low_r, low_rb, high_rb, high_r, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1))
	_quad(sides, high_l, high_lb, low_lb, low_l, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1))
	var mesh := st.commit()
	sides.commit(mesh)
	_cache["ramp"] = mesh
	return mesh


static func ramp_shape() -> ConvexPolygonShape3D:
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(-4, 0, -4), Vector3(4, 0, -4), Vector3(4, 3, 4), Vector3(-4, 3, 4),
		Vector3(-4, -0.35, -4), Vector3(4, -0.35, -4), Vector3(4, 2.65, 4), Vector3(-4, 2.65, 4),
	])
	return shape


static func bridge_mesh() -> ArrayMesh:
	if _cache.has("bridge"):
		return _cache["bridge"]
	var deck_mat := _std("res://assets/textures/road_bridge.png")
	var rail_mat := _color(Color(0.55, 0.58, 0.62))
	var deck := _box_mesh(3.4, 2.6, 3.0, 4.0, rail_mat, deck_mat)
	var rails := _begin(rail_mat)
	_box_into(rails, 3.4, 3.0, -4.0, 4.0, 3.7, 4.0)
	_box_into(rails, -4.0, 3.0, -4.0, -3.4, 3.7, 4.0)
	rails.commit(deck)
	_cache["bridge"] = deck
	return deck


static func building(style: int, _height: float, _width: float) -> ArrayMesh:
	return frontage(style, EAST | WEST | NORTH | SOUTH)


static func frontage_height(style: int) -> float:
	match style:
		0:
			return 7.6
		1:
			return 11.4
		3:
			return 4.4
		_:
			return 15.6


static func ochava_tris(mask: int) -> Array[PackedVector2Array]:
	var x0 := -LOT + (WALK if (mask & WEST) != 0 else 0.0)
	var x1 := LOT - (WALK if (mask & EAST) != 0 else 0.0)
	var z0 := -LOT + (WALK if (mask & SOUTH) != 0 else 0.0)
	var z1 := LOT - (WALK if (mask & NORTH) != 0 else 0.0)
	var tris: Array[PackedVector2Array] = []
	if (mask & WEST) != 0 and (mask & SOUTH) != 0:
		tris.append(PackedVector2Array([Vector2(x0, z0), Vector2(x0, z0 + OCHAVA), Vector2(x0 + OCHAVA, z0)]))
	if (mask & EAST) != 0 and (mask & SOUTH) != 0:
		tris.append(PackedVector2Array([Vector2(x1, z0), Vector2(x1 - OCHAVA, z0), Vector2(x1, z0 + OCHAVA)]))
	if (mask & EAST) != 0 and (mask & NORTH) != 0:
		tris.append(PackedVector2Array([Vector2(x1, z1), Vector2(x1, z1 - OCHAVA), Vector2(x1 - OCHAVA, z1)]))
	if (mask & WEST) != 0 and (mask & NORTH) != 0:
		tris.append(PackedVector2Array([Vector2(x0, z1), Vector2(x0 + OCHAVA, z1), Vector2(x0, z1 - OCHAVA)]))
	return tris


static func sidewalk_rects(mask: int) -> Array[Vector4]:
	var rects: Array[Vector4] = []
	var x0 := -LOT
	var x1 := LOT
	var face_e := LOT - WALK
	var face_w := -LOT + WALK
	var face_n := LOT - WALK
	var face_s := -LOT + WALK
	if (mask & EAST) != 0:
		rects.append(Vector4(face_e, -LOT, LOT, LOT))
		x1 = face_e
	if (mask & WEST) != 0:
		rects.append(Vector4(-LOT, -LOT, face_w, LOT))
		x0 = face_w
	if (mask & NORTH) != 0:
		rects.append(Vector4(x0, face_n, x1, LOT))
	if (mask & SOUTH) != 0:
		rects.append(Vector4(x0, -LOT, x1, face_s))
	return rects


static func frontage(style: int, street_mask: int) -> ArrayMesh:
	var key := "front_%d_%d" % [style, street_mask]
	if _cache.has(key):
		return _cache[key]
	var facades := [
		"res://assets/textures/library/facade_a.png",
		"res://assets/textures/library/facade_b.png",
		"res://assets/textures/library/facade_c.png",
	]
	var total := frontage_height(style)
	var wall_top := total - 0.95
	var poly := _footprint(street_mask)
	var parapet_in := _offset_poly(poly, -0.55)
	var wall := _fade(facades[style % facades.size()], Color.WHITE)
	var mesh := ArrayMesh.new()
	var body := _begin(wall)
	var cursor := 0.0
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var edge := b - a
		var length := edge.length()
		if length < 0.05:
			continue
		var outward := Vector2(edge.y, -edge.x) / length
		var u0 := cursor / 2.0
		var u1 := (cursor + length) / 2.0
		_quad_facing(body, Vector3(a.x, 0.0, a.y), Vector3(b.x, 0.0, b.y), Vector3(b.x, wall_top, b.y), Vector3(a.x, wall_top, a.y), Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0), Vector3(outward.x, 0.0, outward.y))
		if _faces_street(outward, street_mask):
			var dir := edge / length
			var depth := 0.36
			_ledge_span(body, a + dir * 0.05, b - dir * 0.05, a + dir * 0.05 + outward * depth, b - dir * 0.05 + outward * depth, wall_top, wall_top + 0.28)
		cursor += length
	_ledge_ring(body, parapet_in, poly, wall_top + 0.28, total)
	if style == 1 or style == 2:
		_balconies(body, poly, street_mask, style, wall_top)
	body.commit(mesh)
	var roof_tint := Color(0.94, 0.9, 0.82)
	if style == 1:
		roof_tint = Color(0.96, 0.82, 0.78)
	elif style == 2:
		roof_tint = Color(0.86, 0.88, 0.9)
	elif style == 3:
		roof_tint = Color(0.8, 0.82, 0.84)
	var azotea := _begin(_uncut("res://assets/textures/library/roof.png", roof_tint))
	_fan(azotea, poly, total - 0.5)
	azotea.commit(mesh)
	if street_mask != 0:
		var front := _begin(_uncut(facades[style % facades.size()], Color.WHITE))
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var edge := b - a
			var length := edge.length()
			if length < 0.8:
				continue
			var outward := Vector2(edge.y, -edge.x) / length
			if absf(outward.x) > 0.35 and absf(outward.y) > 0.35:
				continue
			if _faces_street(outward, street_mask):
				_facade_band(front, a, b, -outward, total - 0.42)
		front.commit(mesh)
	var props := _begin(_color(Color(0.94, 0.94, 0.92)))
	_roof_props(props, poly, street_mask, style, total - 0.48)
	props.commit(mesh)
	var walk_mat := _std("res://assets/textures/library/sidewalk.png")
	walk_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var walk := _begin(walk_mat)
	for rect in sidewalk_rects(street_mask):
		_sidewalk_slab(walk, rect, street_mask)
	for tri in ochava_tris(street_mask):
		var y := 0.1
		_tri_facing(walk, Vector3(tri[0].x, y, tri[0].y), Vector3(tri[1].x, y, tri[1].y), Vector3(tri[2].x, y, tri[2].y), _walk_uv(tri[0].x, tri[0].y), _walk_uv(tri[1].x, tri[1].y), _walk_uv(tri[2].x, tri[2].y), Vector3.UP)
	walk.commit(mesh)
	_cache[key] = mesh
	return mesh


static func frontage_shape(style: int, street_mask: int) -> ConvexPolygonShape3D:
	var poly := _footprint(street_mask)
	var height := frontage_height(style)
	var points := PackedVector3Array()
	for point in poly:
		points.append(Vector3(point.x, 0.0, point.y))
		points.append(Vector3(point.x, height, point.y))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape


static func frontage_bounds(style: int, street_mask: int) -> AABB:
	var poly := _footprint(street_mask)
	var lo := Vector3(poly[0].x, 0.0, poly[0].y)
	var hi := lo
	for point in poly:
		lo.x = minf(lo.x, point.x)
		lo.z = minf(lo.z, point.y)
		hi.x = maxf(hi.x, point.x)
		hi.z = maxf(hi.z, point.y)
	hi.y = frontage_height(style)
	return AABB(lo, hi - lo)


static func monument() -> ArrayMesh:
	if _cache.has("monument"):
		return _cache["monument"]
	var stone := _color(Color(0.78, 0.75, 0.68))
	var basin := _color(Color(0.62, 0.7, 0.72))
	var mesh := ArrayMesh.new()
	var base := _begin(stone)
	_box_into(base, -2.4, 0.0, -2.4, 2.4, 0.45, 2.4)
	_box_into(base, -1.7, 0.45, -1.7, 1.7, 0.85, 1.7)
	_box_into(base, -0.28, 0.85, -0.28, 0.28, 4.6, 0.28)
	_box_into(base, -0.55, 4.6, -0.55, 0.55, 4.95, 0.55)
	base.commit(mesh)
	var water := _begin(basin)
	_box_into(water, -1.45, 0.86, -1.45, 1.45, 0.98, 1.45)
	water.commit(mesh)
	_cache["monument"] = mesh
	return mesh


static func vehicle_body() -> ArrayMesh:
	return VehicleVisual.build("sedan")


static func pawn_body() -> ArrayMesh:
	return _character_box("pawn_body", 0.32, 0.55, 1.35, 0.18)


static func pawn_head() -> ArrayMesh:
	return _character_box("pawn_head", 0.18, 0.0, 0.32, 0.16)


static func pawn_arm() -> ArrayMesh:
	return _character_box("pawn_arm", 0.08, 0.0, 0.12, 0.28)


static func lamp() -> ArrayMesh:
	if _cache.has("lamp"):
		return _cache["lamp"]
	var mat := _color(Color(0.75, 0.76, 0.72))
	var glow := _color(Color(0.95, 0.88, 0.55))
	var mesh := ArrayMesh.new()
	var pole := _begin(mat)
	_box_into(pole, -0.08, 0.0, -0.08, 0.08, 3.1, 0.08)
	pole.commit(mesh)
	var head := _begin(glow)
	_box_into(head, -0.28, 3.1, -0.16, 0.28, 3.28, 0.16)
	head.commit(mesh)
	_cache["lamp"] = mesh
	return mesh


static func _slab(key: String, texture: String, tint: Color = Color.WHITE) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var mesh := _box_mesh(4.0, -0.3, 0.0, 4.0, _color(Color(0.22, 0.22, 0.24)), _std(texture, tint))
	_cache[key] = mesh
	return mesh


static func _character_box(key: String, hx: float, y0: float, y1: float, hz: float) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var mat := _std("res://assets/textures/pawn.png", Color(0.75, 0.82, 0.9))
	var mesh := _box_mesh(hx, y0, y1, hz, mat, mat)
	_cache[key] = mesh
	return mesh


static func _box_mesh(hx: float, y0: float, y1: float, hz: float, side: Material, top: Material) -> ArrayMesh:
	var sides := _begin(side)
	_box_sides(sides, -hx, y0, hx, y1, -hz, hz)
	var mesh := sides.commit()
	var cap := _begin(top)
	_quad(cap, Vector3(-hx, y1, -hz), Vector3(hx, y1, -hz), Vector3(hx, y1, hz), Vector3(-hx, y1, hz), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_quad(cap, Vector3(-hx, y0, hz), Vector3(hx, y0, hz), Vector3(hx, y0, -hz), Vector3(-hx, y0, -hz), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	cap.commit(mesh)
	return mesh


static func _box_into(st: SurfaceTool, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float) -> void:
	_box_sides(st, x0, y0, x1, y1, z0, z1)
	_quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))


static func _box_tiled(hx: float, y0: float, y1: float, hz: float, side: Material, top: Material, tile_x: float, tile_y: float, tile_roof: float) -> ArrayMesh:
	var span_x := (hx * 2.0) / tile_x
	var span_z := (hz * 2.0) / tile_x
	var span_y := (y1 - y0) / tile_y
	var sides := _begin(side)
	_quad(sides, Vector3(-hx, y0, hz), Vector3(hx, y0, hz), Vector3(hx, y1, hz), Vector3(-hx, y1, hz), Vector2(0, span_y), Vector2(span_x, span_y), Vector2(span_x, 0), Vector2(0, 0))
	_quad(sides, Vector3(hx, y0, -hz), Vector3(-hx, y0, -hz), Vector3(-hx, y1, -hz), Vector3(hx, y1, -hz), Vector2(0, span_y), Vector2(span_x, span_y), Vector2(span_x, 0), Vector2(0, 0))
	_quad(sides, Vector3(hx, y0, hz), Vector3(hx, y0, -hz), Vector3(hx, y1, -hz), Vector3(hx, y1, hz), Vector2(0, span_y), Vector2(span_z, span_y), Vector2(span_z, 0), Vector2(0, 0))
	_quad(sides, Vector3(-hx, y0, -hz), Vector3(-hx, y0, hz), Vector3(-hx, y1, hz), Vector3(-hx, y1, -hz), Vector2(0, span_y), Vector2(span_z, span_y), Vector2(span_z, 0), Vector2(0, 0))
	var mesh := sides.commit()
	var roof_u := (hx * 2.0) / tile_roof
	var roof_v := (hz * 2.0) / tile_roof
	var cap := _begin(top)
	_quad(cap, Vector3(-hx, y1, -hz), Vector3(hx, y1, -hz), Vector3(hx, y1, hz), Vector3(-hx, y1, hz), Vector2(0, 0), Vector2(roof_u, 0), Vector2(roof_u, roof_v), Vector2(0, roof_v))
	_quad(cap, Vector3(-hx, y0, hz), Vector3(hx, y0, hz), Vector3(hx, y0, -hz), Vector3(-hx, y0, -hz), Vector2(0, 0), Vector2(roof_u, 0), Vector2(roof_u, roof_v), Vector2(0, roof_v))
	cap.commit(mesh)
	return mesh


static func _box_sides(st: SurfaceTool, x0: float, y0: float, x1: float, y1: float, z0: float, z1: float) -> void:
	_quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	_quad(st, Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	_quad(st, Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	_quad(st, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))


static func _begin(material: Material) -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	return tool


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 0.000001:
		normal = Vector3.UP
	else:
		normal = normal.normalized()
	_vert(tool, a, ua, normal)
	_vert(tool, b, ub, normal)
	_vert(tool, c, uc, normal)
	_vert(tool, a, ua, normal)
	_vert(tool, c, uc, normal)
	_vert(tool, d, ud, normal)


static func _footprint(mask: int) -> PackedVector2Array:
	var x0 := -LOT + (WALK if (mask & WEST) != 0 else 0.0)
	var x1 := LOT - (WALK if (mask & EAST) != 0 else 0.0)
	var z0 := -LOT + (WALK if (mask & SOUTH) != 0 else 0.0)
	var z1 := LOT - (WALK if (mask & NORTH) != 0 else 0.0)
	var sw := (mask & WEST) != 0 and (mask & SOUTH) != 0
	var se := (mask & EAST) != 0 and (mask & SOUTH) != 0
	var ne := (mask & EAST) != 0 and (mask & NORTH) != 0
	var nw := (mask & WEST) != 0 and (mask & NORTH) != 0
	var poly := PackedVector2Array()
	if sw:
		poly.append(Vector2(x0 + OCHAVA, z0))
	else:
		poly.append(Vector2(x0, z0))
	if se:
		poly.append(Vector2(x1 - OCHAVA, z0))
		poly.append(Vector2(x1, z0 + OCHAVA))
	else:
		poly.append(Vector2(x1, z0))
	if ne:
		poly.append(Vector2(x1, z1 - OCHAVA))
		poly.append(Vector2(x1 - OCHAVA, z1))
	else:
		poly.append(Vector2(x1, z1))
	if nw:
		poly.append(Vector2(x0 + OCHAVA, z1))
		poly.append(Vector2(x0, z1 - OCHAVA))
	else:
		poly.append(Vector2(x0, z1))
	if sw:
		poly.append(Vector2(x0, z0 + OCHAVA))
	return poly


static func _offset_poly(poly: PackedVector2Array, depth: float) -> PackedVector2Array:
	var count := poly.size()
	var offset := PackedVector2Array()
	for i in count:
		var previous: Vector2 = poly[(i - 1 + count) % count]
		var current: Vector2 = poly[i]
		var nxt: Vector2 = poly[(i + 1) % count]
		var edge_in := current - previous
		var edge_out := nxt - current
		if edge_in.length_squared() < 0.0001 or edge_out.length_squared() < 0.0001:
			offset.append(current)
			continue
		edge_in = edge_in.normalized()
		edge_out = edge_out.normalized()
		var normal_in := Vector2(edge_in.y, -edge_in.x)
		var normal_out := Vector2(edge_out.y, -edge_out.x)
		var bisector := normal_in + normal_out
		if bisector.length_squared() < 0.0001:
			bisector = normal_out
		bisector = bisector.normalized()
		var denom := bisector.dot(normal_out)
		if absf(denom) < 0.35:
			denom = 0.35 if denom >= 0.0 else -0.35
		var scale := clampf(depth / denom, -absf(depth) * 3.0, absf(depth) * 3.0)
		offset.append(current + bisector * scale)
	return offset


static func _ledge_ring(tool: SurfaceTool, inner: PackedVector2Array, outer: PackedVector2Array, y0: float, y1: float) -> void:
	var count := mini(inner.size(), outer.size())
	for i in count:
		var a: Vector2 = inner[i]
		var b: Vector2 = inner[(i + 1) % count]
		var a2: Vector2 = outer[i]
		var b2: Vector2 = outer[(i + 1) % count]
		var outward := Vector3(a2.x - a.x, 0.0, a2.y - a.y)
		if outward.length_squared() < 0.0001:
			continue
		outward = outward.normalized()
		var along := (b - a).length()
		_quad_facing(tool, Vector3(a2.x, y0, a2.y), Vector3(b2.x, y0, b2.y), Vector3(b2.x, y1, b2.y), Vector3(a2.x, y1, a2.y), Vector2(0.0, 0.9), Vector2(along / 2.0, 0.9), Vector2(along / 2.0, 1.0), Vector2(0.0, 1.0), outward)
		_quad_facing(tool, Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(b2.x, y1, b2.y), Vector3(a2.x, y1, a2.y), Vector2(0.0, 0.92), Vector2(along / 2.0, 0.92), Vector2(along / 2.0, 1.0), Vector2(0.0, 1.0), Vector3.UP)
		_quad_facing(tool, Vector3(a2.x, y0, a2.y), Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b2.x, y0, b2.y), Vector2(0.0, 0.9), Vector2(0.2, 0.9), Vector2(0.2, 1.0), Vector2(0.0, 1.0), Vector3.DOWN)
		_quad_facing(tool, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), Vector2(0.0, 0.9), Vector2(along / 2.0, 0.9), Vector2(along / 2.0, 1.0), Vector2(0.0, 1.0), -outward)


static func _balconies(tool: SurfaceTool, poly: PackedVector2Array, mask: int, style: int, wall_top: float) -> void:
	var levels: Array[float] = [4.7]
	if style != 1:
		levels = [5.3, 9.5]
	for level in levels:
		if level > wall_top - 0.8:
			continue
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var edge := b - a
			var length := edge.length()
			if length < 1.4:
				continue
			var outward := Vector2(edge.y, -edge.x) / length
			if not _faces_street(outward, mask):
				continue
			var dir := edge / length
			var start := a + dir * 0.35
			var finish := b - dir * 0.35
			var depth := 0.72
			var inner_a := start - outward * 0.02
			var inner_b := finish - outward * 0.02
			var outer_a := start + outward * depth
			var outer_b := finish + outward * depth
			_ledge_span(tool, inner_a, inner_b, outer_a, outer_b, level, level + 0.1)
			var rail_a := start + outward * (depth - 0.06)
			var rail_b := finish + outward * (depth - 0.06)
			_ledge_span(tool, rail_a, rail_b, rail_a + outward * 0.06, rail_b + outward * 0.06, level + 0.1, level + 0.95)


static func _ledge_span(tool: SurfaceTool, a: Vector2, b: Vector2, a2: Vector2, b2: Vector2, y0: float, y1: float) -> void:
	var outward := Vector3(a2.x - a.x, 0.0, a2.y - a.y)
	if outward.length_squared() < 0.0001:
		return
	outward = outward.normalized()
	var along := (b - a).length()
	_quad_facing(tool, Vector3(a2.x, y0, a2.y), Vector3(b2.x, y0, b2.y), Vector3(b2.x, y1, b2.y), Vector3(a2.x, y1, a2.y), Vector2(0.0, 0.9), Vector2(along / 2.0, 0.9), Vector2(along / 2.0, 1.0), Vector2(0.0, 1.0), outward)
	_quad_facing(tool, Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(b2.x, y1, b2.y), Vector3(a2.x, y1, a2.y), Vector2(0.0, 0.92), Vector2(along / 2.0, 0.92), Vector2(along / 2.0, 1.0), Vector2(0.0, 1.0), Vector3.UP)
	_quad_facing(tool, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), Vector2(0.0, 0.9), Vector2(along / 2.0, 0.9), Vector2(along / 2.0, 1.0), Vector2(0.0, 1.0), -outward)


static func _facade_band(tool: SurfaceTool, a: Vector2, b: Vector2, inward: Vector2, y: float) -> void:
	var length := (b - a).length()
	if length < 0.4:
		return
	var lip := 0.62
	var reach := lip + 1.9
	var a0 := a + inward * lip
	var b0 := b + inward * lip
	var a1 := a + inward * reach
	var b1 := b + inward * reach
	_quad(tool, Vector3(a0.x, y, a0.y), Vector3(b0.x, y, b0.y), Vector3(b1.x, y, b1.y), Vector3(a1.x, y, a1.y), Vector2(0.0, 0.38), Vector2(length / 2.0, 0.38), Vector2(length / 2.0, 0.86), Vector2(0.0, 0.86))


static func _roof_props(tool: SurfaceTool, poly: PackedVector2Array, mask: int, style: int, y: float) -> void:
	var inward := _block_interior(mask)
	var center := Vector2.ZERO
	for point in poly:
		center += point
	center /= float(poly.size())
	var spot := center + inward * 1.05
	var side := Vector2(-inward.y, inward.x)
	_box_into(tool, spot.x - 0.9, y, spot.y - 1.2, spot.x + 0.9, y + 0.62, spot.y + 1.2)
	var tank := spot + side * 1.65
	_box_into(tool, tank.x - 0.58, y, tank.y - 0.58, tank.x + 0.58, y + 0.4, tank.y + 0.58)
	if style == 2:
		var extra := spot - side * 1.5
		_box_into(tool, extra.x - 0.48, y, extra.y - 0.48, extra.x + 0.48, y + 0.72, extra.y + 0.48)


static func _block_interior(mask: int) -> Vector2:
	var direction := Vector2.ZERO
	if (mask & EAST) != 0:
		direction.x -= 1.0
	if (mask & WEST) != 0:
		direction.x += 1.0
	if (mask & NORTH) != 0:
		direction.y -= 1.0
	if (mask & SOUTH) != 0:
		direction.y += 1.0
	if direction.length_squared() < 0.01:
		return Vector2(0.35, 0.55)
	return direction.normalized()


static func _faces_street(outward: Vector2, mask: int) -> bool:
	if outward.x > 0.45 and (mask & EAST) == 0:
		return false
	if outward.x < -0.45 and (mask & WEST) == 0:
		return false
	if outward.y > 0.45 and (mask & NORTH) == 0:
		return false
	if outward.y < -0.45 and (mask & SOUTH) == 0:
		return false
	return absf(outward.x) > 0.45 or absf(outward.y) > 0.45


static func _fan(tool: SurfaceTool, poly: PackedVector2Array, y: float) -> void:
	if poly.size() < 3:
		return
	var origin := Vector3(poly[0].x, y, poly[0].y)
	for i in range(1, poly.size() - 1):
		var b := Vector3(poly[i].x, y, poly[i].y)
		var c := Vector3(poly[i + 1].x, y, poly[i + 1].y)
		var uv_o := Vector2(origin.x, origin.z) / 4.0
		var uv_b := Vector2(b.x, b.z) / 4.0
		var uv_c := Vector2(c.x, c.z) / 4.0
		var geometric := (b - origin).cross(c - origin)
		if geometric.length_squared() < 0.000001:
			continue
		var n := geometric.normalized()
		_vert(tool, origin, uv_o, n)
		_vert(tool, b, uv_b, n)
		_vert(tool, c, uv_c, n)


static func _sidewalk_slab(tool: SurfaceTool, rect: Vector4, mask: int) -> void:
	var x0 := rect.x
	var z0 := rect.y
	var x1 := rect.z
	var z1 := rect.w
	var y := 0.1
	_quad(tool, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), _walk_uv(x0, z0), _walk_uv(x1, z0), _walk_uv(x1, z1), _walk_uv(x0, z1))
	if (mask & EAST) != 0 and absf(x1 - LOT) < 0.05:
		_curb(tool, Vector3(x1, 0.0, z0), Vector3(x1, 0.0, z1), Vector3.RIGHT, y)
	if (mask & WEST) != 0 and absf(x0 + LOT) < 0.05:
		_curb(tool, Vector3(x0, 0.0, z1), Vector3(x0, 0.0, z0), Vector3.LEFT, y)
	if (mask & NORTH) != 0 and absf(z1 - LOT) < 0.05:
		_curb(tool, Vector3(x1, 0.0, z1), Vector3(x0, 0.0, z1), Vector3(0, 0, 1), y)
	if (mask & SOUTH) != 0 and absf(z0 + LOT) < 0.05:
		_curb(tool, Vector3(x0, 0.0, z0), Vector3(x1, 0.0, z0), Vector3(0, 0, -1), y)


static func _curb(tool: SurfaceTool, a: Vector3, b: Vector3, facing: Vector3, y: float) -> void:
	_quad_facing(tool, a, b, Vector3(b.x, y, b.z), Vector3(a.x, y, a.z), _walk_uv(a.x, a.z), _walk_uv(b.x, b.z), _walk_uv(b.x, b.z), _walk_uv(a.x, a.z), facing)


static func _walk_uv(x: float, z: float) -> Vector2:
	return Vector2((x + LOT) / (LOT * 2.0), (z + LOT) / (LOT * 2.0))


static func _tri_facing(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, facing: Vector3) -> void:
	var normal := facing.normalized()
	if (b - a).cross(c - a).dot(normal) < 0.0:
		_vert(tool, a, ua, normal)
		_vert(tool, c, uc, normal)
		_vert(tool, b, ub, normal)
	else:
		_vert(tool, a, ua, normal)
		_vert(tool, b, ub, normal)
		_vert(tool, c, uc, normal)


static func _quad_facing(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, facing: Vector3) -> void:
	var normal := (b - a).cross(d - a)
	if normal.dot(facing) < 0.0:
		_quad(tool, a, d, c, b, ua, ud, uc, ub)
	else:
		_quad(tool, a, b, c, d, ua, ub, uc, ud)


static func _vert(tool: SurfaceTool, point: Vector3, uv: Vector2, normal: Vector3) -> void:
	tool.set_normal(normal)
	tool.set_uv(uv)
	tool.add_vertex(point)


static func _uncut(path: String, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var material := _std(path, tint)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func _std(path: String, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	var texture := load(path)
	if texture is Texture2D:
		material.albedo_texture = texture
	material.albedo_color = tint
	material.roughness = 0.94
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return material


static func _fade(path: String, tint: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/roof_fade.gdshader")
	material.set_shader_parameter("albedo_tex", load(path))
	material.set_shader_parameter("tint", tint)
	return material


static func _color(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
