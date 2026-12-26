shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform sampler2D courtyard : source_color, filter_linear, repeat_disable;
void fragment() {
	vec3 view_color = texture(courtyard, SCREEN_UV).rgb;
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 3.0);
	float frost = smoothstep(0.88,1.0,abs(2.0*UV.y-1.0));
	ALBEDO = mix(view_color, vec3(0.67,0.81,0.94), 0.045 + 0.13*edge + 0.14*frost);
}
