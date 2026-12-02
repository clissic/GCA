class_name Projectile
extends Area3D

var direction := Vector3.FORWARD
var speed := 28.0
var damage := 40.0
var blast_radius := 4.0
var knockback := 4.0
var drop := 0.0
var max_range := 42.0
var source: Node
var exclude: Array[RID] = []
var _velocity := Vector3.ZERO
var _travel := 0.0
var _smoke := 0.0


func _ready() -> void:
	add_to_group("projectile")
	collision_layer = Layers.PROJECTILE
	collision_mask = 0


func launch(origin: Vector3, dir: Vector3, shot_damage: float, radius: float, shot_speed: float, shot_source: Node, shot_exclude: Array[RID], shot_gravity: float = 0.0, shot_knock: float = 4.0, shot_range: float = 42.0) -> void:
	global_position = origin
	direction = dir.normalized()
	damage = shot_damage
	blast_radius = radius
	speed = maxf(shot_speed, 1.0)
	drop = shot_gravity
	knockback = shot_knock
	max_range = shot_range
	source = shot_source
	exclude = shot_exclude
	_velocity = direction * speed
	_dress()
	_face(_velocity)


func _physics_process(delta: float) -> void:
	_velocity.y -= drop * delta
	var step := _velocity * delta
	var dist := step.length()
	if dist < 0.0001:
		queue_free()
		return
	if _travel + dist > max_range:
		step = step.normalized() * maxf(max_range - _travel, 0.0)
		dist = step.length()
	var next := global_position + step
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(global_position, next, Layers.SOLID)
	query.exclude = exclude
	var hit := space.intersect_ray(query)
	_travel += dist
	if hit.is_empty():
		global_position = next
		_face(_velocity)
		_puff(delta)
		if _travel >= max_range - 0.01:
			queue_free()
		return
	_explode(hit.position, hit.normal, hit.collider)


func _explode(at: Vector3, normal: Vector3, direct: Object) -> void:
	var space := get_world_3d().direct_space_state
	if blast_radius <= 0.0:
		_hurt(direct, at, _velocity.normalized() * knockback)
	else:
		_hurt(direct, at, Vector3.ZERO)
		var shape := SphereShape3D.new()
		shape.radius = blast_radius
		var params := PhysicsShapeQueryParameters3D.new()
		params.shape = shape
		params.transform = Transform3D(Basis(), at)
		params.collision_mask = Layers.PAWN | Layers.VEHICLE | Layers.PEDESTRIAN
		params.exclude = exclude
		for found in space.intersect_shape(params, 16):
			if found.collider == direct:
				continue
			_hurt(found.collider, at, Vector3.ZERO)
	_mark(at, normal)
	EventBus.impact.emit(at)
	queue_free()


func _hurt(body: Object, at: Vector3, push: Vector3) -> void:
	if body == null or body == source or not (body is Node):
		return
	var node := body as Node
	if not node.has_node("Damageable"):
		return
	var amount := damage
	if blast_radius > 0.0 and node is Node3D:
		var away := (node as Node3D).global_position + Vector3(0, 0.9, 0) - at
		var dist := away.length()
		var fall := 1.0 - clampf(dist / blast_radius, 0.0, 1.0)
		fall *= fall
		amount = damage * maxf(fall, 0.2)
		away.y = 0.45
		if away.length_squared() < 0.01:
			away = Vector3.UP
		push = away.normalized() * knockback * maxf(fall, 0.35)
		push.y = 3.2 * maxf(fall, 0.25)
	if node is ArcadeVehicle:
		push *= 0.4
	node.get_node("Damageable").apply_damage(amount, source, push)


func _dress() -> void:
	var mesh_node := get_node_or_null("Mesh") as MeshInstance3D
	if mesh_node == null:
		mesh_node = MeshInstance3D.new()
		mesh_node.name = "Mesh"
		add_child(mesh_node)
	if blast_radius > 0.0:
		var body := _rocket_mesh()
		mesh_node.mesh = body
		mesh_node.material_override = body.material
		mesh_node.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	else:
		var box := BoxMesh.new()
		var length := clampf(speed * 0.016, 0.45, 1.5)
		box.size = Vector3(0.045, 0.045, length)
		mesh_node.mesh = box
		mesh_node.material_override = _tracer_material()


func _rocket_mesh() -> CylinderMesh:
	var body := CylinderMesh.new()
	body.top_radius = 0.055
	body.bottom_radius = 0.075
	body.height = 0.46
	body.radial_segments = 8
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/gun_metal.png")
	material.albedo_color = Color(0.78, 0.8, 0.74)
	material.metallic = 0.45
	material.roughness = 0.42
	body.material = material
	return body


func _tracer_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/tracer.png")
	material.albedo_color = Color(1.0, 0.86, 0.45)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.72, 0.28)
	material.emission_energy_multiplier = 2.2
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func _face(velocity: Vector3) -> void:
	if velocity.length_squared() < 0.0001:
		return
	var up := Vector3.RIGHT if absf(velocity.normalized().dot(Vector3.UP)) > 0.96 else Vector3.UP
	look_at(global_position + velocity, up)


func _puff(delta: float) -> void:
	if blast_radius <= 0.0:
		return
	_smoke += delta
	if _smoke < 0.04:
		return
	_smoke = 0.0
	var puff := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	sphere.radial_segments = 6
	sphere.rings = 3
	puff.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.75, 0.72, 0.66, 0.45)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material_override = material
	get_tree().current_scene.add_child(puff)
	puff.global_position = global_position
	var tween := puff.create_tween()
	tween.tween_property(puff, "scale", Vector3(2.4, 2.4, 2.4), 0.35)
	tween.parallel().tween_property(material, "albedo_color:a", 0.0, 0.35)
	tween.tween_callback(puff.queue_free)


func _mark(at: Vector3, normal: Vector3) -> void:
	if normal.length_squared() < 0.001:
		normal = Vector3.UP
	normal = normal.normalized()
	var decal := MeshInstance3D.new()
	var quad := QuadMesh.new()
	var size := 1.35 if blast_radius > 0.0 else 0.22
	quad.size = Vector2(size, size)
	decal.mesh = quad
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/impact_mark.png")
	material.albedo_color = Color(0.15, 0.13, 0.1, 0.9) if blast_radius <= 0.0 else Color(0.22, 0.16, 0.1, 0.95)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	decal.material_override = material
	get_tree().current_scene.add_child(decal)
	decal.global_position = at + normal * 0.03
	var up := Vector3.FORWARD if absf(normal.y) > 0.85 else Vector3.UP
	decal.look_at(at - normal, up)
	if blast_radius > 0.0:
		_flash(at)
	var tween := decal.create_tween()
	tween.tween_interval(3.5 if blast_radius > 0.0 else 6.0)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.8)
	tween.tween_callback(decal.queue_free)


func _flash(at: Vector3) -> void:
	var flash := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(blast_radius * 1.4, blast_radius * 1.4)
	flash.mesh = quad
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/muzzle_flash.png")
	material.albedo_color = Color(1, 0.62, 0.22, 0.9)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flash.material_override = material
	get_tree().current_scene.add_child(flash)
	flash.global_position = at + Vector3(0, 0.4, 0)
	var tween := flash.create_tween()
	tween.tween_property(flash, "scale", Vector3(1.8, 1.8, 1.8), 0.18)
	tween.parallel().tween_property(material, "albedo_color:a", 0.0, 0.18)
	tween.tween_callback(flash.queue_free)
