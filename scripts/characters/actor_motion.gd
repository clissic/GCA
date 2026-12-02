class_name ActorMotion
extends Node

var heading := 0.0
var pitch := 0.0
var kick := 0.0
var armed := false
var dead := false

var _player: AnimationPlayer
var _clip := ""


func setup(player: AnimationPlayer) -> void:
	_player = player


func drive(speed: float, reverse: bool, face_yaw: float, aim_pitch: float, gun_kick: float) -> void:
	heading = face_yaw
	pitch = aim_pitch
	kick = gun_kick
	if dead or _player == null:
		return
	var clip := "Idle"
	var scale := 1.0
	if speed > 0.25:
		if reverse:
			clip = "Walk"
			scale = -clampf(speed / 1.55, 0.7, 2.2)
		elif speed >= 3.0:
			clip = "Run"
			scale = clampf(speed / 3.6, 0.8, 2.1)
		else:
			clip = "Walk"
			scale = clampf(speed / 1.55, 0.7, 2.4)
	if clip != _clip:
		_player.play(clip, 0.16)
		_clip = clip
	_player.speed_scale = scale


func play_death() -> void:
	if dead or _player == null:
		return
	dead = true
	heading = 0.0
	_clip = "Death"
	_player.speed_scale = 1.0
	_player.play("Death", 0.08)


func revive() -> void:
	dead = false
	_clip = ""
	if _player == null:
		return
	_player.speed_scale = 1.0
	_player.play("Idle", 0.12)
	_clip = "Idle"
