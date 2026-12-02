class_name FigureVisual
extends RefCounted

static var _cache: Dictionary = {}
static var _deal := 0

const SHIRT := Rect2(0.04, 0.08, 0.42, 0.38)
const PANTS := Rect2(0.54, 0.06, 0.42, 0.84)
const SKIN := Rect2(0.0, 0.0, 1.0, 1.0)
const SKIN_SIDE := Rect2(0.0, 0.0, 0.16, 0.16)


static func styles() -> PackedStringArray:
	return PackedStringArray(["casual", "worker", "coat"])


static func next_style() -> String:
	var list := styles()
	var style := list[_deal % list.size()]
	_deal += 1
	return style


static func shirt_color(style: String) -> Color:
	match style:
		"worker":
			return Color(0.92, 0.55, 0.12)
		"coat":
			return Color(0.16, 0.17, 0.2)
		_:
			return [Color(0.86, 0.22, 0.2), Color(0.2, 0.38, 0.72), Color(0.92, 0.9, 0.86), Color(0.2, 0.55, 0.34)][_deal % 4]


static func attach_player(visual: Node3D) -> void:
	_clear(visual)
	_spawn_actor(visual, "character-medium", "criminal-masculine", true)
	var arm := Node3D.new()
	arm.name = "Arm"
	visual.add_child(arm)
	dress_gun(visual, "single")


static func attach_npc(visual: Node3D, style: String) -> void:
	_clear(visual)
	var model := "character-medium"
	var skin := "skater-masculine"
	if style == "worker":
		model = "character-large"
		skin = "skater-masculine"
	elif style == "coat":
		model = "character-feminine"
		skin = "skater-feminine"
	elif _deal % 2 == 0:
		model = "character-feminine"
		skin = "cyborg-feminine"
	_spawn_actor(visual, model, skin, false)


static func play_death(visual: Node3D) -> bool:
	var motion := visual.get_node_or_null("Actor/Motion") as ActorMotion
	if motion == null:
		return false
	motion.play_death()
	return true


static func revive(visual: Node3D) -> void:
	if visual == null:
		return
	var motion := visual.get_node_or_null("Actor/Motion") as ActorMotion
	if motion == null:
		return
	motion.revive()


static func hold_gun(visual: Node3D, viewmodel: bool) -> void:
	var motion := visual.get_node_or_null("Actor/Motion") as ActorMotion
	if motion != null and motion.dead:
		return
	var gun := visual.find_child("Gun", true, false) as Node3D
	if gun == null:
		return
	if viewmodel:
		var arm := visual.get_node_or_null("Arm") as Node3D
		if arm == null:
			return
		if gun.get_parent() != arm:
			gun.reparent(arm)
		gun.scale = Vector3.ONE
		gun.position = Vector3(0.05, -0.08, -0.16)
		gun.rotation = Vector3.ZERO
		_apply_reload(gun, visual)
		return
	var grip := visual.find_child("HandGrip", true, false) as Node3D
	if grip == null:
		return
	if gun.get_parent() != grip:
		gun.reparent(grip)
	var fit := Vector3.ONE
	var actor := visual.get_node_or_null("Actor") as Node3D
	if actor != null and actor.scale.x > 0.01:
		fit = Vector3.ONE / actor.scale.x
	gun.scale = fit
	gun.position = Vector3(0.0, 0.02, 0.0)
	var forward := -visual.global_basis.z
	if motion != null:
		forward = forward.rotated(visual.global_basis.x, -(motion.pitch + motion.kick))
	var up := visual.global_basis.y
	if absf(forward.normalized().dot(up.normalized())) < 0.98:
		gun.look_at(gun.global_position + forward, up)
		gun.position = Vector3(0.0, 0.02, 0.0)
		gun.scale = fit
	_apply_reload(gun, visual)


