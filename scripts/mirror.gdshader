shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D reflection : source_color, filter_linear, repeat_disable;
void fragment() {
	ALBEDO = texture(reflection, vec2(1.0 - UV.x, UV.y)).rgb * vec3(0.96, 0.98, 1.0);
}
