// Gemeinsam für Gelände und Gras: welche Bodenart liegt an einer Stelle? (Gras wächst nur, wo hier Gras herauskommt)
uniform sampler2D splat : filter_linear, repeat_disable, hint_default_black;
// zweite Bodenkarte: R = Bachbett (Kies), G = abgegrabene Erde
uniform sampler2D soil : filter_linear, repeat_disable, hint_default_black;
uniform float texel = 16.0;
uniform float world_half = 264.0;
uniform float world_size = 528.0;
uniform float variation = 1.0;     // 0 = alles nur Gras, 1 = volle Bodenvielfalt
uniform float slope_dirt = 0.64;   // Normalen-Y darunter (ab ~50°): Hang wird Erde
uniform float slope_rock = 0.42;   // darunter (ab ~65°): Fels
// Kachelnummern im Atlas (aus world.gd, Tex.*)
uniform float t_grass = 1.0;
uniform float t_dirt = 3.0;
uniform float t_stone = 4.0;
uniform float t_gravel = 9.0;
uniform float t_moss = 23.0;
uniform float t_leaf = 24.0;
uniform float t_path = 25.0;
uniform float t_dead = 11.0;
uniform float t_barren = 13.0;
uniform float t_tar = 15.0;
uniform float t_cave = 8.0;
uniform float t_rock = 8.0;   // Hangfels

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), u.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Fraktales Rauschen, normiert auf etwa 0..1
float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return s / 0.9375;
}

// Trockene Stellen der Wiese (0 saftig ... 1 strohig): Boden und Halme nehmen dieselbe Karte
float dry_patch(vec2 xz) {
	float big = smoothstep(0.3, 0.75, fbm(xz * 0.018 + 3.0));
	float spot = smoothstep(0.6, 0.76, fbm(xz * 0.07 + 40.0));
	return max(big * 0.75, spot);
}

// Nähe zu Weg, Bachbett, Straße, offener Erde (0 mitten in der Wiese ... 1 am Rand): dort steht das Gras niedriger
float grass_edge(vec2 xz) {
	float e = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 uv = (xz + (float(i) * 2.0 - 1.0) * vec2(0.9, 0.7) + world_half) / world_size;
		vec4 s = texture(splat, uv);
		vec4 o = texture(soil, uv);
		e = max(e, max(max(s.g / 0.45, o.r / 0.42), max(o.g / 0.3, o.b / 0.45)));
	}
	return smoothstep(0.05, 0.85, e);
}

// Welche Bodenart an dieser Stelle? (nur auf Gras; andere Böden bleiben wie gebaut)
float ground_tile(vec3 n, vec2 xz, inout float wet) {
	vec2 q = xz;                                      // nicht mehr auf Texel gerastert: runde, fließende Grenzen
	float dith = (vnoise(xz * 3.1) - 0.5) * 0.16;     // leicht unruhige Ränder, aber ohne Pixeltreppen
	vec4 sp = texture(splat, (q + world_half) / world_size);
	wet = sp.b;
	float mid = fbm(q * 0.19 + 31.0);
	float small = vnoise(q * 0.95 + 7.0);
	float sel = t_grass;
	if (variation > 0.0) {
		float v = variation;
		if (mid + (small - 0.5) * 0.3 + dith > 1.0 - 0.18 * v) {
			sel = t_dirt;                             // offene Erdflecken
		}
		if (sp.b + mid * 0.4 + (small - 0.5) * 0.25 + dith > 1.0 - 0.22 * v) {
			sel = t_moss;                             // Moos: feuchte Stellen, Wald
		}
		if (sp.r + (small - 0.5) * 0.5 + dith > 1.15 - 0.55 * v) {
			sel = t_leaf;                             // Laubstreu unter Kronen
		}
		float peb = vnoise(q * 0.32 + 51.0);
		if (peb + dith * 0.5 > 1.0 - 0.09 * v && sp.b < 0.3) {
			sel = t_gravel;                           // vereinzelte Kieselflecken
		}
		if (sp.g + (small - 0.5) * 0.25 + dith > 0.45) {
			sel = t_path;                             // Trampelpfade
		}
	}
	// Bachbett und abgegrabene Erde (zweite Karte): bilinear, Rand ausgefranst
	vec4 so = texture(soil, (q + world_half) / world_size);
	if (so.r + (small - 0.5) * 0.3 + dith * 1.5 > 0.42) {
		sel = t_gravel;
	}
	if (so.g + (small - 0.5) * 0.3 + dith * 1.5 > 0.3) {
		sel = t_dirt;
	}
	// Karawanenstraße (zweite Karte B): Kies, in terrain.gdshader ockerfarben getönt
	if (so.b + (small - 0.5) * 0.3 + dith * 1.5 > 0.45) {
		sel = t_gravel;
	}
	// Pechboden (Splat A): absterbendes Gras -> kahle Erde -> Pech, Grenzen rund und ausgefranst
	if (sp.a > 0.03) {
		float lv = sp.a * 3.0 + (small - 0.5) * 0.7 + dith * 2.5;
		if (lv > 2.45) {
			sel = t_tar;
		} else if (lv > 1.5) {
			sel = t_barren;
		} else if (lv > 0.55) {
			sel = t_dead;
		}
	}
	// Hang: Erde, sehr steil Fels (Grenze verrauscht, damit sie nicht entlang der Zellen läuft)
	// Grenze in groben Flecken statt Pixel-Konfetti; Fels mit Rausch-Gestein (wie Erde/Gras), nicht mit Fugen
	float ny = n.y + dith * 0.12 + (small - 0.5) * 0.14 + (mid - 0.5) * 0.12;
	if (ny < slope_dirt) {
		sel = t_dirt;
	}
	if (ny < slope_rock && so.g < 0.2) {   // Gegrabenes bleibt Erde
		sel = t_rock;
	}
	return sel;
}