static func _apply_reload(gun: Node3D, visual: Node3D) -> void:
	var pawn := visual.get_parent() as OnFootPawn
	if pawn == null or pawn.weapon == null or pawn.weapon.current() == null:
		return
	var weapon := pawn.weapon.current()
	if pawn.weapon.reload_left <= 0.0 or weapon.reload_time <= 0.0:
		return
	var amount := clampf(1.0 - pawn.weapon.reload_left / weapon.reload_time, 0.0, 1.0)
	var wave := sin(amount * PI)
	match weapon.id:
		"burst":
			gun.rotate_object_local(Vector3.RIGHT, wave * 0.62)
			gun.position.y -= wave * 0.07
			if amount > 0.78:
				gun.rotate_object_local(Vector3.RIGHT, -sin((amount - 0.78) / 0.22 * PI) * 0.28)
		"shotgun":
			gun.rotate_object_local(Vector3.RIGHT, 0.18)
			gun.position.z += sin(amount * TAU * 2.0) * 0.07
		"sniper":
			var bolt := 0.0
			if amount < 0.42:
				bolt = amount / 0.42
			elif amount < 0.58:
				bolt = 1.0
			else:
				bolt = 1.0 - (amount - 0.58) / 0.42
			gun.position.z += bolt * 0.07
			gun.rotate_object_local(Vector3.UP, bolt * 0.22)
		"projectile":
			gun.rotate_object_local(Vector3.RIGHT, -wave * 0.55)
			gun.position.z += wave * 0.14
		_:
			gun.rotate_object_local(Vector3.FORWARD, wave * 0.75)
			gun.rotate_object_local(Vector3.RIGHT, wave * 0.32)
			if amount > 0.7 and amount < 0.92:
				gun.position.z += sin((amount - 0.7) / 0.22 * PI) * 0.055


static func pose(visual: Node3D, phase: float, gait: float, gun_kick: float) -> void:
	var motion := visual.get_node_or_null("Actor/Motion") as ActorMotion
	if motion != null:
		_drive_actor(visual, motion, gun_kick)
		return
	var stride := gait * 0.95
	var moving := gait > 0.08
	_leg_pose(visual, "LegL", "ShinL", phase, stride)
	_leg_pose(visual, "LegR", "ShinR", phase + PI, stride)
	_arm_pose(visual, "ArmL", "ForeL", phase + PI, stride)
	_arm_pose(visual, "ArmR", "ForeR", phase, stride)
	var gun := visual.get_node_or_null("Arm") as Node3D
	if gun != null:
		gun.rotation.x = -0.08 - gun_kick * 0.55 + sin(phase) * stride * 0.05
	var lean := gait * 0.16
	visual.rotation.x = -lean
	visual.rotation.z = sin(phase) * (0.045 if moving else 0.012)
	visual.position.y = absf(sin(phase * 2.0)) * gait * 0.05 if moving else sin(phase) * 0.01
	var head := visual.get_node_or_null("Head") as Node3D
	if head != null:
		head.rotation.x = lean * 0.55


static func _limb(visual: Node3D, part_name: String, side: float) -> void:
	var thigh := _part(visual, part_name, Vector3(side, 0.9, 0), _thigh())
	var shin_name := "ShinL" if side < 0.0 else "ShinR"
	_part(thigh, shin_name, Vector3(0, -0.4, 0), _shin())


static func _leg_pose(visual: Node3D, thigh_name: String, shin_name: String, phase: float, stride: float) -> void:
	var thigh := visual.get_node_or_null(thigh_name) as Node3D
	if thigh == null:
		return
	var swing := sin(phase) * stride
	thigh.rotation.x = swing
	var shin := thigh.get_node_or_null(shin_name) as Node3D
	if shin != null:
		shin.rotation.x = maxf(-sin(phase), 0.0) * stride * 1.25


static func _arm_pose(visual: Node3D, arm_name: String, fore_name: String, phase: float, stride: float) -> void:
	var arm := visual.get_node_or_null(arm_name) as Node3D
	if arm == null:
		return
	arm.rotation.x = sin(phase) * stride * 0.62
	var fore := arm.get_node_or_null(fore_name) as Node3D
	if fore != null:
		fore.rotation.x = maxf(sin(phase), 0.0) * 0.45


