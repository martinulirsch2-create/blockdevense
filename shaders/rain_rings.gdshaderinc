// Tropfenringe auf Wasser und Pfützen: Neigung (x, z) der Oberfläche. Zwei versetzte Raster, je Feld ein Ring nach dem anderen.
vec2 rain_rings(vec2 p, float t) {
	vec2 g = vec2(0.0);
	for (int l = 0; l < 2; l++) {
		vec2 q = p * (2.3 + float(l) * 1.1) + float(l) * 17.3;
		vec2 i = floor(q);
		vec3 h = fract(vec3(i.xyx) * vec3(0.1031, 0.1130, 0.0973));
		h += dot(h, h.yzx + 33.33);
		h = fract((h.xxy + h.yzz) * h.zyx);
		float ph = fract(t * (0.9 + 0.4 * h.z) + h.x * 7.0);
		vec2 d = fract(q) - 0.3 - 0.4 * h.xy;
		float r = length(d);
		float ring = sin((r - ph * 0.42) * 46.0) * smoothstep(0.1, 0.0, abs(r - ph * 0.42)) * (1.0 - ph);
		g += d / max(r, 0.01) * ring;
	}
	return g;
}
