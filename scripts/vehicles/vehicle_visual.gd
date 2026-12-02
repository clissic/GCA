class_name VehicleVisual
extends RefCounted

static var _cache: Dictionary = {}
static var _deal := 0

const SIDE := Rect2(0.02, 0.05, 0.46, 0.42)
const TOP := Rect2(0.52, 0.06, 0.44, 0.40)
const FACE := Rect2(0.54, 0.56, 0.40, 0.36)


static func ids() -> PackedStringArray:
	return PackedStringArray(["sedan", "hatchback-sports", "suv", "van", "taxi", "truck"])


static func next_traffic_id() -> String:
	var list := ids()
	var id := list[_deal % list.size()]
	_deal += 1
	return id


static func traffic_color(model_id: String) -> Color:
	match model_id:
		"coupe":
			return Color(0.82, 0.16, 0.18)
		"hatch":
			return Color(0.95, 0.82, 0.22)
		"van":
			return Color(0.86, 0.88, 0.9)
		"pickup":
			return Color(0.18, 0.42, 0.28)
		_:
			return Color(0.2, 0.38, 0.72)


static func build(model_id: String) -> ArrayMesh:
	if _cache.has(model_id):
		return _cache[model_id]
	var spec: Dictionary = _spec(model_id)
	var mesh := ArrayMesh.new()
	var paint := _tool(_paint_material())
	var trim := _tool(_trim_material())
	var glass := _tool(_glass_material())
	var tire := _tool(_tire_material())
	var rim := _tool(_rim_material())
	var front_light := _tool(_light_material(Color(1.0, 0.96, 0.82), 1.4))
	var rear_light := _tool(_light_material(Color(0.85, 0.08, 0.06), 1.1))
	_loft(paint, trim, spec["body"])
	_cabin(paint, glass, trim, spec["cabin"])
	_fenders(paint, spec)
	_bumpers(trim, spec)
	_lights(front_light, rear_light, spec)
	_mirrors(paint, spec["cabin"])
	if bool(spec["spoiler"]):
		_spoiler(paint, spec)
	if spec["bed"] != null:
		_bed(paint, trim, spec["bed"])
	if bool(spec["rack"]):
		_rack(trim, spec["cabin"])
	_wheels(tire, rim, spec["wheels"])
	paint.commit(mesh)
	trim.commit(mesh)
	glass.commit(mesh)
	tire.commit(mesh)
	rim.commit(mesh)
	front_light.commit(mesh)
	rear_light.commit(mesh)
	_cache[model_id] = mesh
	return mesh