static func _clear(visual: Node3D) -> void:
	for child in visual.get_children():
		child.free()


static func _spawn_actor(visual: Node3D, model_name: String, skin_name: String, armed: bool) -> void:
	var packed := load("res://assets/models/kenney/characters/%s.glb" % model_name) as PackedScene
	if packed == null:
		return
	var actor := packed.instantiate()
	actor.name = "Actor"
	var mesh := actor.find_child("*", true, false) as MeshInstance3D
	var height := 3.76
	if mesh != null and mesh.mesh != null:
		height = mesh.mesh.get_aabb().size.y
	var fit := 1.78 / maxf(height, 0.01)
	actor.scale = Vector3(fit, fit, fit)
	actor.rotation.y = PI
	visual.add_child(actor)
	_apply_skin(actor, skin_name)
	var skeleton := actor.find_child("Skeleton3D", true, false) as Skeleton3D
	var player := AnimationPlayer.new()
	player.name = "Clips"
	actor.add_child(player)
	var clips := _clip_library().duplicate() as AnimationLibrary
	player.add_animation_library("", clips)
	var motion := ActorMotion.new()
	motion.name = "Motion"
	motion.armed = armed
	motion.setup(player)
	actor.add_child(motion)
	if skeleton != null:
		var modifier := SkeletonModifier3D.new()
		modifier.set_script(load("res://scripts/characters/aim_modifier.gd"))
		modifier.name = "Aim"
		skeleton.add_child(modifier)
		var grip := BoneAttachment3D.new()
		grip.name = "HandGrip"
		grip.bone_name = "RightHand"
		skeleton.add_child(grip)
	motion.drive(0.0, false, 0.0, 0.0, 0.0)


static func _clip_library() -> AnimationLibrary:
	if _cache.has("kenney_clips"):
		return _cache["kenney_clips"]
	var library := AnimationLibrary.new()
	for clip_name in PackedStringArray(["Idle", "Walk", "Run", "Death"]):
		var file_name := clip_name.to_lower()
		var packed := load("res://assets/models/kenney/animations/%s.glb" % file_name) as PackedScene
		if packed == null:
			continue
		var sample := packed.instantiate()
		var source := sample.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if source != null and source.has_animation(clip_name):
			var anim := source.get_animation(clip_name).duplicate() as Animation
			anim.loop_mode = Animation.LOOP_NONE if clip_name == "Death" else Animation.LOOP_LINEAR
			library.add_animation(clip_name, anim)
		sample.free()
	_cache["kenney_clips"] = library
	return library


static func _apply_skin(actor: Node, skin_name: String) -> void:
	var texture := load("res://assets/models/kenney/skins/%s.png" % skin_name) as Texture2D
	if texture == null:
		return
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		var source := mesh_node.get_active_material(0)
		if not (source is StandardMaterial3D):
			continue
		var material := source.duplicate() as StandardMaterial3D
		material.albedo_texture = texture
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mesh_node.set_surface_override_material(0, material)


static func _drive_actor(visual: Node3D, motion: ActorMotion, gun_kick: float) -> void:
	var speed := 0.0
	var reverse := false
	var heading := 0.0
	var aim := 0.0
	var body := visual.get_parent() as CharacterBody3D
	if body != null:
		var ahead := body.velocity.dot(-body.global_basis.z)
		var lateral := body.velocity.dot(body.global_basis.x)
		var planar := Vector2(lateral, ahead)
		speed = planar.length()
		if speed > 0.25:
			var angle := atan2(lateral, ahead)
			if absf(angle) > deg_to_rad(120.0):
				reverse = true
			else:
				heading = angle
	var camera := visual.get_viewport().get_camera_3d()
	if camera is CameraRig:
		var rig := camera as CameraRig
		if rig.preset == 1 and rig.uses_mouse_look():
			aim = rig.look_pitch()
	motion.drive(speed, reverse, heading, aim, gun_kick)


