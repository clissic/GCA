class_name Aim
extends RefCounted

static func point(plane_y: float, viewport: Viewport) -> Vector3:
	var camera := viewport.get_camera_3d()
	if camera == null:
		return Vector3(0, plane_y, 0)
	var mouse := viewport.get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var direction := camera.project_ray_normal(mouse)
	if absf(direction.y) < 0.00001:
		return origin
	var t := (plane_y - origin.y) / direction.y
	if t < 0.0:
		return origin
	return origin + direction * t