static func _spec(model_id: String) -> Dictionary:
	match model_id:
		"coupe":
			return {
				"body": [
					Vector4(-2.15, 0.14, 0.34, 0.82),
					Vector4(-1.55, 0.14, 0.50, 0.92),
					Vector4(-0.15, 0.15, 0.58, 0.90),
					Vector4(0.45, 0.16, 0.66, 0.88),
					Vector4(1.25, 0.15, 0.62, 0.90),
					Vector4(2.10, 0.14, 0.40, 0.84),
				],
				"cabin": {"z0": 0.05, "z1": 1.05, "y0": 0.62, "y1": 1.12, "hx": 0.74, "rake_front": 0.58, "rake_rear": 0.42, "panel": false},
				"wheels": {"x": 0.86, "y": 0.32, "radius": 0.32, "width": 0.22, "z_front": -1.40, "z_rear": 1.32},
				"spoiler": true,
				"bed": null,
				"rack": false,
			}
		"hatch":
			return {
				"body": [
					Vector4(-1.72, 0.16, 0.42, 0.74),
					Vector4(-1.20, 0.16, 0.70, 0.82),
					Vector4(-0.15, 0.18, 0.84, 0.80),
					Vector4(0.85, 0.18, 0.96, 0.80),
					Vector4(1.45, 0.16, 0.88, 0.78),
					Vector4(1.70, 0.16, 0.52, 0.74),
				],
				"cabin": {"z0": -0.20, "z1": 1.38, "y0": 0.82, "y1": 1.46, "hx": 0.72, "rake_front": 0.36, "rake_rear": 0.22, "panel": false},
				"wheels": {"x": 0.78, "y": 0.31, "radius": 0.31, "width": 0.20, "z_front": -1.12, "z_rear": 1.08},
				"spoiler": false,
				"bed": null,
				"rack": false,
			}
		"van":
			return {
				"body": [
					Vector4(-2.20, 0.20, 0.48, 0.86),
					Vector4(-1.70, 0.22, 0.78, 0.94),
					Vector4(1.85, 0.22, 0.82, 0.94),
					Vector4(2.22, 0.20, 0.62, 0.90),
				],
				"cabin": {"z0": -1.55, "z1": 1.90, "y0": 0.78, "y1": 1.78, "hx": 0.90, "rake_front": 0.18, "rake_rear": 0.08, "panel": true},
				"wheels": {"x": 0.90, "y": 0.34, "radius": 0.34, "width": 0.22, "z_front": -1.45, "z_rear": 1.40},
				"spoiler": false,
				"bed": null,
				"rack": true,
			}
		"pickup":
			return {
				"body": [
					Vector4(-2.20, 0.20, 0.46, 0.84),
					Vector4(-1.40, 0.20, 0.74, 0.90),
					Vector4(0.15, 0.22, 0.70, 0.88),
					Vector4(0.40, 0.22, 0.50, 0.86),
					Vector4(2.25, 0.22, 0.48, 0.86),
				],
				"cabin": {"z0": -1.25, "z1": 0.20, "y0": 0.70, "y1": 1.52, "hx": 0.78, "rake_front": 0.28, "rake_rear": 0.12, "panel": false},
				"wheels": {"x": 0.86, "y": 0.36, "radius": 0.36, "width": 0.24, "z_front": -1.45, "z_rear": 1.50},
				"spoiler": false,
				"bed": {"z0": 0.32, "z1": 2.18, "y0": 0.50, "y1": 1.02, "hx": 0.84},
				"rack": false,
			}
		_:
			return {
				"body": [
					Vector4(-2.05, 0.16, 0.40, 0.78),
					Vector4(-1.45, 0.16, 0.68, 0.88),
					Vector4(-0.40, 0.18, 0.82, 0.86),
					Vector4(0.95, 0.18, 0.84, 0.86),
					Vector4(1.50, 0.16, 0.70, 0.86),
					Vector4(2.05, 0.16, 0.44, 0.78),
				],
				"cabin": {"z0": -0.42, "z1": 0.92, "y0": 0.80, "y1": 1.36, "hx": 0.74, "rake_front": 0.40, "rake_rear": 0.30, "panel": false},
				"wheels": {"x": 0.84, "y": 0.32, "radius": 0.32, "width": 0.22, "z_front": -1.28, "z_rear": 1.22},
				"spoiler": false,
				"bed": null,
				"rack": false,
			}


static func _loft(paint: SurfaceTool, trim: SurfaceTool, stations: Array) -> void:
	var z_min := float(stations[0].x)
	var z_max := float(stations[stations.size() - 1].x)
	for i in stations.size() - 1:
		var a: Vector4 = stations[i]
		var b: Vector4 = stations[i + 1]
		var ra := _ring(a)
		var rb := _ring(b)
		_face(paint, ra[3], rb[3], rb[2], ra[2], _uv_side(ra[3], z_min, z_max), _uv_side(rb[3], z_min, z_max), _uv_side(rb[2], z_min, z_max), _uv_side(ra[2], z_min, z_max), Vector3.UP)
		_face(trim, ra[0], ra[1], rb[1], rb[0], _uv_rect(SIDE, 0, 1), _uv_rect(SIDE, 1, 1), _uv_rect(SIDE, 1, 0), _uv_rect(SIDE, 0, 0), Vector3.DOWN)
		_face(paint, ra[1], ra[2], rb[2], rb[1], _uv_side(ra[1], z_min, z_max), _uv_side(ra[2], z_min, z_max), _uv_side(rb[2], z_min, z_max), _uv_side(rb[1], z_min, z_max), Vector3.RIGHT)
		_face(paint, ra[3], ra[0], rb[0], rb[3], _uv_side(ra[3], z_min, z_max), _uv_side(ra[0], z_min, z_max), _uv_side(rb[0], z_min, z_max), _uv_side(rb[3], z_min, z_max), Vector3.LEFT)
	var nose := _ring(stations[0])
	var tail := _ring(stations[stations.size() - 1])
	_face(paint, nose[0], nose[3], nose[2], nose[1], _uv_rect(FACE, 0, 1), _uv_rect(FACE, 0, 0), _uv_rect(FACE, 1, 0), _uv_rect(FACE, 1, 1), Vector3(0, 0, -1))
	_face(paint, tail[1], tail[2], tail[3], tail[0], _uv_rect(FACE, 0, 1), _uv_rect(FACE, 0, 0), _uv_rect(FACE, 1, 0), _uv_rect(FACE, 1, 1), Vector3(0, 0, 1))


