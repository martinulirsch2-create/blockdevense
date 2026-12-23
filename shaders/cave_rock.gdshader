shader_type spatial;
// Fels der großen Höhlen (big_cave.gd): dreiseitig projiziert. Die Farbe des Raums (Eckfarbe oder Farbe des Exemplars) steuert den Rest:
// grünlich = Moos auf allem, was nach oben zeigt. lake = See (xyz, Reichweite): Lichtnetze an Wand und Decke. fire = Lava: glühende Risse.
uniform sampler2D rock_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D moss_c : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 lake = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 fire = vec4(0.0, 0.0, 0.0, 1.0);
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Abstand zur nächsten Zellgrenze: Risse und Lichtnetz
float edges(vec2 p, float t) {
	vec2 g = floor(p);
	vec2 f = fract(p);
	float a = 9.0;
	float b = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 h = hash2(g + o);
			float d = length(o + 0.5 + 0.42 * sin(t + 6.283 * h) - f);
			if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
		}
	}
	return b - a;
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = wp * 0.3;
	vec3 c = texture(rock_c, p.zy).rgb * w.x + texture(rock_c, p.xz).rgb * w.y + texture(rock_c, p.xy).rgb * w.z;
	vec3 tx = texture(rock_n, p.zy).xyz * 2.0 - 1.0;
	vec3 ty = texture(rock_n, p.xz).xyz * 2.0 - 1.0;
	vec3 tz = texture(rock_n, p.xy).xyz * 2.0 - 1.0;
	vec3 bump = vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
	float top = max(COLOR.r, max(COLOR.g, COLOR.b)) + 0.001;
	float green = smoothstep(0.03, 0.16, (COLOR.g - COLOR.r) / top);
	float heat = smoothstep(1.0, 0.6, distance(wp, fire.xyz) / fire.w);
	float l = dot(c, vec3(0.33));
	float moss = green * smoothstep(-0.35, 0.55, n.y + (l - 0.35) * 1.4 + 0.35 * sin(wp.x * 0.9 + sin(wp.z * 0.7) * 2.0));
	c *= COLOR.rgb * 0.95;
	c = mix(c, texture(moss_c, wp.xz * 0.45 + wp.y * 0.3).rgb * vec3(0.62, 0.8, 0.5) * top, moss * 0.85);
	vec3 glow = vec3(0.0);
	if (heat > 0.01) {
		vec2 q = w.y > 0.5 ? wp.xz : (w.x > 0.5 ? wp.zy : wp.xy);
		float e = edges(q * 0.55 + bump.xz * 0.25, 1.0);
		float low = clamp(1.0 - (wp.y - fire.y) * 0.16, 0.0, 1.0);
		float wide = 0.05 * smoothstep(-0.5, 0.9, sin(wp.x * 0.7 + 1.3 * sin(wp.z * 0.5)) + sin(wp.z * 0.9 + wp.y)) + 0.001;
		glow = vec3(1.0, 0.24, 0.03) * (1.0 - smoothstep(0.0, wide, e)) * heat * low * (1.3 + 0.5 * sin(TIME * 0.9 + wp.x + wp.z));
		c *= 1.0 - 0.35 * heat;
	}
	float near = clamp(1.0 - distance(wp, lake.xyz) / lake.w, 0.0, 1.0);
	if (near > 0.0) {
		vec2 q = (w.y > 0.5 ? wp.xz : (w.x > 0.5 ? wp.zy : wp.xy)) * 1.5;
		q += 0.35 * vec2(sin(q.y * 1.7 + TIME * 0.5), cos(q.x * 1.4 - TIME * 0.4));
		glow += vec3(0.2, 0.6, 0.65) * pow(1.0 - clamp(edges(q, TIME * 0.7) * 1.5, 0.0, 1.0), 3.0) * near * 0.16 * smoothstep(-0.6, 1.0, wp.y - lake.y);
	}
	ALBEDO = c;
	EMISSION = glow;
	ROUGHNESS = mix(0.62 + 0.35 * (1.0 - l), 0.95, moss);
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + bump * 1.25 * (1.0 - moss * 0.5)), 0.0)).xyz);
}
