extends Node3D

@export var mode := "obstacles"


func _ready() -> void:
	match mode:
		"walls":
			_box(Vector3(0, 1, -18), Vector3(28, 2, 1))
			_box(Vector3(-14, 1, 0), Vector3(1, 2, 24))
			_box(Vector3(14, 1, 0), Vector3(1, 2, 24))
		"dummies":
			var packed := load("res://scenes/gym/target_dummy.tscn") as PackedScene
			for i in 4:
				var dummy := packed.instantiate()
				dummy.position = Vector3(-6.0 + i * 4.0, 0, -8)
				add_child(dummy)
		_:
			_box(Vector3(3, 0.5, -5), Vector3(2, 1, 2))
			_box(Vector3(-4, 0.75, -8), Vector3(1.2, 1.5, 3))
			_box(Vector3(0, 0.4, -12), Vector3(6, 0.8, 1))


func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.45, 0.48, 0.42)
	material.albedo_texture = load("res://assets/textures/facade_b.png")
	mesh.material_override = material
	body.add_child(mesh)
	add_child(body)
