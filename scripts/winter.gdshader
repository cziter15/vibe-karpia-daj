shader_type sky;
uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_enable;
uniform bool night = false;

void sky() {
	// Blend across the four cube boundaries baked into the panorama.
	vec2 uv = SKY_COORDS;
	float d = mod(uv.x, 0.25) - 0.125;
	float seam = uv.x - d;
	float band = 0.012;
	vec3 left_side = textureLod(panorama, vec2(min(uv.x, seam - 0.001), uv.y), 0.0).rgb;
	vec3 right_side = textureLod(panorama, vec2(max(uv.x, seam + 0.001), uv.y), 0.0).rgb;
	vec3 scene = mix(left_side, right_side, smoothstep(-band, band, d));
	// Replace the mismatched top and bottom faces before their edges appear.
	scene = mix(scene, vec3(0.038, 0.115, 0.29), smoothstep(0.32, 0.57, EYEDIR.y));
	scene = mix(scene, vec3(0.42, 0.56, 0.78), smoothstep(0.30, 0.57, -EYEDIR.y));
	if (night) {
		scene = scene * vec3(0.012, 0.026, 0.075) + vec3(0.002, 0.005, 0.016);
	}
	COLOR = scene;
}