static func dress_gun(visual: Node3D, id: String) -> void:
	var arm := visual.get_node_or_null("Arm") as Node3D
	if arm == null:
		return
	var gun := visual.find_child("Gun", true, false) as MeshInstance3D
	if gun == null:
		gun = MeshInstance3D.new()
		gun.name = "Gun"
		arm.add_child(gun)
	gun.position = Vector3(0.0, -0.02, -0.38)
	var mounted := _mount_blaster(gun, id)
	if not mounted:
		gun.mesh = _gun_mesh(id)
	var pawn := visual.get_parent()
	if pawn == null:
		return
	var muzzle := pawn.get_node_or_null("Muzzle") as Node3D
	if muzzle == null:
		muzzle = gun.get_node_or_null("Muzzle") as Node3D
	if muzzle == null:
		return
	if muzzle.get_parent() != gun:
		muzzle.reparent(gun)
	muzzle.position = Vector3(0.0, 0.0, _gun_tip(id) if not mounted else _blaster_tip(gun))


static func _mount_blaster(gun: MeshInstance3D, id: String) -> bool:
	var previous := gun.get_node_or_null("Model")
	if previous != null:
		previous.free()
	var letter := _blaster_letter(id)
	if letter == "":
		return false
	var packed := load("res://assets/models/kenney/weapons/blaster-%s.glb" % letter) as PackedScene
	if packed == null:
		return false
	var model := packed.instantiate() as Node3D
	model.name = "Model"
	gun.add_child(model)
	gun.mesh = null
	var box := _model_bounds(model, Transform3D.IDENTITY)
	if box.size == Vector3.ZERO:
		return true
	var center_x := box.position.x + box.size.x * 0.5
	model.position = Vector3(-center_x, -(box.position.y + box.size.y * 0.32), -(box.position.z + box.size.z) + 0.03)
	return true


static func _blaster_letter(id: String) -> String:
	match id:
		"single":
			return "c"
		"burst":
			return "d"
		"projectile":
			return "a"
		"shotgun":
			return "o"
		"sniper":
			return "f"
		_:
			return ""


static func _blaster_tip(gun: Node3D) -> float:
	var model := gun.get_node_or_null("Model") as Node3D
	if model == null:
		return -0.3
	var box := _model_bounds(model, model.transform)
	return box.position.z


static func _model_bounds(node: Node, to_parent: Transform3D) -> AABB:
	var box := AABB()
	var has := false
	if node is MeshInstance3D:
		var mesh := (node as MeshInstance3D).mesh
		if mesh != null:
			box = to_parent * mesh.get_aabb()
			has = true
	for child in node.get_children():
		if not (child is Node3D):
			continue
		var child_box := _model_bounds(child, to_parent * (child as Node3D).transform)
		if child_box.size == Vector3.ZERO:
			continue
		if not has:
			box = child_box
			has = true
		else:
			box = box.merge(child_box)
	return box


static func _gun_tip(id: String) -> float:
	match id:
		"burst":
			return -0.62
		"projectile":
			return -0.78
		_:
			return -0.3


static func _gun_mesh(id: String) -> ArrayMesh:
	var key := "gun_%s" % id
	if _cache.has(key):
		return _cache[key]
	var mesh := ArrayMesh.new()
	match id:
		"burst":
			_machine_gun(mesh)
		"projectile":
			_bazooka(mesh)
		_:
			_pistol(mesh)
	_cache[key] = mesh
	return mesh


