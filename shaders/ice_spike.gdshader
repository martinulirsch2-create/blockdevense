shader_type spatial;
// Eiskristalle im Schneeland: innen dunkelblau, zu den Kanten hell, mit Sprüngen, Einschlüssen und Reif an Fuß und Spitze.
varying vec3 p;
varying vec3 n;

float h(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	p = VERTEX;
	n = NORMAL;
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.2);
	vec3 look = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD - (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.0)).xyz;
	vec3 q = p - normalize(look) * 0.09;   // Sprünge liegen im Eis, nicht auf der Haut
	float vein = 1.0 - smoothstep(0.0, 0.035, abs(noise(vec2(q.x + q.z * 1.3, q.y * 0.6) * 7.0) - 0.5));
	float fog = noise(vec2(q.x * 3.0 - q.z * 2.0, q.y * 2.2)) * 0.6 + noise(vec2(q.z * 9.0 + q.x * 4.0, q.y * 5.0)) * 0.4;
	vec3 c = mix(vec3(0.02, 0.1, 0.17), vec3(0.13, 0.34, 0.44), fog);
	c = mix(c, vec3(0.5, 0.68, 0.75), vein * 0.55);
	c = mix(c, vec3(0.55, 0.74, 0.82), edge * 0.75);
	float rime = smoothstep(0.42, 0.05, p.y + (noise(p.xz * 9.0 + p.y * 4.0) - 0.5) * 0.4);   // Schnee haftet unten
	rime = max(rime, smoothstep(0.35, 0.75, n.y + (noise(p.xz * 25.0) - 0.5) * 0.4));
	c = mix(c, vec3(0.86, 0.9, 0.95), rime);
	ALBEDO = c;
	EMISSION = vec3(0.015, 0.07, 0.1) * fog * (1.0 - rime);
	ROUGHNESS = mix(0.12, 0.9, rime);
	SPECULAR = mix(0.7, 0.3, rime);
}
