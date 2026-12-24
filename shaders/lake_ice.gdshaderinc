// Eis auf Seen: dunkel und klar, darin Risse als Wände in die Tiefe, Luftblasen unter der Oberfläche, darüber verwehter Schnee.
vec2 li_h2(vec2 p) {
	// ganzzahlig: sin() rundet je nach Bildpunkt anders, das gab harte gerade Kanten im Muster
	uvec2 u = uvec2(ivec2(floor(p + 0.5)));
	u = u * 1664525u + 1013904223u;
	u.x += u.y * 1664525u;
	u.y += u.x * 1664525u;
	u ^= u >> uvec2(16u);
	u.x += u.y * 1664525u;
	u.y += u.x * 1664525u;
	u ^= u >> uvec2(16u);
	return vec2(float(u.x & 65535u), float(u.y & 65535u)) / 65535.0;
}

float li_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(li_h2(i).x, li_h2(i + vec2(1.0, 0.0)).x, f.x), mix(li_h2(i + vec2(0.0, 1.0)).x, li_h2(i + vec2(1.0, 1.0)).x, f.x), f.y);
}

float li_fbm(vec2 p) {
	return li_noise(p) * 0.55 + li_noise(p * 2.17 + 5.3) * 0.28 + li_noise(p * 4.6 + 11.7) * 0.17;
}

// Abstand zur nächsten Zellkante (klein = auf einem Riss)
float li_crack(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	vec2 mr = vec2(0.0);
	vec2 mg = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + li_h2(n + g) - f;
			float d = dot(r, r);
			if (d < md) { md = d; mr = r; mg = g; }
		}
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 r = mg + vec2(float(i), float(j)) + li_h2(n + mg + vec2(float(i), float(j))) - f;
			if (dot(mr - r, mr - r) > 0.00001) { md = min(md, dot(0.5 * (mr + r), normalize(r - mr))); }
		}
	}
	return md;
}

// p = Ort, look = Blickrichtung (Welt, vom Auge weg), far = Abstand zum Auge; Ergebnis Farbe + Rauheit, bump = Neigung in x/z
vec4 lake_ice(vec2 p, vec3 look, float far, out vec2 bump) {
	vec2 slip = look.xz / max(-look.y, 0.25);   // so weit wandert ein Punkt je Meter Tiefe
	float near = 1.0 - smoothstep(18.0, 55.0, far);
	vec2 bend = (vec2(li_noise(p * 0.7), li_noise(p * 0.7 + 31.0)) - 0.5) * 1.5 + (vec2(li_noise(p * 3.1), li_noise(p * 3.1 + 17.0)) - 0.5) * 0.28;
	vec3 col = mix(vec3(0.018, 0.075, 0.115), vec3(0.055, 0.165, 0.215), li_fbm(p * 0.21 + 3.0));
	col += vec3(0.02, 0.045, 0.055) * smoothstep(0.45, 0.8, li_fbm((p + slip * 0.35) * 0.9));   // Schlieren in der Tiefe
	float some = smoothstep(0.32, 0.6, li_noise(p * 0.16 + 9.0));   // nicht überall gleich viele Risse
	float top = li_crack((p + bend) * 0.19);
	float wall = li_crack((p + slip * 0.22 + bend) * 0.19);   // dieselbe Bruchfläche, 22 cm tiefer
	float wide = 0.004 + 0.012 * li_noise(p * 0.5);
	col = mix(col, vec3(0.16, 0.29, 0.35), (1.0 - smoothstep(0.0, 0.05, min(top, wall))) * 0.45 * (0.4 + 0.6 * some));
	col = mix(col, vec3(0.42, 0.53, 0.58), (1.0 - smoothstep(wide * 0.4, wide + 0.004 * (1.0 - near), top)) * (0.35 + 0.5 * some));
	if (near > 0.01) {   // Haarrisse und Blasen sieht man nur aus der Nähe
		float hair = li_crack((p + bend * 0.6) * 0.62 + 3.7);
		col = mix(col, vec3(0.24, 0.36, 0.42), (1.0 - smoothstep(0.0, 0.012, hair)) * 0.5 * some * near);
		for (int k = 0; k < 2; k++) {
			vec2 q = (p + slip * (0.1 + 0.16 * float(k))) * (5.0 - 1.5 * float(k)) + float(k) * 7.0;
			vec2 id = floor(q);
			vec2 h = li_h2(id);
			float r = 0.08 + 0.24 * h.y * h.y;
			float d = length(fract(q) - 0.5 - (h - 0.5) * 0.4);
			float on = step(0.62, li_noise(id * 0.23 + 4.0)) * step(0.35, h.x);
			col = mix(col, vec3(0.34, 0.46, 0.51), on * near * (0.25 + 0.35 * smoothstep(r * 0.5, r, d)) * (1.0 - smoothstep(r, r + 0.05, d)));
		}
	}
	// Schnee: vom Wind in Fahnen gezogen
	vec2 w = vec2(p.x * 0.8 + p.y * 0.6, p.y * 0.8 - p.x * 0.6);
	w += (vec2(li_noise(p * 0.31 + 50.0), li_noise(p * 0.31 + 80.0)) - 0.5) * 5.0 + (vec2(li_noise(p * 1.3 + 20.0), li_noise(p * 1.3 + 60.0)) - 0.5) * 1.1;   // sonst sieht man die geraden Zellgrenzen
	float drift = li_fbm(vec2(w.x * 0.14, w.y * 0.27)) * 0.7 + li_fbm(vec2(w.x * 0.6, w.y * 1.2)) * 0.3;
	float snow = smoothstep(0.5, 0.62, drift);
	float dust = smoothstep(0.38, 0.54, drift) * 0.16;
	vec3 white = vec3(0.56, 0.61, 0.67) * (0.88 + 0.12 * li_noise(p * 2.6));
	col = mix(col, white, max(snow, dust));
	float e = 0.12;
	float s0 = li_noise(p * 2.2);
	bump = (vec2(li_noise((p + vec2(e, 0.0)) * 2.2), li_noise((p + vec2(0.0, e)) * 2.2)) - s0) * (0.25 + snow);
	return vec4(col, mix(0.14, 0.88, max(snow, dust)));
}