static func _pistol(mesh: ArrayMesh) -> void:
	var metal := _tool(_tinted_metal(Color(0.72, 0.74, 0.78)))
	var grip := _tool(_grip_material())
	var uv := Rect2(0, 0, 1, 1)
	_add_box(grip, -0.016, -0.12, -0.01, 0.016, -0.01, 0.042, uv)
	_add_box(grip, -0.015, -0.05, -0.02, 0.015, -0.02, 0.012, uv)
	_add_box(metal, -0.018, -0.02, -0.15, 0.018, 0.012, 0.03, uv)
	_add_box(metal, -0.017, 0.008, -0.17, 0.017, 0.04, 0.048, uv)
	_add_box(metal, -0.008, -0.004, -0.3, 0.008, 0.014, -0.12, uv)
	_add_box(metal, -0.016, -0.046, -0.05, 0.016, -0.036, 0.02, uv)
	_add_box(metal, -0.016, -0.046, -0.05, -0.012, -0.012, -0.038, uv)
	_add_box(metal, 0.012, -0.046, -0.05, 0.016, -0.012, -0.038, uv)
	_add_box(metal, -0.004, 0.038, -0.16, 0.004, 0.052, -0.135, uv)
	_add_box(metal, -0.014, 0.038, 0.02, 0.014, 0.052, 0.042, uv)
	_add_box(metal, -0.006, 0.02, 0.038, 0.006, 0.05, 0.055, uv)
	metal.commit(mesh)
	grip.commit(mesh)


static func _machine_gun(mesh: ArrayMesh) -> void:
	var metal := _tool(_tinted_metal(Color(0.2, 0.22, 0.2)))
	var grip := _tool(_grip_material())
	var uv := Rect2(0, 0, 1, 1)
	_add_box(metal, -0.03, -0.032, -0.24, 0.03, 0.032, 0.08, uv)
	_add_box(grip, -0.016, -0.016, 0.05, 0.016, 0.02, 0.3, uv)
	_add_box(grip, -0.016, -0.13, -0.02, 0.016, -0.02, 0.03, uv)
	_add_box(metal, -0.016, -0.16, -0.12, 0.016, -0.02, -0.02, uv)
	_add_box(metal, -0.012, -0.012, -0.58, 0.012, 0.012, -0.18, uv)
	_add_box(metal, -0.022, -0.022, -0.34, 0.022, 0.022, -0.28, uv)
	_add_box(metal, -0.022, -0.022, -0.46, 0.022, 0.022, -0.4, uv)
	_add_box(metal, -0.018, -0.018, -0.62, 0.018, 0.018, -0.54, uv)
	_add_box(metal, -0.008, 0.028, -0.18, 0.008, 0.05, 0.02, uv)
	_add_box(metal, -0.004, 0.012, -0.54, 0.004, 0.042, -0.5, uv)
	metal.commit(mesh)
	grip.commit(mesh)


static func _bazooka(mesh: ArrayMesh) -> void:
	var metal := _tool(_tinted_metal(Color(0.34, 0.4, 0.26)))
	var grip := _tool(_grip_material())
	var uv := Rect2(0, 0, 1, 1)
	_add_box(metal, -0.055, -0.055, -0.7, 0.055, 0.055, 0.2, uv)
	_add_box(metal, -0.074, -0.074, -0.78, 0.074, 0.074, -0.66, uv)
	_add_box(metal, -0.082, -0.082, 0.12, 0.082, 0.082, 0.28, uv)
	_add_box(metal, -0.04, -0.04, 0.26, 0.04, 0.04, 0.36, uv)
	_add_box(metal, -0.012, 0.05, -0.2, 0.012, 0.13, -0.06, uv)
	_add_box(grip, -0.018, -0.17, -0.08, 0.018, -0.05, 0.0, uv)
	_add_box(grip, -0.045, -0.02, 0.14, 0.045, 0.07, 0.26, uv)
	metal.commit(mesh)
	grip.commit(mesh)


static func _tinted_metal(color: Color) -> StandardMaterial3D:
	var material := _metal_material().duplicate() as StandardMaterial3D
	material.albedo_color = color
	return material


