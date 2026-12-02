extends CanvasLayer

const FILAS: Array[String] = [
	"move_forward",
	"move_back",
	"move_left",
	"move_right",
	"interact",
	"fire",
	"aim",
	"reload",
	"run",
	"weapon_next",
	"weapon_1",
	"weapon_2",
	"weapon_3",
	"weapon_4",
	"weapon_5",
	"camera_preset",
	"city_map",
	"zoom_in",
	"zoom_out",
	"pause",
]

var _botones := {}
var _video: Array = []
var _aviso: Label
var _escuchando := ""
var _ignorar_mouse := false


func _ready() -> void:
	name = "MenuOpciones"
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 55
	visible = false
	_armar()


func abrir() -> void:
	_escuchando = ""
	visible = true
	if _aviso != null:
		_aviso.text = ""
	_refrescar_teclas()
	_pintar_video()


func cerrar() -> void:
	_escuchando = ""
	visible = false


func _armar() -> void:
	var fondo := Control.new()
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(fondo)
	var velo := ColorRect.new()
	velo.color = Color(0.02, 0.03, 0.04, 0.78)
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
	caja.bg_color = Color(0.07, 0.08, 0.1, 0.98)
	caja.set_corner_radius_all(6)
	caja.content_margin_left = 22.0
	caja.content_margin_right = 22.0
	caja.content_margin_top = 16.0
	caja.content_margin_bottom = 16.0
	panel.add_theme_stylebox_override("panel", caja)
	centro.add_child(panel)
	var columna := VBoxContainer.new()
	columna.add_theme_constant_override("separation", 8)
	panel.add_child(columna)
	var titulo := Label.new()
	titulo.text = "Opciones"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 26)
	titulo.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	columna.add_child(titulo)
	var ayuda := Label.new()
	ayuda.text = "Escala, suavizado y árboles. Caminar y manejar comparten tecla."
	ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ayuda.add_theme_color_override("font_color", Color(0.75, 0.74, 0.7))
	columna.add_child(ayuda)
	columna.add_child(_fila_video("Escala", "escala", [["50%", 0.5], ["75%", 0.75], ["100%", 1.0]]))
	columna.add_child(_fila_video("Suavizado", "msaa", [["Apagado", 0], ["2×", 2], ["4×", 4]]))
	columna.add_child(_fila_video("Árboles", "vegetacion", [["Sin corte", 0.0], ["40 m", 40.0], ["80 m", 80.0], ["140 m", 140.0]]))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 250)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columna.add_child(scroll)
	var lista := VBoxContainer.new()
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista.add_theme_constant_override("separation", 4)
	scroll.add_child(lista)
	for accion in FILAS:
		lista.add_child(_fila_tecla(accion))
	var fabrica := _boton("Restablecer controles", 260)
	fabrica.pressed.connect(_restablecer)
	columna.add_child(fabrica)
	var volver := _boton("Volver", 260)
	volver.pressed.connect(Game.cerrar_opciones)
	columna.add_child(volver)
	_aviso = Label.new()
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD
	_aviso.custom_minimum_size = Vector2(520, 0)
	_aviso.add_theme_color_override("font_color", Color(0.93, 0.84, 0.55))
	columna.add_child(_aviso)


func _fila_video(titulo: String, grupo: String, opciones: Array) -> HBoxContainer:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	var nombre := Label.new()
	nombre.text = titulo
	nombre.custom_minimum_size = Vector2(110, 0)
	nombre.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fila.add_child(nombre)
	for item in opciones:
		var par: Array = item
		var boton := _boton(String(par[0]), 96)
		boton.custom_minimum_size = Vector2(96, 34)
		boton.pressed.connect(_elegir_video.bind(grupo, par[1]))
		_video.append({"boton": boton, "grupo": grupo, "valor": par[1]})
		fila.add_child(boton)
	return fila


func _fila_tecla(accion: String) -> HBoxContainer:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 8)
	var nombre := Label.new()
	nombre.text = _etiqueta(accion)
	nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nombre.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fila.add_child(nombre)
	var boton := _boton(Game.nombre_control(accion), 200)
	boton.custom_minimum_size = Vector2(200, 32)
	boton.pressed.connect(_escuchar.bind(accion))
	_botones[accion] = boton
	fila.add_child(boton)
	return fila


func _elegir_video(grupo: String, valor) -> void:
	_escuchando = ""
	if grupo == "escala":
		Game.fijar_escala(float(valor))
	elif grupo == "msaa":
		Game.fijar_msaa(int(valor))
	elif grupo == "vegetacion":
		Game.fijar_vegetacion(float(valor))
	_aviso.text = ""
	_pintar_video()


