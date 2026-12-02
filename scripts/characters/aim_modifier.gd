extends SkeletonModifier3D

static var _aim_ready := false
static var _aim_arm := Quaternion.IDENTITY
static var _aim_fore := Quaternion.IDENTITY
static var _aim_hand := Quaternion.IDENTITY


func _ready() -> void:
	if _aim_ready:
		return
	var packed := load("res://assets/models/kenney/animations/shoot.glb") as PackedScene
	if packed == null:
		return
	var sample := packed.instantiate()
	add_child(sample)
	var player := sample.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var source := sample.find_child("Skeleton3D", true, false) as Skeleton3D
	if player != null and source != null:
		player.play("Shoot")
		player.seek(0.45, true)
		_aim_arm = source.get_bone_pose_rotation(source.find_bone("RightArm"))
		_aim_fore = source.get_bone_pose_rotation(source.find_bone("RightForeArm"))
		_aim_hand = source.get_bone_pose_rotation(source.find_bone("RightHand"))
		_aim_ready = true
	sample.free()


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var motion := _motion()
	if motion == null or motion.dead:
		return
	_add_yaw(skeleton, "Hips", motion.heading)
	_add_yaw(skeleton, "Spine", -motion.heading * 0.65)
	_add_yaw(skeleton, "Chest", -motion.heading * 0.35)
	if not motion.armed or not _aim_ready:
		return
	var arm := skeleton.find_bone("RightArm")
	var fore := skeleton.find_bone("RightForeArm")
	var hand := skeleton.find_bone("RightHand")
	if arm < 0 or fore < 0 or hand < 0:
		return
	var dip := 0.0
	var pawn := _pawn()
	if pawn != null and pawn.weapon != null and pawn.weapon.current() != null and pawn.weapon.reload_left > 0.0:
		var weapon := pawn.weapon.current()
		var amount := clampf(1.0 - pawn.weapon.reload_left / maxf(weapon.reload_time, 0.01), 0.0, 1.0)
		dip = sin(amount * PI) * (0.45 if weapon.id == "projectile" else 0.85)
	var lifted := Quaternion(Vector3.RIGHT, motion.pitch - dip + motion.kick * 0.45)
	skeleton.set_bone_pose_rotation(arm, lifted * _aim_arm)
	skeleton.set_bone_pose_rotation(fore, _aim_fore)
	skeleton.set_bone_pose_rotation(hand, _aim_hand)


func _pawn() -> OnFootPawn:
	var actor := get_parent()
	while actor != null and actor.name != "Actor":
		actor = actor.get_parent()
	if actor == null or actor.get_parent() == null:
		return null
	return actor.get_parent().get_parent() as OnFootPawn


func _motion() -> ActorMotion:
	var actor := get_parent()
	while actor != null and actor.name != "Actor":
		actor = actor.get_parent()
	if actor == null:
		return null
	return actor.get_node_or_null("Motion")


func _add_yaw(skeleton: Skeleton3D, bone_name: String, angle: float) -> void:
	if absf(angle) < 0.02:
		return
	var index := skeleton.find_bone(bone_name)
	if index < 0:
		return
	var pose := skeleton.get_bone_pose_rotation(index)
	skeleton.set_bone_pose_rotation(index, Quaternion(Vector3.UP, angle) * pose)
