extends CanvasLayer

var _continuar: Button
var _estado: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 40
	visible = false
	_armar()


func abrir() -> void:
	visible = true
	if _estado != null:
		_estado.text = ""
	if _continuar != null:
		_continuar.grab_focus.call_deferred()


func cerrar() -> void:
	visible = false
	if _estado != null:
		_estado.text = ""


func _armar() -> void:
	var fondo := Control.new()
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(fondo)
	var velo := ColorRect.new()
	velo.color = Color(0.02, 0.03, 0.04, 0.72)
	velo.set_anchors_preset(Control.PRESET_FULL_RECT)
	velo.mouse_filter = Control.MOUSE_FILTER_STOP
	fondo.add_child(velo)
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo.add_child(centro)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var caja := StyleBoxFlat.new()
	caja.bg_color = Color(0.07, 0.08, 0.1, 0.96)
	caja.set_corner_radius_all(6)
	caja.content_margin_left = 28.0
	caja.content_margin_right = 28.0
	caja.content_margin_top = 22.0
	caja.content_margin_bottom = 22.0
	panel.add_theme_stylebox_override("panel", caja)
	centro.add_child(panel)
	var columna := VBoxContainer.new()
	columna.add_theme_constant_override("separation", 10)
	panel.add_child(columna)
	var titulo := Label.new()
	titulo.text = "Pausa"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 28)
	titulo.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	columna.add_child(titulo)
	var ayuda := Label.new()
	ayuda.text = "Escape también sigue"
	ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ayuda.add_theme_color_override("font_color", Color(0.75, 0.74, 0.7))
	columna.add_child(ayuda)
	_continuar = _boton("Continuar")
	_continuar.pressed.connect(Game.resume)
	columna.add_child(_continuar)
	var guardar := _boton("Guardar")
	guardar.pressed.connect(_guardar)
	columna.add_child(guardar)
	var opciones := _boton("Opciones")
	opciones.pressed.connect(Game.abrir_opciones)
	columna.add_child(opciones)
	var reiniciar := _boton("Reiniciar")
	reiniciar.pressed.connect(Game.reload_session)
	columna.add_child(reiniciar)
	var titulo_btn := _boton("Salir al título")
	titulo_btn.pressed.connect(Game.exit_to_title)
	columna.add_child(titulo_btn)
	var salir := _boton("Salir")
	salir.pressed.connect(Game.quit_game)
	columna.add_child(salir)
	_estado = Label.new()
	_estado.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_estado.add_theme_color_override("font_color", Color(0.93, 0.84, 0.55))
	columna.add_child(_estado)


func _guardar() -> void:
	if Game.save_slot():
		_estado.text = "Partida guardada."
	else:
		_estado.text = "No se pudo guardar."


func _boton(texto: String) -> Button:
	var boton := Button.new()
	boton.text = texto
	boton.custom_minimum_size = Vector2(280, 40)
	boton.add_theme_font_size_override("font_size", 18)
	boton.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	boton.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.8))
	boton.add_theme_color_override("font_pressed_color", Color(0.96, 0.95, 0.92))
	boton.add_theme_color_override("font_focus_color", Color(1, 0.95, 0.8))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.16, 0.17, 0.2)
	normal.set_corner_radius_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.26, 0.24, 0.2)
	boton.add_theme_stylebox_override("normal", normal)
	boton.add_theme_stylebox_override("hover", hover)
	boton.add_theme_stylebox_override("pressed", hover)
	boton.add_theme_stylebox_override("focus", hover)
	return boton
