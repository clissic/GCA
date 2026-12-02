extends CanvasLayer

var _health: ProgressBar
var _speed: Label
var _weapon: Label
var _ammo: Label
var _heat: Label
var _aviso: Control
var _fps: Label
var _pause: Label
var _crosshair: Control
var _scope: ColorRect
var _scope_marks: Control
var _scope_material: ShaderMaterial
var _minimap_camera: Camera3D
var _minimap_view: SubViewport
var _minimap_tick := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build()
	if Game.pide_tutorial():
		var guia: Node = load("res://scripts/ui/tutorial.gd").new()
		add_child(guia)


func _process(delta: float) -> void:
	var pawn := Game.player as OnFootPawn
	var controlled := Game.controlled
	if pawn != null and is_instance_valid(pawn) and pawn.damageable != null:
		_health.value = pawn.damageable.fraction() * 100.0
	var speed := 0.0
	var on_foot := pawn != null and is_instance_valid(pawn) and not pawn.seated
	_speed.visible = not on_foot
	if not on_foot and controlled is CharacterBody3D and is_instance_valid(controlled):
		var body := controlled as CharacterBody3D
		speed = Vector2(body.velocity.x, body.velocity.z).length()
		_speed.text = "Velocidad  %.1f m/s" % speed
	if pawn != null and is_instance_valid(pawn):
		var weapon := pawn.weapon.current()
		if weapon != null:
			_weapon.text = weapon.label
			var extra := "   recarga" if pawn.weapon.reload_left > 0.0 else ""
			_ammo.text = "%d / %d%s" % [pawn.weapon.ammo_in_mag(), weapon.magazine, extra]
		else:
			_weapon.text = "Sin arma"
			_ammo.text = ""
	var heat := get_tree().get_first_node_in_group("heat")
	if heat != null and "level" in heat:
		_heat.text = "Heat  %d" % int(heat.level)
	if _aviso != null:
		var visto := false
		if heat != null and heat.get("jugador_visto") == true:
			visto = true
		_aviso.visible = visto
	_fps.text = "FPS  %d" % Engine.get_frames_per_second()
	_pause.visible = get_tree().paused
	var camera := get_viewport().get_camera_3d()
	var show_crosshair := false
	var show_scope := false
	var scope_mask := 0.0
	if camera is CameraRig:
		var rig := camera as CameraRig
		var looking := rig.uses_mouse_look() and not get_tree().paused
		var armed := pawn != null and pawn.weapon != null and pawn.weapon.equipped
		show_scope = looking and armed and rig.scoped()
		show_crosshair = looking and armed and not show_scope
		scope_mask = 0.94 if rig.preset == 2 else 0.0
		if _crosshair != null and show_crosshair:
			_crosshair.scale = Vector2(0.62, 0.62) if rig.is_aiming() else Vector2.ONE
	if _crosshair != null:
		_crosshair.visible = show_crosshair
	if _scope != null:
		_scope.visible = show_scope
		_scope_marks.visible = show_scope
		if _scope_material != null:
			_scope_material.set_shader_parameter("shade", scope_mask)
	if _minimap_camera != null:
		var focus := Game.focus_position()
		_minimap_camera.global_position = Vector3(focus.x, focus.y + 70.0, focus.z)
		_minimap_camera.rotation_degrees = Vector3(-90, 0, 0)
		_minimap_tick += delta
		if _minimap_view != null and _minimap_tick >= 0.12:
			_minimap_tick = 0.0
			_minimap_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _build() -> void:
	var life := Color(0.28, 0.78, 0.32)
	var heart := TextureRect.new()
	heart.texture = _heart_icon(life)
	heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	heart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	heart.set_anchors_preset(Control.PRESET_TOP_LEFT)
	heart.offset_left = 14.0
	heart.offset_top = 12.0
	heart.offset_right = 36.0
	heart.offset_bottom = 34.0
	add_child(heart)
	_health = ProgressBar.new()
	_health.max_value = 100
	_health.value = 100
	_health.show_percentage = false
	_health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_health.offset_left = 40.0
	_health.offset_top = 18.0
	_health.offset_right = 201.0
	_health.offset_bottom = 30.6
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.07, 0.05, 0.82)
	track.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = life
	fill.set_corner_radius_all(2)
	_health.add_theme_stylebox_override("background", track)
	_health.add_theme_stylebox_override("fill", fill)
	add_child(_health)
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.set_anchors_preset(Control.PRESET_TOP_LEFT)
	info.offset_left = 18.0
	info.offset_top = 36.0
	info.offset_right = 280.0
	info.offset_bottom = 150.0
	add_child(info)
	_speed = _line(info, "Velocidad")
	_speed.visible = false
	_heat = _line(info, "Heat  0")
	_fps = _line(info, "FPS")
	_pause = _line(info, "PAUSA")
	_pause.visible = false
	var weapons := VBoxContainer.new()
	weapons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapons.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	weapons.offset_left = -280.0
	weapons.offset_top = 16.0
	weapons.offset_right = -18.0
	weapons.offset_bottom = 92.0
	weapons.alignment = BoxContainer.ALIGNMENT_END
	add_child(weapons)
	_weapon = _line(weapons, "Pistola")
	_ammo = _line(weapons, "12 / 12")
	_weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon.add_theme_font_size_override("font_size", 22)
	_ammo.add_theme_font_size_override("font_size", 20)
	_build_minimap()
	_build_aviso()
	_build_crosshair()
	_build_scope()
	var map_script: Script = load("res://scripts/ui/city_map.gd")
	add_child(map_script.new())


