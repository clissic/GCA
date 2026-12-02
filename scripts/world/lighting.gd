extends WorldEnvironment


func _ready() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.34, 0.48, 0.64)
	sky_material.sky_horizon_color = Color(0.74, 0.7, 0.6)
	sky_material.ground_horizon_color = Color(0.42, 0.4, 0.36)
	sky_material.ground_bottom_color = Color(0.16, 0.15, 0.13)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment = env
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.name = "Sun"
		add_child(sun)
	sun.rotation_degrees = Vector3(-52, 28, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 96.0
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_fade_start = 0.82
