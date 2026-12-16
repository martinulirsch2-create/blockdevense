shader_type spatial;
// Burg-Modell des Spielers: graue Mauerflächen sind im Modell oft verschmiert (gezogene Textur).
// Dort legt sich das Stein-Muster des Spiels darüber (aus dem Blockatlas, nach Weltlage, 1 Kachel = 1 m);
// Dach (blau) und Holz (braun) bleiben so, wie das Modell sie zeigt.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform float tiles = 26.0;
uniform float stone_tile = 4.0;
uniform float tint = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 stone(vec2 p) {
	vec2 f = clamp(fract(p), vec2(0.001), vec2(0.999));
	return texture(atlas, vec2((stone_tile + f.x) / tiles, f.y)).rgb;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float lum0 = dot(c, vec3(0.3, 0.59, 0.11));
	// 1 = Stein (hell, wenig Farbe); Dach (dunkelblau) und Holz (braun) bleiben
	// (Werte linear: hellgrauer Stein ~0.3, Dach ~0.03)
	float grey = (1.0 - smoothstep(0.04, 0.09, mx - mn)) * smoothstep(0.1, 0.18, lum0);
	vec3 n = abs(wnrm);
	n /= (n.x + n.y + n.z);
	vec3 s = stone(wpos.zy) * n.x + stone(wpos.xy) * n.z + stone(wpos.xz) * n.y;
	vec3 st = s * clamp(lum0 / 0.3, 0.6, 1.25) * tint;
	ALBEDO = mix(c, st, grey * 0.85);
	ROUGHNESS = 0.9;
}
