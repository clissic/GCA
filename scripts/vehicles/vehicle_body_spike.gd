extends VehicleBody3D

## Spike de comparación. No entra en el árbol del distrito.

@export var engine_power := 90.0
@export var steer_limit := 0.45


func _ready() -> void:
	var overview := get_node_or_null("../Overview") as Camera3D
	if overview != null:
		overview.global_position = Vector3(0, 16, 18)
		overview.look_at(Vector3(0, 0.5, 0), Vector3.UP)


func _physics_process(_delta: float) -> void:
	steering = Input.get_axis("steer_left", "steer_right") * steer_limit
	var throttle := Input.get_action_strength("accelerate")
	var reverse := Input.get_action_strength("brake")
	if throttle > 0.0:
		engine_force = throttle * engine_power
		brake = 0.0
	elif reverse > 0.0:
		engine_force = -reverse * engine_power * 0.45
		brake = 0.4
	else:
		engine_force = 0.0
		brake = 0.15
