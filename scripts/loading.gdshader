shader_type canvas_item;
render_mode unshaded;
uniform float zoom = 1.0;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 sample_uv = (UV - vec2(0.5)) / zoom + vec2(0.5);
	COLOR = tint * texture(TEXTURE, sample_uv);
}
