shader_type spatial;
// Schneehaube als zweite Schicht über Dächern, Mauern und Ruinen (world.gd _snow_caps): liegt, wo die Fläche nach oben zeigt
// und an der Stelle Schnee gefallen ist; der Rand ist angetaut und ausgefranst.
render_mode blend_mix, depth_draw_never, cull_back;
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/cloud_shadow.gdshaderinc"
uniform float village = 0.0;     // 0..1: Winter im Dorf (season_deco.gd), auch wo sonst kein Schnee liegt
uniform float village_r = 90.0;
instance uniform float dry_below = 0.0;   // unter dem Dach liegt kein Schnee (world.gd _dry_below)
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	VERTEX += NORMAL * 0.012 / max(length(MODEL_MATRIX[1].xyz), 0.01);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	if (wpos.y < dry_below) { discard; }
	float n = _cs_noise(wpos.xz * 2.1 + wpos.y) * 0.6 + _cs_noise(wpos.xz * 7.0) * 0.4;
	vec3 flat_n = normalize(cross(dFdy(wpos), dFdx(wpos)));   // echte Fläche: weiche Normalen legten Schnee auf Kanten senkrechter Wände
	float up = min(normalize(wnrm).y, abs(flat_n.y) + 0.12);
	float k = max(season_cover(wpos.xz).x, village * step(length(wpos.xz), village_r + 5.0) * mix(0.3, 1.0, smoothstep(0.3, 0.55, n))) * smoothstep(0.42, 0.62, up + (n - 0.5) * 0.45);
	if (k < 0.02) { discard; }
	ALBEDO = vec3(0.76, 0.8, 0.87) * (0.92 + 0.1 * n);
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	ALPHA = k * 0.97;
}
