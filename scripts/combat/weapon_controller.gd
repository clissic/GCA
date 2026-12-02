class_name WeaponController
extends Node

signal ammo_changed
signal fired

@export var weapons: Array[WeaponResource] = []

var index := 0
var equipped := true
var ammo: Array[int] = []
var cooldown := 0.0
var reload_left := 0.0
var accepting_input := true
var muzzle: Node3D
var muzzle_override: Node3D
var fire_pose := 0.0

var _owner: Node3D
var _bloom := 0.0
var _burst_left := 0
var _burst_gap := 0.0


func _ready() -> void:
	_owner = get_parent() as Node3D
	muzzle = _owner.get_node_or_null("Muzzle") as Node3D
	if weapons.is_empty():
		weapons = [
			load("res://data/weapons/single.tres") as WeaponResource,
			load("res://data/weapons/burst.tres") as WeaponResource,
			load("res://data/weapons/shotgun.tres") as WeaponResource,
			load("res://data/weapons/sniper.tres") as WeaponResource,
			load("res://data/weapons/projectile.tres") as WeaponResource,
		]
	for weapon in weapons:
		ammo.append(weapon.magazine)
	ammo_changed.emit()


func current() -> WeaponResource:
	if not equipped or weapons.is_empty() or index < 0 or index >= weapons.size():
		return null
	return weapons[index]


func ammo_in_mag() -> int:
	if ammo.is_empty():
		return 0
	return ammo[index]