static func _ring(station: Vector4) -> Array[Vector3]:
	var z := station.x
	var y0 := station.y
	var y1 := station.z
	var hx := station.w
	return [
		Vector3(-hx, y0, z),
		Vector3(hx, y0, z),
		Vector3(hx, y1, z),
		Vector3(-hx, y1, z),
	]


static func _cabin(paint: SurfaceTool, glass: SurfaceTool, trim: SurfaceTool, cabin: Dictionary) -> void:
	var z0 := float(cabin["z0"])
	var z1 := float(cabin["z1"])
	var y0 := float(cabin["y0"])
	var y1 := float(cabin["y1"])
	var hx := float(cabin["hx"])
	var rake_f := float(cabin["rake_front"])
	var rake_r := float(cabin["rake_rear"])
	var roof_z0 := z0 + rake_f
	var roof_z1 := z1 - rake_r
	_face(paint, Vector3(-hx, y1, roof_z0), Vector3(-hx, y1, roof_z1), Vector3(hx, y1, roof_z1), Vector3(hx, y1, roof_z0), _uv_rect(TOP, 0, 0), _uv_rect(TOP, 0, 1), _uv_rect(TOP, 1, 1), _uv_rect(TOP, 1, 0), Vector3.UP)
	_add_box(paint, -hx, y0, z0, -hx + 0.07, y1, roof_z0, SIDE)
	_add_box(paint, hx - 0.07, y0, z0, hx, y1, roof_z0, SIDE)
	_add_box(paint, -hx, y0, roof_z1, -hx + 0.07, y1, z1, SIDE)
	_add_box(paint, hx - 0.07, y0, roof_z1, hx, y1, z1, SIDE)
	_add_box(trim, -hx + 0.08, y0 + 0.02, roof_z0 + 0.02, hx - 0.08, y1 - 0.04, roof_z1 - 0.02, SIDE)
	if bool(cabin["panel"]):
		_add_box(paint, -hx, y0, roof_z0, -hx + 0.06, y1, roof_z1, SIDE)
		_add_box(paint, hx - 0.06, y0, roof_z0, hx, y1, roof_z1, SIDE)
		var band_y := lerpf(y0, y1, 0.55)
		_window(glass, hx + 0.01, band_y, roof_z0 + 0.08, band_y + 0.28, roof_z1 - 0.08, true)
		_window(glass, -(hx + 0.01), band_y, roof_z0 + 0.08, band_y + 0.28, roof_z1 - 0.08, false)
	else:
		_window(glass, hx + 0.012, y0 + 0.06, roof_z0, y1 - 0.08, roof_z1, true)
		_window(glass, -(hx + 0.012), y0 + 0.06, roof_z0, y1 - 0.08, roof_z1, false)
		_add_box(trim, -hx * 0.72, y0 + 0.04, roof_z0 + 0.12, -hx * 0.18, y0 + 0.28, roof_z1 - 0.1, SIDE)
		_add_box(trim, hx * 0.18, y0 + 0.04, roof_z0 + 0.12, hx * 0.72, y0 + 0.28, roof_z1 - 0.1, SIDE)
	_face(
		glass,
		Vector3(-hx + 0.06, y0 + 0.04, z0 + 0.02),
		Vector3(hx - 0.06, y0 + 0.04, z0 + 0.02),
		Vector3(hx - 0.1, y1 - 0.04, roof_z0),
		Vector3(-hx + 0.1, y1 - 0.04, roof_z0),
		_uv_rect(FACE, 0, 1), _uv_rect(FACE, 1, 1), _uv_rect(FACE, 1, 0), _uv_rect(FACE, 0, 0),
		Vector3(0, 0.35, -1)
	)
	_face(
		glass,
		Vector3(hx - 0.08, y0 + 0.04, z1 - 0.02),
		Vector3(-hx + 0.08, y0 + 0.04, z1 - 0.02),
		Vector3(-hx + 0.12, y1 - 0.05, roof_z1),
		Vector3(hx - 0.12, y1 - 0.05, roof_z1),
		_uv_rect(FACE, 0, 1), _uv_rect(FACE, 1, 1), _uv_rect(FACE, 1, 0), _uv_rect(FACE, 0, 0),
		Vector3(0, 0.25, 1)
	)


