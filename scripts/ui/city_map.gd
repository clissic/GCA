extends CanvasLayer

var _open := false
var _frame: SubViewportContainer
var _viewport: SubViewport
var _camera: Camera3D
var _marker: ColorRect


func _ready() -> void:
	name = "CityMap"
	layer = 30
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("city_map")
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("city_map"):
		return
	set_open(not _open)
	get_viewport().set_input_as_handled()


func set_open(value: bool) -> void:
	_open = value
	visible = value
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED
	if value:
		_fit_camera()
		_place_marker()


func _process(_delta: float) -> void:
	if not _open:
		return
	_fit_camera()
	_place_marker()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.06, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_frame = SubViewportContainer.new()
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.offset_left = 36.0
	_frame.offset_top = 36.0
	_frame.offset_right = -36.0
	_frame.offset_bottom = -56.0
	_frame.stretch = true
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	_viewport.own_world_3d = false
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_frame.add_child(_viewport)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.rotation_degrees = Vector3(-90, 0, 0)
	_camera.current = true
	_viewport.add_child(_camera)
	var title := Label.new()
	title.text = "Mapa    M cierra"
	title.position = Vector2(44, 8)
	add_child(title)
	_marker = ColorRect.new()
	_marker.color = Color(0.95, 0.22, 0.16)
	_marker.size = Vector2(12, 12)
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_marker)


func _limits() -> Rect2:
	var host := get_tree().get_first_node_in_group("road_graph_host")
	if host != null and "map_min" in host and "map_max" in host:
		var low: Vector2 = host.map_min
		var high: Vector2 = host.map_max
		return Rect2(low, high - low)
	var focus := Game.focus_position()
	return Rect2(Vector2(focus.x - 160.0, focus.z - 160.0), Vector2(320, 320))


func _fit_camera() -> void:
	var area := _limits()
	if area.size.x < 8.0 or area.size.y < 8.0:
		return
	var aspect := float(_viewport.size.x) / float(_viewport.size.y)
	_camera.size = maxf(area.size.y, area.size.x / aspect)
	var center := area.position + area.size * 0.5
	_camera.global_position = Vector3(center.x, 180.0, center.y)
	_camera.rotation_degrees = Vector3(-90, 0, 0)


func _place_marker() -> void:
	var area := _limits()
	var aspect := float(_viewport.size.x) / float(_viewport.size.y)
	var visible_height := _camera.size
	var visible_width := visible_height * aspect
	var center := area.position + area.size * 0.5
	var focus := Game.focus_position()
	var across := (focus.x - (center.x - visible_width * 0.5)) / visible_width
	var down := (focus.z - (center.y - visible_height * 0.5)) / visible_height
	var origin := _frame.global_position
	var frame_size := _frame.size
	if frame_size.x < 2.0:
		frame_size = get_viewport().get_visible_rect().size - Vector2(72, 92)
		origin = Vector2(36, 36)
	_marker.global_position = origin + Vector2(across * frame_size.x, down * frame_size.y) - _marker.size * 0.5
