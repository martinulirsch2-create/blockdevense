// Fallendes Wasser, gemeinsam für lebendiges Wasser und feste Bachstufen. lat = quer (m), way = Fallzeit 0 (Kante) .. 1 (Fuß), drop = Höhe.
// Das Muster hängt an der Fallzeit: es wird nach unten von selbst schneller und länger. Rückgabe: x Weiß, y Deckung.
float fall_hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float fall_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(fall_hash(i), fall_hash(i + vec2(1, 0)), f.x), mix(fall_hash(i + vec2(0, 1)), fall_hash(i + vec2(1, 1)), f.x), f.y);
}
vec2 fall_look(float lat, float way, float drop, float t) {
	float dur = 0.45 * sqrt(max(drop, 0.2));   // so lange fällt das Wasser
	float run = way * dur - t;
	float wob = (fall_noise(vec2(lat * 1.7, run * 2.0)) - 0.5) * 0.35 * way;
	float x = lat + wob;
	float strand = fall_noise(vec2(x * 6.0, run * 3.2)) * 0.5 + fall_noise(vec2(x * 15.0, run * 6.0 + 7.0)) * 0.32 + fall_noise(vec2(x * 34.0, run * 9.0 + 3.0)) * 0.18;
	float white = smoothstep(mix(0.66, 0.34, way), mix(0.95, 0.68, way), strand);   // oben klar, unten aufgerissen
	white = max(white, smoothstep(0.8, 1.0, way) * (0.45 + 0.55 * fall_noise(vec2(x * 9.0, t * 6.0))));   // Aufprall
	float cover = mix(0.72, 0.5, way) + white * 0.45;
	cover *= mix(1.0, smoothstep(0.22, 0.46, strand + 0.1), way * 0.85);   // Lücken zwischen den Strähnen
	return vec2(white, clamp(cover, 0.0, 0.97));
}
// Wurfparabel: Verschiebung nach außen und Tiefe bei Fallzeit way
float fall_reach(float drop) { return min(0.75, 0.34 * sqrt(max(drop, 0.0))); }