static func _window(glass: SurfaceTool, x: float, y0: float, z0: float, y1: float, z1: float, right: bool) -> void:
	var hint := Vector3.RIGHT if right else Vector3.LEFT
	var a := Vector3(x, y0, z1)
	var b := Vector3(x, y0, z0)
	var c := Vector3(x, y1, z0)
	var d := Vector3(x, y1, z1)
	if right:
		_face(glass, b, a, d, c, _uv_rect(SIDE, 0, 1), _uv_rect(SIDE, 1, 1), _uv_rect(SIDE, 1, 0), _uv_rect(SIDE, 0, 0), hint)
	else:
		_face(glass, a, b, c, d, _uv_rect(SIDE, 0, 1), _uv_rect(SIDE, 1, 1), _uv_rect(SIDE, 1, 0), _uv_rect(SIDE, 0, 0), hint)


static func _fenders(paint: SurfaceTool, spec: Dictionary) -> void:
	var wheels: Dictionary = spec["wheels"]
	var radius := float(wheels["radius"])
	var x := float(wheels["x"])
	var width := float(wheels["width"])
	for side: float in [-1.0, 1.0]:
		for wz: float in [float(wheels["z_front"]), float(wheels["z_rear"])]:
			var inner := side * (x - width * 0.15)
			var outer := side * (x + width * 0.35)
			var x0 := minf(inner, outer)
			var x1 := maxf(inner, outer)
			_add_box(paint, x0, radius * 0.55, wz - radius * 0.92, x1, radius * 1.65, wz + radius * 0.82, TOP)


static func _bumpers(trim: SurfaceTool, spec: Dictionary) -> void:
	var nose: Vector4 = spec["body"][0]
	var tail: Vector4 = spec["body"][spec["body"].size() - 1]
	_add_box(trim, -nose.w * 0.92, 0.16, nose.x - 0.06, nose.w * 0.92, nose.z * 0.72, nose.x + 0.08, FACE)
	_add_box(trim, -tail.w * 0.9, 0.16, tail.x - 0.08, tail.w * 0.9, tail.z * 0.7, tail.x + 0.05, FACE)
	var grille_y := nose.z * 0.55
	_add_box(trim, -0.28, grille_y, nose.x - 0.08, 0.28, grille_y + 0.16, nose.x - 0.02, FACE)


static func _lights(front: SurfaceTool, rear: SurfaceTool, spec: Dictionary) -> void:
	var nose: Vector4 = spec["body"][0]
	var tail: Vector4 = spec["body"][spec["body"].size() - 1]
	var hy := nose.z * 0.78
	for side: float in [-0.62, 0.38]:
		_add_box(front, side, hy, nose.x - 0.07, side + 0.24, hy + 0.1, nose.x - 0.01, FACE)
	_add_box(rear, -tail.w * 0.78, tail.z * 0.62, tail.x + 0.01, -tail.w * 0.28, tail.z * 0.62 + 0.1, tail.x + 0.06, FACE)
	_add_box(rear, tail.w * 0.28, tail.z * 0.62, tail.x + 0.01, tail.w * 0.78, tail.z * 0.62 + 0.1, tail.x + 0.06, FACE)


