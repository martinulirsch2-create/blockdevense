shader_type spatial;
// Wasserfall im Höhlensee (cave_deco.gd _fall): UV.x quer (0..1), UV.y Meter von der Kante abwärts, UV2.x = Anteil des Falls (0 oben, 1 unten).
render_mode blend_mix, cull_disabled, depth_draw_opaque;

uniform vec3 deep : source_color = vec3(0.2, 0.42, 0.52);
uniform vec3 foam : source_color = vec3(0.85, 0.95, 1.0);

float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	VERTEX += NORMAL * (noise(vec2(UV.x * 5.0, UV.y * 1.4 - TIME * 3.0)) - 0.5) * 0.22 * UV2.x;
}

void fragment() {
	float run = UV.y * 0.5 - TIME * mix(0.9, 1.7, UV2.x);
	float a = noise(vec2(UV.x * 14.0, run)) * 0.55 + noise(vec2(UV.x * 40.0, run * 1.8)) * 0.45;
	float white = smoothstep(0.42 - 0.2 * UV2.x, 0.85, a);
	float edge = min(UV.x, 1.0 - UV.x);
	float torn = smoothstep(0.0, 0.16, edge - (noise(vec2(UV.x * 3.0, run * 1.7)) - 0.35) * 0.16 * (0.3 + UV2.x));
	ALBEDO = mix(deep, foam, white);
	EMISSION = foam * white * 0.05;   // im Dunkeln noch zu ahnen
	ROUGHNESS = 0.2;
	ALPHA = torn * clamp(0.5 + white * 0.45, 0.0, 0.95) * smoothstep(0.0, 0.05, UV2.x + 0.02);
}
