shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

instance uniform float fade = 0.0;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec3 color = texture(albedo_tex, UV).rgb * tint.rgb;
	ALBEDO = color;
	ROUGHNESS = 0.94;
	float dither = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	if (dither < fade) {
		discard;
	}
}
