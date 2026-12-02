class_name EngineAudio
extends AudioStreamPlayer3D

func _ready() -> void:
	bus = "Vehicles"
	var stream_asset := load("res://assets/audio/engine.wav")
	if stream_asset is AudioStreamWAV:
		var looped := (stream_asset as AudioStreamWAV).duplicate() as AudioStreamWAV
		looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream = looped
	else:
		stream = stream_asset
	max_distance = 36.0
	unit_size = 8.0
	volume_db = -40.0
	play()


func update_speed(speed: float, max_speed: float) -> void:
	var ratio := clampf(speed / maxf(max_speed, 0.1), 0.0, 1.0)
	pitch_scale = lerpf(0.55, 1.85, ratio)
	volume_db = -36.0 if speed < 0.4 else lerpf(-16.0, -6.0, ratio)
