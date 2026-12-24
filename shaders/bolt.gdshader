shader_type spatial;
// Blitz: Band dreht sich zur Kamera, heller Kern mit bläulichem Schein
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float power = 1.0;

void vertex() {
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 side = normalize(cross(CUSTOM0.xyz, eye - VERTEX) + vec3(1e-5));
	VERTEX += side * UV.x * CUSTOM0.w * 5.0;
}

void fragment() {
	float d = abs(UV.x);
	float core = 1.0 - smoothstep(0.08, 0.2, d);
	float glow = pow(1.0 - d, 3.0);
	ALBEDO = (vec3(0.9, 0.95, 1.0) * core * 5.0 + vec3(0.35, 0.45, 1.0) * glow * 0.8) * power;
}
