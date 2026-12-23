shader_type spatial;
// Mond: Scheibe mit dunklen Meeren und Kratern, weicher Hof (ambient_fx.gd).
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 tint = vec3(1.0);
uniform float strength = 0.0;
const float R = 0.27;   // Scheibe im Bildfeld (0,5 = Rand)

float h2(vec2 p) {   // ohne sin: das rundet je Zelle anders und gäbe sichtbare Nähte
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p) / R;
	float aa = fwidth(r);
	float disc = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
	vec2 q = p / R * (1.0 + 0.25 * r * r);   // zum Rand hin gestaucht wie auf einer Kugel
	float sea = smoothstep(0.45, 0.66, n2(q * 1.7 + 3.4) * 0.65 + n2(q * 4.5 + 1.0) * 0.35);
	float c = 1.0;
	for (int i = 0; i < 9; i++) {   // Krater: heller Rand, dunkler Grund
		vec2 o = (vec2(h2(vec2(float(i), 1.0)), h2(vec2(float(i), 2.0))) - 0.5) * 1.5;
		float s = 0.05 + 0.1 * h2(vec2(float(i), 3.0));
		float d = length(q - o) / s;
		c += 0.13 * smoothstep(0.3, 0.0, abs(d - 1.0)) - 0.1 * smoothstep(1.0, 0.5, d);
	}
	float face = (1.0 - 0.55 * sea) * c * (0.9 + 0.2 * n2(q * 14.0)) * (1.0 - 0.28 * r * r);
	float halo = pow(max(1.0 - (length(p) - R) / (0.5 - R), 0.0), 3.0) * 0.28;
	ALBEDO = tint * mix(vec3(0.6, 0.72, 1.0), vec3(1.12, 1.12, 1.08) * face, disc);
	ALPHA = max(disc, halo * step(1.0, r)) * strength;
}
