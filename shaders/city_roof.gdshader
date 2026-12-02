shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

varying vec3 world_pos;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec3 focus = vec3(0.0);
uniform float fade_on = 1.0;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 color = texture(albedo_tex, UV).rgb * tint.rgb;
	ALBEDO = color;
	ROUGHNESS = 0.94;
	vec2 aim = focus.xz - CAMERA_POSITION_WORLD.xz;
	float span = dot(aim, aim);
	float along = 0.0;
	if (span > 0.01) {
		along = clamp(dot(world_pos.xz - CAMERA_POSITION_WORLD.xz, aim) / span, 0.0, 1.0);
	}
	vec2 closest = CAMERA_POSITION_WORLD.xz + aim * along;
	float dist = distance(world_pos.xz, closest);
	float ray_y = mix(CAMERA_POSITION_WORLD.y, focus.y + 1.2, along);
	bool block = fade_on >= 0.5 && span > 0.01 && along > 0.62 && along < 0.94 && world_pos.y >= ray_y && dist < 3.6;
	if (block) {
		float amount = smoothstep(3.6, 1.4, dist);
		float dither = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
		if (dither < amount) {
			discard;
		}
	}
}
