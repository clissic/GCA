extends StaticBody3D


func _ready() -> void:
	collision_layer = Layers.WORLD
	collision_mask = 0
	$Damageable.died.connect(_on_died)


func _on_died() -> void:
	var mesh := $Mesh as MeshInstance3D
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.25, 0.25, 0.25)
	mesh.material_override = material
	await get_tree().create_timer(0.6).timeout
	if is_instance_valid(self):
		queue_free()