static func paint_shirt(visual: Node3D, color: Color) -> void:
	_tint_named(visual, "Body", 0, color)
	_tint_named(visual, "ArmL", 0, color)
	_tint_named(visual, "ArmR", 0, color)
	_tint_named(visual, "Arm", 0, color)
	_tint_path(visual, "ArmL/ForeL", 0, color)
	_tint_path(visual, "ArmR/ForeR", 0, color)


static func _part(visual: Node3D, part_name: String, at: Vector3, mesh: ArrayMesh) -> MeshInstance3D:
	var node := visual.get_node_or_null(part_name) as MeshInstance3D
	if node == null:
		node = MeshInstance3D.new()
		node.name = part_name
		visual.add_child(node)
	node.position = at
	node.mesh = mesh
	return node


static func _torso(style: String) -> ArrayMesh:
	var key := "torso_%s" % style
	if _cache.has(key):
		return _cache[key]
	var shirt := _tool(_cloth_material(Color(0.15, 0.28, 0.55) if style == "player" else Color.WHITE))
	var skin := _tool(_skin_material())
	var hem := 0.7 if style == "coat" else 0.78
	var shoulder := 0.3 if style == "worker" else 0.26
	var chest := 0.15 if style == "worker" else 0.13
	_add_box(shirt, -0.17, 0.7, -0.12, 0.17, 0.86, 0.12, SHIRT)
	_add_box(shirt, -0.13, hem, -0.1, 0.13, 0.96, 0.1, SHIRT)
	_add_box(shirt, -0.2, 0.98, -chest, 0.2, 1.28, chest, SHIRT)
	_add_box(shirt, -shoulder, 1.16, -0.13, shoulder, 1.36, 0.13, SHIRT)
	if style == "worker":
		_add_box(shirt, -0.22, 0.98, -0.16, 0.22, 1.24, -0.12, SHIRT)
	if style == "coat":
		_add_box(shirt, -0.18, 0.62, -0.13, 0.18, 0.84, 0.12, SHIRT)
	_add_box(skin, -0.06, 1.3, -0.06, 0.06, 1.48, 0.06, SKIN_SIDE)
	var mesh := ArrayMesh.new()
	shirt.commit(mesh)
	skin.commit(mesh)
	_cache[key] = mesh
	return mesh


static func _head(cap: bool) -> ArrayMesh:
	var key := "head_cap" if cap else "head"
	if _cache.has(key):
		return _cache[key]
	var skin := _tool(_skin_material())
	var hair := _tool(_hair_material())
	_add_box(skin, -0.1, 0.02, -0.11, 0.1, 0.22, 0.1, SKIN)
	_face_front(skin, -0.09, 0.04, -0.112, 0.09, 0.2)
	_add_box(skin, -0.035, 0.08, -0.15, 0.035, 0.13, -0.1, SKIN_SIDE)
	_add_box(skin, -0.12, 0.08, -0.02, -0.1, 0.16, 0.05, SKIN_SIDE)
	_add_box(skin, 0.1, 0.08, -0.02, 0.12, 0.16, 0.05, SKIN_SIDE)
	_add_box(hair, -0.11, 0.14, -0.08, 0.11, 0.26, 0.12, SKIN_SIDE)
	_add_box(hair, -0.1, 0.08, 0.08, 0.1, 0.24, 0.13, SKIN_SIDE)
	if cap:
		_add_box(hair, -0.12, 0.16, -0.12, 0.12, 0.22, 0.13, SKIN_SIDE)
		_add_box(hair, -0.12, 0.16, -0.14, 0.12, 0.2, -0.08, SKIN_SIDE)
	var mesh := ArrayMesh.new()
	skin.commit(mesh)
	hair.commit(mesh)
	_cache[key] = mesh
	return mesh


static func _face_front(skin: SurfaceTool, x0: float, y0: float, z: float, x1: float, y1: float) -> void:
	_face(
		skin,
		Vector3(x0, y0, z),
		Vector3(x1, y0, z),
		Vector3(x1, y1, z),
		Vector3(x0, y1, z),
		Vector2(0.2, 0.08),
		Vector2(0.8, 0.08),
		Vector2(0.8, 0.92),
		Vector2(0.2, 0.92),
		Vector3(0, 0, -1)
	)


