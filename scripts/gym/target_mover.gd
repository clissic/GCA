extends Node3D

@export var speed := 6.0


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var camera := get_viewport().get_camera_3d()
	var direction := Vector3(input.x, 0, input.y)
	if camera != null:
		var forward := -camera.global_basis.z
		var right := camera.global_basis.x
		forward.y = 0.0
		right.y = 0.0
		direction = right.normalized() * input.x + forward.normalized() * input.y
	global_position += direction * speed * delta
	global_position.y = 0.5
