shader_type canvas_item;

void fragment() {
	vec4 color = texture(TEXTURE, UV);
	color.rgb = floor(color.rgb * 5.0 + 0.15) / 5.0;
	COLOR = color;
}
