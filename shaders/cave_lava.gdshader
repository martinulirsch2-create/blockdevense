shader_type spatial;
render_mode unshaded;
// Lavabecken der Glutkammer (cave_deco.gd): dunkle Schollen treiben auf der Glut.
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float h(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = wp.xz * 0.6;
	float t = TIME * 0.06;
	vec2 q = vec2(n(p + t), n(p + 7.3 - t));
	float v = n(p * 1.3 + q * 2.4 + t) * 0.6 + n(p * 3.1 - q * 1.7 - t * 1.5) * 0.4;
	float crust = smoothstep(0.42, 0.62, v);
	vec3 hot = mix(vec3(1.9, 0.42, 0.05), vec3(2.6, 1.35, 0.32), smoothstep(0.38, 0.1, v));
	ALBEDO = mix(hot, vec3(0.11, 0.028, 0.014), crust) * (0.92 + 0.08 * sin(TIME * 1.3 + wp.x));
}