func _process(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	fire_pose = maxf(0.0, fire_pose - delta)
	_bloom = maxf(0.0, _bloom - delta * 8.0)
	if not accepting_input:
		_tick_gun(delta)
		return
	if Input.is_action_just_pressed("weapon_next"):
		cycle()
	for slot in weapons.size():
		var action := "weapon_%d" % (slot + 1)
		if InputMap.has_action(action) and Input.is_action_just_pressed(action):
			if equipped and slot == index:
				holster()
			else:
				select_index(slot)
	_tick_gun(delta)


func cycle() -> void:
	if weapons.is_empty():
		return
	if not equipped:
		equipped = true
		_present()
		ammo_changed.emit()
		return
	if index + 1 >= weapons.size():
		holster()
	elif reload_left <= 0.0:
		select_index(index + 1)


func holster() -> void:
	if not equipped:
		return
	reload_left = 0.0
	_burst_left = 0
	equipped = false
	cooldown = 0.0
	_bloom = 0.0
	ammo_changed.emit()
	_present()


func _tick_gun(delta: float) -> void:
	if not equipped or current() == null:
		return
	if _burst_left > 0:
		_burst_gap -= delta
		if _burst_gap <= 0.0:
			_fire_round()
		return
	if reload_left > 0.0:
		reload_left = maxf(0.0, reload_left - delta)
		if reload_left == 0.0:
			ammo[index] = current().magazine
			ammo_changed.emit()
		return
	if not accepting_input:
		return
	if Input.is_action_just_pressed("reload"):
		_start_reload()
		return
	var weapon := current()
	var shooting := Input.is_action_pressed("fire") if weapon.automatic else Input.is_action_just_pressed("fire")
	if shooting:
		try_fire()


func apply_loadout(slot: int, magazines: PackedInt32Array, holstered: bool) -> void:
	if weapons.is_empty() or ammo.is_empty():
		return
	index = clampi(slot, 0, weapons.size() - 1)
	for i in mini(magazines.size(), ammo.size()):
		ammo[i] = clampi(magazines[i], 0, weapons[i].magazine)
	equipped = not holstered
	reload_left = 0.0
	_burst_left = 0
	cooldown = 0.0
	_bloom = 0.0
	ammo_changed.emit()
	_present()


func select_index(slot: int) -> void:
	if slot < 0 or slot >= weapons.size() or reload_left > 0.0:
		return
	index = slot
	equipped = true
	cooldown = 0.0
	_bloom = 0.0
	_burst_left = 0
	ammo_changed.emit()
	_present()


func try_fire() -> void:
	var weapon := current()
	if weapon == null or reload_left > 0.0 or cooldown > 0.0 or _burst_left > 0:
		return
	if ammo[index] <= 0:
		_start_reload()
		return
	if weapon.burst_count > 1:
		_burst_left = weapon.burst_count
	_fire_round()


func _fire_round() -> void:
	var weapon := current()
	if weapon == null:
		_burst_left = 0
		return
	if ammo[index] <= 0:
		_burst_left = 0
		_start_reload()
		return
	ammo[index] -= 1
	_bloom += weapon.bloom
	if _burst_left > 0:
		_burst_left -= 1
		if _burst_left > 0:
			_burst_gap = weapon.burst_gap
		else:
			cooldown = 1.0 / maxf(weapon.rate, 0.1)
	else:
		cooldown = 1.0 / maxf(weapon.rate, 0.1)
	fire_pose = 0.12
	ammo_changed.emit()
	fired.emit()
	_projectile(weapon)


func _start_reload() -> void:
	var weapon := current()
	if weapon == null or reload_left > 0.0 or ammo[index] == weapon.magazine:
		return
	reload_left = weapon.reload_time


func _muzzle_node() -> Node3D:
	if muzzle_override != null and is_instance_valid(muzzle_override):
		return muzzle_override
	return muzzle


func _muzzle_origin() -> Vector3:
	var node := _muzzle_node()
	if node == null:
		return _owner.global_position + Vector3(0, 1.2, 0)
	return node.global_position


func _aim_direction(origin: Vector3, spread: float) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var direction := -_owner.global_basis.z
	if camera is CameraRig and (camera as CameraRig).uses_mouse_look():
		var focus := camera.global_position + (-camera.global_basis.z) * 80.0
		direction = focus - origin
	else:
		var aim := Aim.point(origin.y, get_viewport())
		direction = aim - origin
		if direction.length_squared() < 0.04:
			direction = -_owner.global_basis.z
		direction.y = 0.0
	if direction.length_squared() < 0.0001:
		direction = -_owner.global_basis.z
	direction = direction.normalized()
	if camera is CameraRig and (camera as CameraRig).is_aiming() and spread > 0.0:
		var tightened := 0.06 if current() != null and current().id == "sniper" else 0.34
		spread *= tightened
	if spread > 0.0:
		var yaw := deg_to_rad(randf_range(-spread, spread))
		direction = direction.rotated(Vector3.UP, yaw)
		if camera is CameraRig and (camera as CameraRig).uses_mouse_look():
			var side := direction.cross(Vector3.UP)
			if side.length_squared() > 0.001:
				direction = direction.rotated(side.normalized(), deg_to_rad(randf_range(-spread, spread)))
				direction = direction.normalized()
	return direction


func _projectile(weapon: WeaponResource) -> void:
	var origin := _muzzle_origin()
	var count := maxi(weapon.pellets, 1)
	for _pellet in count:
		var direction := _aim_direction(origin, weapon.spread_degrees + _bloom)
		var start := origin + direction * 0.15
		var packed := weapon.projectile_scene
		if packed == null:
			packed = load("res://scenes/weapons/projectile.tscn")
		var shot := packed.instantiate() as Projectile
		_owner.get_tree().current_scene.add_child(shot)
		shot.launch(start, direction, weapon.damage, weapon.blast_radius, weapon.projectile_speed, _owner, _exclude(), weapon.gravity, weapon.knockback, weapon.weapon_range)
		if _pellet == 0:
			_muzzle_flash(start, direction)
	EventBus.weapon_fired.emit(origin, _owner)


func _present() -> void:
	if _owner == null:
		return
	var visual := _owner.get_node_or_null("Visual") as Node3D
	if visual == null:
		return
	var motion := visual.get_node_or_null("Actor/Motion") as ActorMotion
	if motion != null:
		motion.armed = equipped
	var gun := visual.find_child("Gun", true, false) as Node3D
	if not equipped:
		if gun != null:
			gun.visible = false
		return
	if gun != null:
		gun.visible = true
	var weapon := current()
	if weapon != null:
		FigureVisual.dress_gun(visual, weapon.id)


func _muzzle_flash(at: Vector3, direction: Vector3) -> void:
	var flash := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.42, 0.42)
	flash.mesh = quad
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/muzzle_flash.png")
	material.albedo_color = Color(1, 0.92, 0.7)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flash.material_override = material
	_owner.get_tree().current_scene.add_child(flash)
	flash.global_position = at + direction * 0.12
	var tween := flash.create_tween()
	tween.tween_property(flash, "scale", Vector3(0.2, 0.2, 0.2), 0.05)
	tween.tween_callback(flash.queue_free)


func _exclude() -> Array[RID]:
	var result: Array[RID] = []
	if _owner is CollisionObject3D:
		result.append((_owner as CollisionObject3D).get_rid())
	if _owner.get_parent() is CollisionObject3D:
		result.append((_owner.get_parent() as CollisionObject3D).get_rid())
	return result