static func _gun_arm() -> ArrayMesh:
	if _cache.has("gun_arm"):
		return _cache["gun_arm"]
	var cloth := _tool(_cloth_material(Color(0.15, 0.28, 0.55)))
	var skin := _tool(_skin_material())
	_add_box(cloth, -0.055, -0.05, -0.24, 0.055, 0.05, 0.02, SHIRT)
	_add_box(cloth, -0.045, -0.045, -0.42, 0.045, 0.04, -0.2, SHIRT)
	_add_box(skin, -0.04, -0.04, -0.5, 0.04, 0.035, -0.38, SKIN_SIDE)
	var mesh := ArrayMesh.new()
	cloth.commit(mesh)
	skin.commit(mesh)
	_cache["gun_arm"] = mesh
	return mesh


static func _thigh() -> ArrayMesh:
	if _cache.has("thigh"):
		return _cache["thigh"]
	var pants := _tool(_pants_material())
	_add_box(pants, -0.075, -0.4, -0.075, 0.075, 0.02, 0.075, PANTS)
	var mesh := ArrayMesh.new()
	pants.commit(mesh)
	_cache["thigh"] = mesh
	return mesh


static func _shin() -> ArrayMesh:
	if _cache.has("shin"):
		return _cache["shin"]
	var pants := _tool(_pants_material())
	var shoe := _tool(_shoe_material())
	_add_box(pants, -0.055, -0.4, -0.055, 0.055, 0.02, 0.055, PANTS)
	_add_box(shoe, -0.065, -0.48, -0.16, 0.065, -0.36, 0.07, PANTS)
	var mesh := ArrayMesh.new()
	pants.commit(mesh)
	shoe.commit(mesh)
	_cache["shin"] = mesh
	return mesh


static func _upper_arm(sleeved: bool) -> ArrayMesh:
	var key := "upper_sleeve" if sleeved else "upper_skin"
	if _cache.has(key):
		return _cache[key]
	var cloth := _tool(_cloth_material(Color.WHITE if sleeved else Color(0.15, 0.28, 0.55)))
	_add_box(cloth, -0.055, -0.28, -0.055, 0.055, 0.02, 0.055, SHIRT)
	var mesh := ArrayMesh.new()
	cloth.commit(mesh)
	_cache[key] = mesh
	return mesh


static func _forearm(sleeved: bool) -> ArrayMesh:
	var key := "fore_sleeve" if sleeved else "fore_skin"
	if _cache.has(key):
		return _cache[key]
	var cloth := _tool(_cloth_material(Color.WHITE if sleeved else Color(0.15, 0.28, 0.55)))
	var skin := _tool(_skin_material())
	if sleeved:
		_add_box(cloth, -0.045, -0.22, -0.045, 0.045, 0.02, 0.045, SHIRT)
	_add_box(skin, -0.04, -0.32, -0.04, 0.04, -0.18, 0.045, SKIN_SIDE)
	var mesh := ArrayMesh.new()
	if sleeved:
		cloth.commit(mesh)
	skin.commit(mesh)
	_cache[key] = mesh
	return mesh


static func _tint_path(visual: Node3D, path: String, surface: int, color: Color) -> void:
	var node := visual.get_node_or_null(path) as MeshInstance3D
	_tint_mesh(node, surface, color)


static func _tint_named(visual: Node3D, part_name: String, surface: int, color: Color) -> void:
	var node := visual.get_node_or_null(part_name) as MeshInstance3D
	_tint_mesh(node, surface, color)


static func _tint_mesh(node: MeshInstance3D, surface: int, color: Color) -> void:
	if node == null or node.mesh == null or surface >= node.mesh.get_surface_count():
		return
	var source := node.mesh.surface_get_material(surface)
	if source == null:
		return
	var material := source.duplicate()
	if material is StandardMaterial3D:
		(material as StandardMaterial3D).albedo_color = color
	node.set_surface_override_material(surface, material)


