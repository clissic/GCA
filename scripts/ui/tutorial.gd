extends CanvasLayer

const PASOS: PackedStringArray = [
	"Caminá unos metros por la vereda.",
	"Enfundá el arma con Q, o apretá de nuevo la ranura.",
	"Subí al auto estacionado con E.",
	"Abrí el mapa con M.",
]

var _paso := 0
var _origen := Vector3.ZERO
var _cerrado := false
var _etiqueta: Label
var _arma: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 16
	add_to_group("tutorial")
	var pawn := Game.player
	if pawn != null and is_instance_valid(pawn):
		_origen = pawn.global_position
		var arma = pawn.get("weapon")
		if arma != null and arma.has_signal("ammo_changed"):
			_arma = arma
			if not arma.ammo_changed.is_connected(_al_enfundar):
				arma.ammo_changed.connect(_al_enfundar)
	if not EventBus.entered_vehicle.is_connected(_al_subir):
		EventBus.entered_vehicle.connect(_al_subir)
	var mapa := get_tree().get_first_node_in_group("city_map")
	if mapa != null and not mapa.visibility_changed.is_connected(_al_mapa):
		mapa.visibility_changed.connect(_al_mapa)
	_armar()
	revisar()


func paso_actual() -> int:
	return _paso


func texto_actual() -> String:
	if _paso < 0 or _paso >= PASOS.size():
		return ""
	return PASOS[_paso]


func saltar() -> void:
	_cerrar()


func revisar() -> void:
	if _cerrado:
		return
	var pawn := Game.player
	if _paso == 0 and pawn != null and is_instance_valid(pawn):
		var puesto := pawn.global_position
		var dist := Vector2(puesto.x - _origen.x, puesto.z - _origen.z).length()
		if dist >= 3.0:
			_avanzar()
			return
	if _paso == 1 and _arma != null and _arma.get("equipped") == false:
		_avanzar()
		return
	if _paso == 2 and pawn != null and is_instance_valid(pawn) and pawn.get("seated") == true:
		_avanzar()
		return
	if _paso == 3:
		var mapa := get_tree().get_first_node_in_group("city_map")
		if mapa != null and mapa.visible:
			_avanzar()


func _process(_delta: float) -> void:
	revisar()


func _al_enfundar() -> void:
	if _paso == 1:
		revisar()


func _al_subir(_pawn: Node, _vehicle: Node) -> void:
	if _paso == 2:
		revisar()


func _al_mapa() -> void:
	if _paso == 3:
		revisar()


func _avanzar() -> void:
	if _cerrado:
		return
	_paso += 1
	if _paso >= PASOS.size():
		_cerrar()
		return
	_mostrar()
	revisar()


func _cerrar() -> void:
	if _cerrado:
		return
	_cerrado = true
	Game.marcar_tutorial_visto()
	queue_free()


func _armar() -> void:
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(raiz)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 16.0
	panel.offset_top = 16.0
	panel.offset_right = 440.0
	panel.offset_bottom = 168.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var caja := StyleBoxFlat.new()
	caja.bg_color = Color(0.07, 0.08, 0.1, 0.92)
	caja.set_corner_radius_all(6)
	caja.content_margin_left = 14.0
	caja.content_margin_right = 14.0
	caja.content_margin_top = 10.0
	caja.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", caja)
	raiz.add_child(panel)
	var columna := VBoxContainer.new()
	columna.add_theme_constant_override("separation", 6)
	panel.add_child(columna)
	var arriba := Label.new()
	arriba.text = "Un minuto, en esta esquina."
	arriba.add_theme_color_override("font_color", Color(0.75, 0.74, 0.7))
	columna.add_child(arriba)
	_etiqueta = Label.new()
	_etiqueta.autowrap_mode = TextServer.AUTOWRAP_WORD
	_etiqueta.custom_minimum_size = Vector2(390, 48)
	_etiqueta.add_theme_font_size_override("font_size", 18)
	_etiqueta.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	columna.add_child(_etiqueta)
	var saltar := Button.new()
	saltar.text = "Saltar"
	saltar.custom_minimum_size = Vector2(120, 32)
	saltar.pressed.connect(_cerrar)
	columna.add_child(saltar)
	_mostrar()


func _mostrar() -> void:
	if _etiqueta == null or _paso >= PASOS.size():
		return
	_etiqueta.text = "%d / %d   %s" % [_paso + 1, PASOS.size(), PASOS[_paso]]
