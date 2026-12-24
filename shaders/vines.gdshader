shader_type spatial;
render_mode cull_disabled;
// Ranken des Totems (totem_growth.gd): wachsen vom Totem weg. CUSTOM0.xyz = Abstand der Ecke von der Mitte der Ranke,
// CUSTOM0.w = Weg vom Totem bis hierher (m). Was die Ranke noch nicht erreicht hat, ist auf die Mitte geschrumpft.
uniform float grow = 0.0;
uniform float dead = 0.0;
uniform float sway = 0.0;   // Lianen und Farne (cave_deco.gd): schwingen, je weiter vom Ansatz (y = 0) weg
uniform vec3 who = vec3(0.0, -999.0, 0.0);   // Mitte des Spielers (lianas.gd): Lianen und Farne weichen ihm aus
varying float leaf;

void vertex() {
	float k = smoothstep(0.0, 1.6, grow - CUSTOM0.w);
	VERTEX -= CUSTOM0.xyz * (1.0 - k);
	leaf = COLOR.a;
	if (sway > 0.0) {
		vec3 o = MODEL_MATRIX[3].xyz;
		VERTEX.xz += vec2(sin(TIME * 0.8 + o.x * 1.7 + VERTEX.y), cos(TIME * 0.63 + o.z * 1.3 + VERTEX.y * 0.8)) * sway * abs(VERTEX.y);
		vec3 off = (MODEL_MATRIX * vec4(VERTEX - CUSTOM0.xyz, 1.0)).xyz - who;   // Mitte der Ranke: Blätter bleiben ganz
		float d = length(off.xz);
		float push = (1.0 - smoothstep(0.25, 1.15, d)) * (1.0 - smoothstep(0.7, 1.7, abs(off.y))) * smoothstep(0.1, 0.8, abs(VERTEX.y));
		if (push > 0.001) {
			mat3 m = mat3(MODEL_MATRIX);
			vec3 w = vec3(off.x, 0.0, off.z) / max(d, 0.05) * push * 0.75;
			VERTEX += vec3(dot(w, m[0]) / dot(m[0], m[0]), dot(w, m[1]) / dot(m[1], m[1]), dot(w, m[2]) / dot(m[2], m[2]));
		}
	}
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	if (UV.x >= 0.0) {   // Blatt: drei Lappen, herzförmiger Grund, helle Adern
		vec2 p = vec2(abs(UV.x - 0.5), UV.y - 0.32);
		float a = atan(p.x, p.y);   // 0 = Spitze, PI = Stiel
		float rim = 0.36 + 0.13 * cos(a * 3.0) * (1.0 - a * 0.12) + 0.17 * pow(max(0.0, 1.0 - a), 2.0) - 0.16 * smoothstep(2.5, 3.14, a);
		if (length(p) > rim) discard;
		float vein = min(abs(p.x), min(abs(p.x * 0.55 - p.y * 0.85 - 0.02), abs(p.x * 0.95 + p.y * 0.3)) + step(p.x, 0.02));
		c = mix(c * 1.9 + vec3(0.03, 0.04, 0.01), c, smoothstep(0.004, 0.03, vein)) * (0.75 + 0.6 * length(p));
	}
	ALBEDO = mix(c, vec3(0.16, 0.12, 0.08) * (0.6 + c.g), dead);
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	BACKLIGHT = c * 0.35 * step(0.5, leaf) * (1.0 - dead);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
