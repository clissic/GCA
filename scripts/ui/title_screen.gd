extends Control


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_armar()


func _armar() -> void:
	var fondo := ColorRect.new()
	fondo.color = Color(0.07, 0.08, 0.1, 1)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(fondo)
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centro)
	var columna := VBoxContainer.new()
	columna.add_theme_constant_override("separation", 12)
	columna.alignment = BoxContainer.ALIGNMENT_CENTER
	centro.add_child(columna)
	var titulo := Label.new()
	titulo.text = "Sandbox Cenital"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 42)
	titulo.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	columna.add_child(titulo)
	var sub := Label.new()
	sub.text = "Ciudad Vieja, a pie o en auto"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Color(0.75, 0.74, 0.7))
	columna.add_child(sub)
	var espacio := Control.new()
	espacio.custom_minimum_size = Vector2(0, 18)
	columna.add_child(espacio)
	var nueva := _boton("Nueva partida")
	nueva.pressed.connect(Game.start_new_game)
	columna.add_child(nueva)
	if Game.has_save():
		var seguir := _boton("Continuar")
		seguir.pressed.connect(Game.start_continue)
		columna.add_child(seguir)
	var opciones := _boton("Opciones")
	opciones.pressed.connect(Game.abrir_opciones)
	columna.add_child(opciones)
	var salir := _boton("Salir")
	salir.pressed.connect(Game.quit_game)
	columna.add_child(salir)
	nueva.grab_focus.call_deferred()


func _boton(texto: String) -> Button:
	var boton := Button.new()
	boton.text = texto
	boton.custom_minimum_size = Vector2(280, 44)
	boton.add_theme_font_size_override("font_size", 20)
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
