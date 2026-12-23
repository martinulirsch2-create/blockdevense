shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Spinnennetz (cave_deco.gd): Speichen und durchhängende Ringe, UV von der Mitte (0,0) aus.
varying float id;

void vertex() {
	id = fract(MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.61);
}

void fragment() {
	float r = length(UV);
	float a = atan(UV.y, UV.x) / 6.28318 + 0.5;
	float s = a * 11.0;
	float f = abs(fract(s) - 0.5);          // 0.5 = auf der Speiche
	float spoke = (0.5 - f) * r;
	float ring = r * 9.0 + (0.5 - f) * 0.9 + 0.35 * sin(floor(s) * 7.0 + id * 9.0);
	float rl = abs(fract(ring) - 0.5) / 9.0;
	float px = fwidth(r) * 0.8 + 0.0025;
	float line = max(1.0 - smoothstep(0.0, px, spoke), (1.0 - smoothstep(0.0, px, rl)) * 0.75);
	float torn = step(0.16, fract(sin(floor(ring) * 12.7 + floor(s) * 4.1 + id * 40.0) * 91.7));
	ALBEDO = vec3(0.75, 0.77, 0.78);
	ALPHA = clamp(line * mix(1.0, torn, 0.8) * (1.0 - smoothstep(0.8, 1.0, r)) * 0.55 + 0.02 * (1.0 - r), 0.0, 1.0);
	ROUGHNESS = 0.4;
	BACKLIGHT = vec3(0.3);
}
