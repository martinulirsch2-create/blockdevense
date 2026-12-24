shader_type spatial;
// Fels der großen Höhlen (big_cave.gd): dreiseitig projiziert. Die Farbe des Raums (Eckfarbe oder Farbe des Exemplars) steuert den Rest:
// grünlich = Moos auf allem, was nach oben zeigt. lake = See (xyz, Reichweite): Lichtnetze an Wand und Decke. fire = Lava: glühende Risse.
uniform sampler2D rock_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D moss_c : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 lake = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 fire = vec4(0.0, 0.0, 0.0, 1.0);
// Räume der großen Höhle (xyz, Reichweite; 0 = keiner), jeder mit eigenem Fels: 0 Gruft, 1 Schatzkammer: Steinplatten; 2 Nest: Gespinst;
// 3 Kristallhalle, 4 Golem: leuchtende Adern; 5 Mine: Erzbänder; 6 Hain: Leuchtpunkte
uniform vec4 rooms[7];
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

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i).x, hash2(i + vec2(1.0, 0.0)).x, f.x), mix(hash2(i + vec2(0.0, 1.0)).x, hash2(i + vec2(1.0, 1.0)).x, f.x), f.y);
}

float room(int i) {
	return rooms[i].w > 0.0 ? smoothstep(1.0, 0.72, distance(wp, rooms[i].xyz) / rooms[i].w) : 0.0;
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
	float close = 1.0 - smoothstep(1.2, 4.5, length(VERTEX));
	if (close > 0.0) {   // dicht vor der Wand: feine zweite Lage, sonst sieht man die Bildpunkte
		vec3 f = wp.yzx * 1.7 + 0.37;
		vec2 fu = w.y > 0.5 ? f.zy : (w.x > 0.5 ? f.xy : f.xz);
		float fine = dot(texture(rock_c, fu).rgb, vec3(0.33)) / (dot(textureLod(rock_c, fu, 7.0).rgb, vec3(0.33)) + 0.02);
		c *= mix(1.0, 0.45 + 0.6 * fine, close * 0.8);
		vec3 fb = texture(rock_n, fu).xyz * 2.0 - 1.0;
		vec3 fd = w.y > 0.5 ? vec3(fb.x, 0.0, fb.y) : (w.x > 0.5 ? vec3(0.0, fb.y, fb.x) : vec3(fb.x, fb.y, 0.0));
		bump += fd * 0.45 * close;
	}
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
		float e = edges(q * 0.55 + bump.xz * 0.08, 1.0);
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
	float rough = mix(0.62 + 0.35 * (1.0 - l), 0.95, moss);
	float metal = 0.0;
	vec2 side = w.y > 0.5 ? wp.xz : (w.x > 0.5 ? wp.zy : wp.xy);   // Fläche, auf der gemalt wird
	float lie = smoothstep(0.75, 0.92, n.y) * (1.0 - moss);
	if (lie > 0.01) {   // Boden: Sand und Kies in Flecken über den Rissen
		float f = vn(wp.xz * 0.3 + 3.0) * 0.65 + vn(wp.xz * 1.3) * 0.35;
		float sand = smoothstep(0.5, 0.66, f + (0.3 - l) * 0.5) * lie;   // füllt zuerst die Fugen
		vec3 dust = COLOR.rgb * vec3(0.2, 0.17, 0.135) * (0.6 + 0.3 * vn(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * wp.xz * 31.0 + vn(wp.xz * 9.0) * 4.0) + 0.5 * vn(wp.xz * 1.7) + 0.2 * vn(wp.zx * 6.3 + wp.xz * 2.0));
		vec2 q = wp.xz * 6.5;
		vec2 h = hash2(floor(q));
		float peb = step(0.6, h.x) * smoothstep(0.62, 0.7, vn(wp.xz * 0.5 + 60.0) + 0.12 * h.y);
		vec2 o = fract(q) - 0.3 - h * 0.4;
		float pd = length(o * mat2(vec2(cos(h.y * 6.3), sin(h.y * 6.3)), vec2(-sin(h.y * 6.3), cos(h.y * 6.3))) * vec2(1.0, 1.5)) / (0.14 + 0.14 * h.y);
		c = mix(c, dust, sand * 0.85);
		bump *= 1.0 - sand * 0.8;
		float stone_k = peb * (1.0 - smoothstep(0.85, 1.0, pd)) * lie;
		c = mix(c * (1.0 - 0.45 * peb * lie * (1.0 - smoothstep(1.0, 1.35, pd))), COLOR.rgb * mix(vec3(0.13, 0.13, 0.14), vec3(0.28, 0.25, 0.22), h.y), stone_k);
		bump = mix(bump, vec3(o.x, 0.0, o.y) * 2.4, stone_k);
	}
	float vault = room(1);
	float slab = max(room(0), vault) * smoothstep(0.62, 0.85, n.y);
	if (slab > 0.01) {   // Platten im Verband, zum Rand hin und hier und da herausgebrochen
		vec2 q = mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94)) * wp.xz / vec2(1.7, 1.15);
		q.x += 0.5 * mod(floor(q.y), 2.0);
		vec2 id = floor(q);
		vec2 h = hash2(id);
		vec2 d = (0.5 - abs(fract(q) - 0.5)) * vec2(1.7, 1.15);
		float ed = min(d.x, d.y) + (vn(wp.xz * 5.0) - 0.5) * 0.07;
		float whole = step(h.x + (vn(wp.xz * 0.35) - 0.5) * 0.9 + (1.0 - slab) * 0.9, mix(0.62, 0.95, vault));
		float face = smoothstep(0.03, 0.07, ed) * whole;
		float crack = whole * (1.0 - smoothstep(0.0, 0.035, abs(vn(q * 2.2 + h * 9.0) - 0.5))) * step(0.55, h.y);
		vec3 stone = vec3(mix(0.2 + 0.1 * vn(wp.xz * 14.0) + 0.08 * vn(wp.xz * 3.0), dot(texture(rock_c, wp.xz * 0.9).rgb, vec3(0.33)), 0.3)) * mix(vec3(0.62, 0.68, 0.8), vec3(0.85, 0.74, 0.55), vault) * (0.75 + 0.5 * h.y) * 0.45;
		stone = mix(stone, texture(moss_c, wp.xz * 0.6).rgb * 0.25, smoothstep(0.6, 0.85, vn(wp.xz * 0.8 + 7.0)) * (1.0 - vault) * 0.7);
		c = mix(c, stone * (1.0 - 0.6 * crack), face * slab);
		float joint = whole * (1.0 - smoothstep(0.03, 0.07, ed)) * slab;
		c = mix(c, vault > 0.4 ? vec3(0.6, 0.36, 0.08) : c * 0.3, joint * (vault > 0.4 ? step(0.35, h.x) : 1.0));   // Schatzkammer: Gold in den Fugen
		metal = joint * step(0.4, vault) * step(0.35, h.x) * 0.9;
		rough = mix(rough, mix(0.7, 0.35, max(metal, vault * 0.5)), slab * whole);
		bump = mix(bump, vec3(h.x - 0.5, 0.0, h.y - 0.5) * 0.14 + bump * 0.1, face * slab);
	}
	float web = room(2);
	if (web > 0.01) {   // Gespinst: feine Fäden kreuz und quer über Fels und Boden
		vec2 q = side + vec2(vn(side * 0.7), vn(side * 0.7 + 9.0)) * 1.4;
		float th = 0.0;
		for (int k = 0; k < 4; k++) {
			float a = float(k) * 0.83 + 0.4;
			float x = dot(q, vec2(cos(a), sin(a))) * (3.1 + float(k));
			th = max(th, (1.0 - smoothstep(0.0, 0.05 + fwidth(x), abs(fract(x) - 0.5))) * step(0.35, hash2(vec2(floor(x), float(k))).x));
		}
		float film = smoothstep(0.4, 0.75, vn(side * 0.45 + 3.0));
		c = mix(c, vec3(0.5, 0.52, 0.5), web * film * clamp(th * 0.55 + 0.16, 0.0, 1.0));
	}
	float hall = room(3);
	float den = room(4);
	float vein = max(hall, den);
	if (vein > 0.01) {   // Kristalladern: ziehen sich durch den Fels und pulsieren langsam
		vec2 q = side * 0.23 + (vec2(vn(side * 0.8), vn(side * 0.8 + 5.0)) - 0.5) * 0.35;
		float e = edges(q, 2.0);
		float on = smoothstep(0.5, 0.68, vn(side * 0.16 + 21.0) + 0.1 * den) * (0.35 + 0.65 * (1.0 - w.y));
		vec3 tint = mix(vec3(0.03, 0.3, 1.0), vec3(0.36, 0.05, 1.0), clamp(vn(side * 0.12) * 1.6 - 0.4 + den * 0.35, 0.0, 1.0));
		float pulse = 0.75 + 0.25 * sin(TIME * 0.8 + wp.x * 0.35 + wp.y * 0.5);
		glow += tint * vein * on * pulse * ((1.0 - smoothstep(0.0, 0.012 + 0.02 * vn(side * 1.3), e)) * 1.5 + (1.0 - smoothstep(0.0, 0.16, e)) * 0.1);
		c = mix(c, tint * 0.3 + 0.1, vein * on * (1.0 - smoothstep(0.015, 0.05, e)));
	}
	float mine = room(5);
	if (mine > 0.01) {   // Gesteinsschichten mit Erzbändern
		float y = wp.y * 1.1 + vn(wp.xz * 0.22) * 2.2 + vn(side * 1.1) * 0.35;
		float band = vn(vec2(y * 1.3, 3.0));
		c *= mix(vec3(1.0), mix(vec3(0.72, 0.6, 0.5), vec3(1.35, 1.1, 0.85), band), mine * (1.0 - w.y * 0.7));
		// Adern: schmale, sich verzweigende Bänder in den hellen Schichten, dick und dünn im Wechsel
		vec2 q = side * vec2(0.42, 0.7) + (vec2(vn(side * 1.3), vn(side * 1.3 + 7.0)) - 0.5) * 0.7;
		float thick = 0.012 + 0.05 * vn(side * 0.9 + 11.0);
		float ore = (1.0 - smoothstep(thick * 0.6, thick, edges(q, 4.0))) * smoothstep(0.45, 0.62, vn(vec2(y * 0.9, 40.0)) * 0.6 + vn(side * 0.35) * 0.4) * (1.0 - w.y) * mine;
		ore *= 0.55 + 0.45 * smoothstep(0.3, 0.6, vn(side * 7.0));
		c = mix(c, vec3(0.5, 0.27, 0.12), ore);
		metal = max(metal, ore * 0.8);
		rough = mix(rough, 0.32, ore);
	}
	float grove = room(6);
	if (grove > 0.01) {   // Leuchtpunkte im Moos, jeder in eigenem Takt
		vec2 q = side * 1.6;
		vec2 h = hash2(floor(q));
		float d = length(fract(q) - 0.25 - h * 0.5);
		glow += mix(vec3(0.1, 0.9, 0.6), vec3(0.2, 0.6, 1.0), h.y) * grove * step(0.62, h.x) * (0.4 + 0.6 * sin(TIME * (0.4 + h.y) + h.x * 40.0) * 0.5 + 0.3)
			* ((1.0 - smoothstep(0.02, 0.05, d)) * 1.3 + (1.0 - smoothstep(0.0, 0.25, d)) * 0.07);
	}
	if (near > 0.0) {   // am See ist der Fels nass
		float wet = smoothstep(0.0, 0.5, near) * smoothstep(1.6, 0.0, wp.y - lake.y + vn(side * 0.7) * 1.2) * step(0.5, lake.w);
		c *= 1.0 - 0.45 * wet;
		rough = mix(rough, 0.12, wet * 0.85);
	}
	ALBEDO = c;
	METALLIC = metal;
	EMISSION = glow;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + bump * 1.25 * (1.0 - moss * 0.5)), 0.0)).xyz);
}