func _escuchar(accion: String) -> void:
	_escuchando = accion
	_ignorar_mouse = true
	_soltar_mouse.call_deferred()
	_aviso.text = "Apretá una tecla o un botón del mouse. Escape cancela."
	if _botones.has(accion):
		(_botones[accion] as Button).text = "..."


func _soltar_mouse() -> void:
	_ignorar_mouse = false


func _restablecer() -> void:
	_escuchando = ""
	Game.restablecer_controles()
	_refrescar_teclas()
	_aviso.text = "Controles de fábrica."


func _refrescar_teclas() -> void:
	for accion in _botones.keys():
		(_botones[accion] as Button).text = Game.nombre_control(String(accion))


func _pintar_video() -> void:
	for item in _video:
		var boton: Button = item["boton"]
		var activo := false
		var grupo := String(item["grupo"])
		if grupo == "escala":
			activo = is_equal_approx(float(item["valor"]), Game.escala_actual())
		elif grupo == "msaa":
			activo = int(item["valor"]) == Game.msaa_actual()
		elif grupo == "vegetacion":
			activo = is_equal_approx(float(item["valor"]), Game.vegetacion_actual())
		_marcar(boton, activo)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _escuchando != "":
		if event is InputEventMouseButton:
			var mouse := event as InputEventMouseButton
			if not mouse.pressed or _ignorar_mouse:
				return
			if int(mouse.button_index) < int(MOUSE_BUTTON_LEFT):
				return
			var nuevo_mouse := InputEventMouseButton.new()
			nuevo_mouse.button_index = mouse.button_index
			_confirmar(nuevo_mouse)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey:
			var tecla := event as InputEventKey
			if not tecla.pressed or tecla.echo:
				return
			if tecla.physical_keycode == KEY_ESCAPE or tecla.keycode == KEY_ESCAPE:
				_escuchando = ""
				_aviso.text = "Cancelado."
				_refrescar_teclas()
				get_viewport().set_input_as_handled()
				return
			var nueva := InputEventKey.new()
			if tecla.physical_keycode != KEY_NONE:
				nueva.physical_keycode = tecla.physical_keycode
			else:
				nueva.physical_keycode = tecla.keycode
			_confirmar(nueva)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var cerrar_tecla := event as InputEventKey
		if cerrar_tecla.pressed and not cerrar_tecla.echo and (cerrar_tecla.physical_keycode == KEY_ESCAPE or cerrar_tecla.keycode == KEY_ESCAPE):
			Game.cerrar_opciones()
			get_viewport().set_input_as_handled()


func _confirmar(ev: InputEvent) -> void:
	var accion := _escuchando
	_escuchando = ""
	var error := Game.asignar_tecla(accion, ev)
	if error == "":
		_aviso.text = "Listo."
	else:
		_aviso.text = error
	_refrescar_teclas()


func _etiqueta(accion: String) -> String:
	match accion:
		"move_forward":
			return "Adelante / acelerar"
		"move_back":
			return "Atrás / frenar"
		"move_left":
			return "Izquierda / doblar"
		"move_right":
			return "Derecha / doblar"
		"interact":
			return "Subir y bajar"
		"fire":
			return "Disparar"
		"aim":
			return "Apuntar"
		"reload":
			return "Recargar"
		"run":
			return "Correr"
		"weapon_next":
			return "Enfundar / siguiente"
		"weapon_1":
			return "Ranura 1"
		"weapon_2":
			return "Ranura 2"
		"weapon_3":
			return "Ranura 3"
		"weapon_4":
			return "Ranura 4"
		"weapon_5":
			return "Ranura 5"
		"camera_preset":
			return "Cámara"
		"city_map":
			return "Mapa"
		"zoom_in":
			return "Acercar"
		"zoom_out":
			return "Alejar"
		"pause":
			return "Pausa"
		_:
			return accion


func _boton(texto: String, ancho: float) -> Button:
	var boton := Button.new()
	boton.text = texto
	boton.custom_minimum_size = Vector2(ancho, 36)
	boton.add_theme_font_size_override("font_size", 16)
	boton.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	boton.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.8))
	boton.add_theme_color_override("font_pressed_color", Color(0.96, 0.95, 0.92))
	boton.add_theme_color_override("font_focus_color", Color(1, 0.95, 0.8))
	_marcar(boton, false)
	return boton


func _marcar(boton: Button, activo: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.35, 0.32, 0.22) if activo else Color(0.16, 0.17, 0.2)
	normal.set_corner_radius_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.42, 0.36, 0.22) if activo else Color(0.26, 0.24, 0.2)
	boton.add_theme_stylebox_override("normal", normal)
	boton.add_theme_stylebox_override("hover", hover)
	boton.add_theme_stylebox_override("pressed", hover)
	boton.add_theme_stylebox_override("focus", hover)
