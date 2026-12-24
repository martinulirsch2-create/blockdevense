shader_type spatial;
// Laub der Sapling-Bäume: Blätterkarten wirken wie eine runde Krone (Normalen von der Kronenmitte aus,
// Licht scheint durch) und verschwinden weich, wenn man sie genau von der Kante sieht (sonst "Scheiben").
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 crown_center = vec3(0.0, 4.0, 0.0);
uniform vec3 crown_radius = vec3(2.0, 2.0, 2.0);

global uniform float winter;
global uniform float autumn;
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/autumn.gdshaderinc"
varying vec3 hue;
varying float scov;
varying float up_n;
varying vec3 card_n;
varying float inner;
varying float card_r;   // Zufallswert je Blattkarte (aus ihrer Ausrichtung)   // 0 = Kronenmitte, 1 = Außenrand

void vertex() {
	card_n = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	inner = clamp(length((VERTEX - crown_center) / crown_radius), 0.0, 1.0);
	card_r = fract(sin(dot(NORMAL, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	vec3 sph = normalize((VERTEX - crown_center) / crown_radius);
	NORMAL = normalize(mix(NORMAL * sign(dot(NORMAL, sph) + 0.0001), sph, 0.8));
	up_n = sph.y;
	hue = autumn_hue((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz);
	scov = season_cover((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz).x;
}

void fragment() {
	vec4 t = texture(leaf_tex, UV);
	float facing = abs(dot(card_n, VIEW));
	float dist = length(VERTEX);
	// Aus der Nähe: Karten, die man schräg oder von der Kante sieht, ausdünnen (sonst lange Streifen
	// und flache Scheiben). Weiter weg bleibt alles wie bisher.
	float near_k = 1.0 - smoothstep(6.0, 16.0, dist);
	float keep = mix(1.0, smoothstep(0.18, 0.55, facing), near_k);
	if (card_r > keep || dist < 0.9 + card_r * 1.2) {   // ganze Karte weg (kein Rauschen); direkt vor den Augen auch
		discard;
	}
	// Tiefe in der Krone: innen dunkler, außen heller – gibt Volumen statt gleich heller Platten.
	float ao = mix(0.72, 1.0, smoothstep(0.25, 0.95, inner));
	// leichte Helligkeitsunterschiede je Blatt (aus der Textur), damit eine Karte nicht einfarbig wirkt
	float lum = dot(t.rgb, vec3(0.333));
	ALBEDO = t.rgb * tint.rgb * COLOR.rgb * ao * mix(0.85, 1.1, smoothstep(0.15, 0.6, lum));
	ALBEDO = mix(ALBEDO, hue * dot(ALBEDO, vec3(0.45, 0.7, 0.2)) * (1.35 + 0.5 * card_r), smoothstep(card_r * 0.5, card_r * 0.5 + 0.5, autumn) * 0.92);   // Herbst: gelb, orange, rot
	ALBEDO = mix(ALBEDO, vec3(0.92, 0.94, 0.98) * mix(0.8, 1.05, lum), scov * smoothstep(-0.1, 0.5, up_n + (card_r - 0.5) * 0.4));   // Schnee auf der Krone
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = mix(0.97, 0.5, smoothstep(0.12, 0.42, facing));
	ROUGHNESS = 0.85;
	BACKLIGHT = vec3(0.32, 0.38, 0.18);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;   // Rückseite gleich hell wie die Vorderseite
	}
}
