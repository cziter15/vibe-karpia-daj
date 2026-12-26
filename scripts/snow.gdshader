shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;
uniform float seconds = 0.0;
uniform float floor_height = 0.0;
varying float opacity;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float phase = seed.y * 6.2831853;
	float speed = mix(0.85, 2.25, seed.w);
	vec3 span = vec3(36.0, 17.0, 36.0);
	vec3 pos = seed.xyz * span;
	pos.x += seconds * (0.25 + 0.45 * seed.z) + 0.58 * sin(seconds * 1.18 + phase);
	pos.z += 0.42 * cos(seconds * 0.78 + phase * 3.0);
	pos.y -= seconds * speed;
	// Wrap in world space so turning or accelerating never drags the flakes.
	vec3 delta = mod(pos - CAMERA_POSITION_WORLD + span * 0.5, span) - span * 0.5;
	float dist = length(delta);
	vec3 center = CAMERA_POSITION_WORLD + delta;
	opacity = smoothstep(0.65, 2.35, dist) * (1.0 - smoothstep(11.0, 17.5, dist));
	opacity *= (1.0 - smoothstep(6.5, 8.45, abs(delta.y))) * smoothstep(0.0, 0.38, center.y-floor_height);
	float size = mix(0.025, 0.096, seed.w * seed.w) * (1.0 + dist * 0.024);
	vec2 offset = VERTEX.xy * size * vec2(1.0, 1.0 + 0.26 * seed.w);
	VERTEX = (VIEW_MATRIX * vec4(center, 1.0)).xyz + vec3(offset, 0.0);
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.82, 0.91, 1.0);
	ALPHA = opacity * 0.85 * (1.0 - smoothstep(0.18, 1.0, r));
}