static func _mirrors(paint: SurfaceTool, cabin: Dictionary) -> void:
	var z := float(cabin["z0"]) + float(cabin["rake_front"]) * 0.35
	var y := float(cabin["y0"]) + 0.18
	var hx := float(cabin["hx"])
	_add_box(paint, -hx - 0.14, y, z, -hx + 0.02, y + 0.08, z + 0.1, TOP)
	_add_box(paint, hx - 0.02, y, z, hx + 0.14, y + 0.08, z + 0.1, TOP)


static func _spoiler(paint: SurfaceTool, spec: Dictionary) -> void:
	var tail: Vector4 = spec["body"][spec["body"].size() - 1]
	var z := tail.x - 0.28
	_add_box(paint, -0.08, tail.z, z, 0.08, tail.z + 0.16, z + 0.08, SIDE)
	_add_box(paint, -0.72, tail.z + 0.14, z - 0.04, 0.72, tail.z + 0.2, z + 0.1, TOP)


static func _bed(paint: SurfaceTool, trim: SurfaceTool, bed: Dictionary) -> void:
	var z0 := float(bed["z0"])
	var z1 := float(bed["z1"])
	var y0 := float(bed["y0"])
	var y1 := float(bed["y1"])
	var hx := float(bed["hx"])
	_add_box(trim, -hx + 0.08, y0 - 0.04, z0, hx - 0.08, y0, z1 - 0.06, TOP)
	_add_box(paint, -hx, y0, z0, -hx + 0.08, y1, z1, SIDE)
	_add_box(paint, hx - 0.08, y0, z0, hx, y1, z1, SIDE)
	_add_box(paint, -hx, y0, z1 - 0.06, hx, y1 * 0.92, z1, FACE)


static func _rack(trim: SurfaceTool, cabin: Dictionary) -> void:
	var z0 := float(cabin["z0"]) + 0.35
	var z1 := float(cabin["z1"]) - 0.2
	var y := float(cabin["y1"]) + 0.02
	_add_box(trim, -0.62, y, z0, -0.54, y + 0.06, z1, SIDE)
	_add_box(trim, 0.54, y, z0, 0.62, y + 0.06, z1, SIDE)


static func _wheels(tire: SurfaceTool, rim: SurfaceTool, wheels: Dictionary) -> void:
	var x := float(wheels["x"])
	var y := float(wheels["y"])
	var radius := float(wheels["radius"])
	var width := float(wheels["width"])
	for side: float in [-1.0, 1.0]:
		for wz: float in [float(wheels["z_front"]), float(wheels["z_rear"])]:
			_wheel(tire, rim, Vector3(side * x, y, wz), radius, width, side)


static func _wheel(tire: SurfaceTool, rim: SurfaceTool, center: Vector3, radius: float, width: float, side: float) -> void:
	var segments := 12
	var x_out := center.x + side * width * 0.5
	var x_in := center.x - side * width * 0.5
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var d0 := Vector3(0, cos(a0), sin(a0))
		var d1 := Vector3(0, cos(a1), sin(a1))
		var out0 := Vector3(x_out, center.y, center.z) + Vector3(0, d0.y, d0.z) * radius
		var out1 := Vector3(x_out, center.y, center.z) + Vector3(0, d1.y, d1.z) * radius
		var in0 := Vector3(x_in, center.y, center.z) + Vector3(0, d0.y, d0.z) * radius
		var in1 := Vector3(x_in, center.y, center.z) + Vector3(0, d1.y, d1.z) * radius
		var u0 := float(i) / float(segments)
		var u1 := float(i + 1) / float(segments)
		_face(tire, out0, out1, in1, in0, Vector2(u0, 0.15), Vector2(u1, 0.15), Vector2(u1, 0.85), Vector2(u0, 0.85), d0 + d1)
		var hub := Vector3(x_out, center.y, center.z)
		var rim_r := radius * 0.62
		var cap0 := hub + Vector3(0, d0.y, d0.z) * rim_r
		var cap1 := hub + Vector3(0, d1.y, d1.z) * rim_r
		_face(rim, cap0, cap1, hub, hub, _rim_uv(d0), _rim_uv(d1), Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector3(side, 0, 0))


