shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;
// Energie, Feuer oder Gift als wabernder Ball mit Schweif (hinten = +Z). Helle Adern im dunklen Kern, ausgefranster Rand.
uniform vec3 core : source_color = vec3(1.0);
uniform vec3 glow : source_color = vec3(0.6, 0.2, 1.0);
uniform vec3 dark : source_color = vec3(0.1, 0.0, 0.2);
uniform float tail = 2.2;     // Länge des Schweifs in Radien
uniform float wobble = 0.22;  // wie stark die Oberfläche wabert
uniform float heat = 0.0;     // 0 = Adern (Magie), 1 = Flammen (innen am hellsten)
uniform float speed = 1.0;
instance uniform float seed = 0.0;
instance uniform float fade = 0.0;   // 0 ... 1: löst sich auf (Einschlag)
varying vec3 lp;
varying float back;

float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	float t = TIME * speed + seed;
	vec3 p = VERTEX;   // Einheitskugel
	back = max(p.z, 0.0);
	p.xy *= 1.0 - 0.75 * back * step(0.01, tail);
	p.z += back * back * tail;
	float w = n3(p * 2.6 + vec3(seed, seed * 1.7, -t * 5.0)) - 0.5;
	p += NORMAL * w * wobble * 2.0;
	p.xy += (vec2(n3(vec3(p.z * 1.5 - t * 6.0, seed, 0.0)), n3(vec3(p.z * 1.5 - t * 6.0, 7.0, seed))) - 0.5) * back * tail * 0.28;
	lp = p;
	VERTEX = p;
}

void fragment() {
	float t = TIME * speed + seed;
	float face = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	vec3 q = lp * vec3(3.4, 3.4, 2.2) + vec3(seed, 0.0, -t * 5.5);
	float n = n3(q) * 0.55 + n3(q * 2.1 + 4.0) * 0.3 + n3(q * 4.3) * 0.15;
	float fine = n3(q * 1.6 + n * 3.0 + 9.0);   // verwirbelte, dünne Fäden statt eines Netzes
	float vein = pow(1.0 - abs(fine * 2.0 - 1.0), 12.0) * smoothstep(0.25, 0.7, n);
	float rim = 1.0 - face;
	// innen ein heißer Kern, der durch dunklere Schwaden scheint; außen dünner, farbiger Dunst
	float hot = smoothstep(0.55, 1.2, face + (n - 0.5) * 0.9 - back * 0.5);
	vec3 magic = mix(mix(dark, glow, 0.35), glow, smoothstep(0.25, 0.7, n));
	magic = mix(magic, mix(glow, core, 0.7) * 1.5, hot * hot) + mix(glow, core, 0.4) * vein * 0.8;
	float b = clamp(face * 0.95 + (n - 0.5) * 1.3 - back * 0.65, 0.0, 1.0);
	vec3 fire = mix(dark, glow, smoothstep(0.05, 0.4, b)) * (0.7 + b);
	fire = mix(fire, core * 1.9, smoothstep(0.45, 0.9, b));
	ALBEDO = mix(magic, fire, heat) * (1.0 + 0.3 * (1.0 - fade));
	float edge = face * 1.5 + (n - 0.5) * 1.9 - back * 1.15;
	ALPHA = smoothstep(0.0, mix(0.85, 0.5, heat), edge - fade * 2.3) * (1.0 - fade * 0.6);
}
