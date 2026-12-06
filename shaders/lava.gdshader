shader_type spatial;
render_mode unshaded;
// Lava: zähe, langsam fließende Glut mit dunkler Kruste (nur Optik).

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wpos.xz * 1.3;
	float t = TIME * 0.25;
	float n = noise(p + vec2(t, t * 0.6)) * 0.6 + noise(p * 2.3 - vec2(t * 1.3, 0.0)) * 0.4;
	float crust = smoothstep(0.55, 0.75, n);
	vec3 hot = mix(vec3(1.0, 0.75, 0.2), vec3(0.95, 0.3, 0.04), smoothstep(0.2, 0.55, n));
	ALBEDO = mix(hot * 1.6, vec3(0.18, 0.06, 0.03), crust);
}