static func _hair_color() -> Color:
	return [Color(0.12, 0.08, 0.06), Color(0.28, 0.16, 0.08), Color(0.05, 0.05, 0.06), Color(0.55, 0.42, 0.22)][_deal % 4]


static func _add_box(tool: SurfaceTool, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, region: Rect2) -> void:
	var a := Vector3(x0, y0, z1)
	var b := Vector3(x1, y0, z1)
	var c := Vector3(x1, y1, z1)
	var d := Vector3(x0, y1, z1)
	var e := Vector3(x0, y0, z0)
	var f := Vector3(x1, y0, z0)
	var g := Vector3(x1, y1, z0)
	var h := Vector3(x0, y1, z0)
	_face(tool, e, h, g, f, _uv(region, 0, 1), _uv(region, 0, 0), _uv(region, 1, 0), _uv(region, 1, 1), Vector3(0, 0, -1))
	_face(tool, b, c, d, a, _uv(region, 0, 1), _uv(region, 0, 0), _uv(region, 1, 0), _uv(region, 1, 1), Vector3(0, 0, 1))
	_face(tool, h, d, c, g, _uv(region, 0, 0), _uv(region, 0, 1), _uv(region, 1, 1), _uv(region, 1, 0), Vector3.UP)
	_face(tool, e, f, b, a, _uv(region, 0, 1), _uv(region, 1, 1), _uv(region, 1, 0), _uv(region, 0, 0), Vector3.DOWN)
	_face(tool, f, g, c, b, _uv(region, 0, 1), _uv(region, 0, 0), _uv(region, 1, 0), _uv(region, 1, 1), Vector3.RIGHT)
	_face(tool, a, d, h, e, _uv(region, 0, 1), _uv(region, 0, 0), _uv(region, 1, 0), _uv(region, 1, 1), Vector3.LEFT)


static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, hint: Vector3) -> void:
	var normal := (b - a).cross(c - a)
	if normal.dot(hint) < 0.0:
		_quad(tool, a, d, c, b, ua, ud, uc, ub)
	else:
		_quad(tool, a, b, c, d, ua, ub, uc, ud)


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 0.000001:
		normal = Vector3.UP
	else:
		normal = normal.normalized()
	_vert(tool, a, ua, normal)
	_vert(tool, b, ub, normal)
	_vert(tool, c, uc, normal)
	_vert(tool, a, ua, normal)
	_vert(tool, c, uc, normal)
	_vert(tool, d, ud, normal)


static func _vert(tool: SurfaceTool, point: Vector3, uv: Vector2, normal: Vector3) -> void:
	tool.set_normal(normal)
	tool.set_uv(uv)
	tool.add_vertex(point)


static func _uv(region: Rect2, u: float, v: float) -> Vector2:
	return Vector2(region.position.x + region.size.x * u, region.position.y + region.size.y * v)


static func _tool(material: Material) -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	return tool


static func _cloth_material(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/figure_cloth.png")
	material.albedo_color = tint
	material.roughness = 0.78
	return material


static func _pants_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/figure_cloth.png")
	material.albedo_color = Color.WHITE
	material.roughness = 0.86
	return material


static func _skin_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/figure_skin.png")
	material.roughness = 0.62
	return material


static func _hair_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/figure_hair.png")
	material.roughness = 0.7
	return material


static func _shoe_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/figure_shoe.png")
	material.roughness = 0.55
	return material


static func _metal_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/gun_metal.png")
	material.albedo_color = Color(0.82, 0.84, 0.88)
	material.metallic = 0.72
	material.roughness = 0.36
	return material


static func _grip_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/gun_grip.png")
	material.albedo_color = Color(0.55, 0.42, 0.28)
	material.roughness = 0.86
	return material


static func _gun_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.18, 0.19, 0.2)
	material.metallic = 0.55
	material.roughness = 0.38
	return material
