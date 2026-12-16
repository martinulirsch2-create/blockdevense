// Jahreszeiten (world.gd _season_tick): Schnee- und Wüstengrenze wandern. season_map: B = Grenzkoordinate e
// (wie world.biome_edge + Rauschen, ±512 m), A = Fleckenrauschen. Gleiche Formel wie world.season_amount.
global uniform sampler2D season_map : filter_linear, repeat_disable;
global uniform float snow_front;   // Schnee liegt, wo e kleiner ist (Norden); Ruhelage SNOW_LINE
global uniform float sand_front;   // Sand liegt, wo e größer ist (Süden); Ruhelage SAND_LINE
global uniform float season_half;
global uniform float season_size;

vec2 season_cover(vec2 xz) {
	vec4 s = texture(season_map, (xz + season_half) / season_size);
	float e = s.b * 1024.0 - 512.0;
	float pn = s.a * 2.0 - 1.0;
	float sn = smoothstep(0.35, 0.65, clamp((snow_front - e) / 45.0 + 0.5 + pn * 0.9, 0.0, 1.0));
	float sa = smoothstep(0.35, 0.65, clamp((e - sand_front) / 45.0 + 0.5 + pn * 0.9, 0.0, 1.0));
	return vec2(sn, sa);
}
