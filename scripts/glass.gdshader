shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec4 tint : source_color = vec4(0.27, 0.38, 0.51, 0.32);
uniform float shine = 1.0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL) * (FRONT_FACING ? 1.0 : -1.0);
	float fresnel = pow(1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0), 3.0);
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
	// Fake surroundings: dark ground, bright horizon, blue sky.
	vec3 env = mix(vec3(0.05, 0.07, 0.11), vec3(0.55, 0.68, 0.9), smoothstep(-0.15, 0.12, r.y));
	env = mix(env, vec3(0.12, 0.22, 0.45), smoothstep(0.12, 0.75, r.y));
	// Diagonal glints which slide over the pane as the car or the camera moves.
	float band = (world.x + world.z) * 1.7 + world.y * 2.4 + r.x * 3.0 + r.z * 3.0;
	float glint = pow(max(0.0, sin(band)), 18.0) + 0.5 * pow(max(0.0, sin(band * 2.3 + 1.7)), 30.0);
	ALBEDO = tint.rgb * 0.5;
	METALLIC = 0.3;
	ROUGHNESS = 0.04;
	SPECULAR = 0.8;
	EMISSION = (env * (0.12 + 0.6 * fresnel) + vec3(0.75, 0.86, 1.0) * glint * 0.35) * shine;
	ALPHA = clamp(tint.a + 0.45 * fresnel + glint * 0.3 * shine, 0.0, 0.92);
}