func _build_crosshair() -> void:
	_crosshair = Control.new()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crosshair.visible = false
	add_child(_crosshair)
	_hair(0.0, -15.0, 2.0, 10.0)
	_hair(0.0, 15.0, 2.0, 10.0)
	_hair(-15.0, 0.0, 10.0, 2.0)
	_hair(15.0, 0.0, 10.0, 2.0)
	_hair(0.0, 0.0, 3.0, 3.0)


func _hair(x: float, y: float, width: float, height: float) -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.7)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_hair(shade, x + 1.0, y + 1.0, width + 2.0, height + 2.0)
	var mark := ColorRect.new()
	mark.color = Color(0.96, 0.96, 0.93, 0.95)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_hair(mark, x, y, width, height)


func _place_hair(mark: Control, x: float, y: float, width: float, height: float) -> void:
	mark.set_anchors_preset(Control.PRESET_CENTER)
	mark.offset_left = x - width * 0.5
	mark.offset_top = y - height * 0.5
	mark.offset_right = x + width * 0.5
	mark.offset_bottom = y + height * 0.5
	_crosshair.add_child(mark)


func _build_scope() -> void:
	_scope = ColorRect.new()
	_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope.visible = false
	_scope_material = ShaderMaterial.new()
	_scope_material.shader = load("res://shaders/scope_mask.gdshader")
	_scope.material = _scope_material
	add_child(_scope)
	_scope_marks = Control.new()
	_scope_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope_marks.visible = false
	add_child(_scope_marks)
	_scope_line(-46.0, 0.0, 28.0, 2.0)
	_scope_line(46.0, 0.0, 28.0, 2.0)
	_scope_line(0.0, -46.0, 2.0, 28.0)
	_scope_line(0.0, 46.0, 2.0, 28.0)
	_scope_line(-18.0, 0.0, 8.0, 2.0)
	_scope_line(18.0, 0.0, 8.0, 2.0)
	_scope_line(0.0, -18.0, 2.0, 8.0)
	_scope_line(0.0, 18.0, 2.0, 8.0)
	_scope_line(0.0, 0.0, 3.0, 3.0)


func _scope_line(x: float, y: float, width: float, height: float) -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.8)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_scope(shade, x + 1.0, y + 1.0, width + 2.0, height + 2.0)
	var mark := ColorRect.new()
	mark.color = Color(0.95, 0.16, 0.14, 0.95)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_scope(mark, x, y, width, height)


func _place_scope(mark: Control, x: float, y: float, width: float, height: float) -> void:
	mark.set_anchors_preset(Control.PRESET_CENTER)
	mark.offset_left = x - width * 0.5
	mark.offset_top = y - height * 0.5
	mark.offset_right = x + width * 0.5
	mark.offset_bottom = y + height * 0.5
	_scope_marks.add_child(mark)


func _heart_icon(color: Color) -> Texture2D:
	var rows := PackedStringArray([
		"0011100011100",
		"0111110111110",
		"1111111111111",
		"1111111111111",
		"0111111111110",
		"0011111111100",
		"0001111111000",
		"0000111110000",
		"0000011100000",
		"0000001000000",
	])
	var scale := 2
	var width := rows[0].length() * scale
	var height := rows.size() * scale
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for row in rows.size():
		var line: String = rows[row]
		for col in line.length():
			if line[col] != "1":
				continue
			for sy in scale:
				for sx in scale:
					image.set_pixel(col * scale + sx, row * scale + sy, color)
	return ImageTexture.create_from_image(image)


func _line(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


func _build_aviso() -> void:
	var caja := HBoxContainer.new()
	caja.name = "ALaVista"
	caja.visible = false
	caja.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caja.alignment = BoxContainer.ALIGNMENT_CENTER
	caja.add_theme_constant_override("separation", 10)
	caja.set_anchors_preset(Control.PRESET_CENTER_TOP)
	caja.offset_left = -130.0
	caja.offset_top = 16.0
	caja.offset_right = 130.0
	caja.offset_bottom = 58.0
	add_child(caja)
	var faro := ColorRect.new()
	faro.name = "Faro"
	faro.custom_minimum_size = Vector2(22.0, 22.0)
	faro.color = Color(0.92, 0.12, 0.10)
	faro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caja.add_child(faro)
	var texto := Label.new()
	texto.text = "A LA VISTA"
	texto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texto.add_theme_font_size_override("font_size", 26)
	texto.add_theme_color_override("font_color", Color(0.96, 0.18, 0.12))
	caja.add_child(texto)
	_aviso = caja


func _build_minimap() -> void:
	var width := 211.0
	var height := 119.0
	var frame := ColorRect.new()
	frame.color = Color(0.04, 0.05, 0.06, 0.9)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	frame.offset_left = 14.0
	frame.offset_top = -(height + 22.0)
	frame.offset_right = width + 22.0
	frame.offset_bottom = -12.0
	add_child(frame)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	container.offset_left = 18.0
	container.offset_top = -(height + 18.0)
	container.offset_right = width + 18.0
	container.offset_bottom = -16.0
	var shader := ShaderMaterial.new()
	shader.shader = load("res://shaders/minimap_posterize.gdshader")
	container.material = shader
	add_child(container)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(422, 238)
	viewport.own_world_3d = false
	viewport.handle_input_locally = false
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(viewport)
	_minimap_view = viewport
	_minimap_camera = Camera3D.new()
	_minimap_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_minimap_camera.size = 58.0
	_minimap_camera.current = true
	viewport.add_child(_minimap_camera)
