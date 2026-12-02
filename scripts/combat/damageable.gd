class_name Damageable
extends Node

signal health_changed(current: float, maximum: float)
signal died

@export var max_health := 100.0

var health := 100.0
var iframe := 0.0


func _ready() -> void:
	health = max_health
	health_changed.emit(health, max_health)


func _process(delta: float) -> void:
	if iframe > 0.0:
		iframe = maxf(0.0, iframe - delta)


func apply_damage(amount: float, source: Node, impulse: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0.0 or health <= 0.0 or iframe > 0.0:
		return
	health = maxf(0.0, health - amount)
	iframe = 0.04
	health_changed.emit(health, max_health)
	EventBus.damaged.emit(get_parent(), amount, source)
	if impulse != Vector3.ZERO:
		var parent := get_parent()
		if parent != null and parent.has_method("add_shove"):
			parent.add_shove(impulse)
		elif parent is CharacterBody3D:
			(parent as CharacterBody3D).velocity += impulse
	if health <= 0.0:
		EventBus.died.emit(get_parent(), source)
		died.emit()


func fraction() -> float:
	if max_health <= 0.0:
		return 0.0
	return health / max_health
