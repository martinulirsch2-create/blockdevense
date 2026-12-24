shader_type spatial;
// Durchgehende Mauerfassade: Steine und Fugen liegen fest in der Welt, nicht auf dem einzelnen Mauerfeld.
// Nebeneinander und übereinander stehende Mauern zeigen dadurch dasselbe fortlaufende Mauerwerk ohne Naht.
// COLOR.g: wie tief die Fugen ins Netz gehen (0 an freien Ecken und Anschlüssen),
// COLOR.a: 0 = Punktreihe auf ein festes Weltraster legen (die Punkte
// benachbarter Mauern fallen dadurch zusammen, kein Riss an der Feldgrenze). UV (Meter) gilt nur, solange world_map aus ist (Vorschau, Trümmer).
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // a = Höhe
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
const float ROW = 0.068;   // wie ROW in wall_mesh.gd
uniform float relief = 0.03;
uniform vec3 tint = vec3(1.0);   // heller Sandstein bzw. bläulicher Fels der fremden Völker (rival.gd)
instance uniform float world_map = 0.0;
instance uniform float worn = 1.0;               // Schaden: dunkler
instance uniform float foot = 0.0;               // Mauerfuß so weit nach unten ziehen (Hang)

varying vec2 muv;
varying vec3 tang;

void vertex() {
	mat3 m3 = mat3(MODEL_MATRIX);
	vec3 n = normalize(transpose(inverse(m3)) * NORMAL);
	vec3 t = abs(n.y) > 0.7 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 b = cross(n, t);
	if (world_map > 0.5) {
		vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		if (VERTEX.y < 0.01) {
			w.y -= foot;
		}
		if (COLOR.a < 0.5) {
			w.y = floor(w.y / ROW + 0.5) * ROW;
		}
		muv = vec2(dot(w, t), dot(w, b));
		if (COLOR.g > 0.0) {
			float h = textureLod(stone, vec2(muv.x * 0.25, -muv.y * 0.5), 2.0).a;
			w -= n * relief * (1.0 - h) * COLOR.g;
		}
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	} else {
		muv = UV;
	}
	tang = normalize(mat3(VIEW_MATRIX) * t);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 t = normalize(tang - n * dot(tang, n));
	vec3 b = cross(n, t);
	vec2 us = vec2(muv.x * 0.25, -muv.y * 0.5);
	vec4 c = texture(stone, us);
	vec2 d = texture(stone_n, us).xy * 2.0 - 1.0;
	float z = sqrt(max(0.0, 1.0 - dot(d, d)));
	NORMAL = normalize(t * d.x + b * d.y + n * z);
	ALBEDO = c.rgb * worn * tint;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	AO = mix(0.55, 1.0, c.a);
	AO_LIGHT_AFFECT = 0.5;
}