static func _add_box(tool: SurfaceTool, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, region: Rect2) -> void:
	var a := Vector3(x0, y0, z1)
	var b := Vector3(x1, y0, z1)
	var c := Vector3(x1, y1, z1)
	var d := Vector3(x0, y1, z1)
	var e := Vector3(x0, y0, z0)
	var f := Vector3(x1, y0, z0)
	var g := Vector3(x1, y1, z0)
	var h := Vector3(x0, y1, z0)
	_face(tool, e, h, g, f, _uv_rect(region, 0, 1), _uv_rect(region, 0, 0), _uv_rect(region, 1, 0), _uv_rect(region, 1, 1), Vector3(0, 0, -1))
	_face(tool, b, c, d, a, _uv_rect(region, 0, 1), _uv_rect(region, 0, 0), _uv_rect(region, 1, 0), _uv_rect(region, 1, 1), Vector3(0, 0, 1))
	_face(tool, h, d, c, g, _uv_rect(region, 0, 0), _uv_rect(region, 0, 1), _uv_rect(region, 1, 1), _uv_rect(region, 1, 0), Vector3.UP)
	_face(tool, e, f, b, a, _uv_rect(region, 0, 1), _uv_rect(region, 1, 1), _uv_rect(region, 1, 0), _uv_rect(region, 0, 0), Vector3.DOWN)
	_face(tool, f, g, c, b, _uv_rect(region, 0, 1), _uv_rect(region, 0, 0), _uv_rect(region, 1, 0), _uv_rect(region, 1, 1), Vector3.RIGHT)
	_face(tool, a, d, h, e, _uv_rect(region, 0, 1), _uv_rect(region, 0, 0), _uv_rect(region, 1, 0), _uv_rect(region, 1, 1), Vector3.LEFT)


static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, hint: Vector3) -> void:
	var normal := (b - a).cross(c - a)
	if normal.dot(hint) < 0.0:
		_quad(tool, a, d, c, b, ua, ud, uc, ub)
	else:
		_quad(tool, a, b, c, d, ua, ub, uc, ud)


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


static func _vert(tool: SurfaceTool, point: Vector3, uv: Vector2, normal: Vector3) -> void:
	tool.set_normal(normal)
	tool.set_uv(uv)
	tool.add_vertex(point)


static func _uv_side(point: Vector3, z_min: float, z_max: float) -> Vector2:
	var u := lerpf(SIDE.position.x, SIDE.position.x + SIDE.size.x, clampf((point.z - z_min) / maxf(z_max - z_min, 0.001), 0.0, 1.0))
	var v := lerpf(SIDE.position.y + SIDE.size.y, SIDE.position.y, clampf((point.y - 0.12) / 1.35, 0.0, 1.0))
	return Vector2(u, v)


static func _uv_rect(region: Rect2, u: float, v: float) -> Vector2:
	return Vector2(region.position.x + region.size.x * u, region.position.y + region.size.y * v)


static func _rim_uv(direction: Vector3) -> Vector2:
	return Vector2(0.5 + direction.z * 0.42, 0.5 - direction.y * 0.42)


static func _tool(material: Material) -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	return tool


static func _paint_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/car_paint.png")
	material.albedo_color = Color.WHITE
	material.roughness = 0.38
	material.metallic = 0.45
	material.clearcoat_enabled = true
	material.clearcoat = 0.35
	return material


static func _trim_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/car_trim.png")
	material.roughness = 0.72
	material.metallic = 0.05
	return material


static func _glass_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/car_glass.png")
	material.albedo_color = Color(0.75, 0.88, 0.95, 0.62)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.08
	material.metallic = 0.15
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func _tire_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/car_tire.png")
	material.roughness = 0.92
	return material


static func _rim_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/car_rim.png")
	material.roughness = 0.28
	material.metallic = 0.85
	return material


static func _light_material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.roughness = 0.25
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	return material
