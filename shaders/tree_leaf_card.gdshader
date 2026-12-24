shader_type spatial;
// Laubkarten der Laubbäume (Birke): wie das Standardmaterial (ausgestanzt, beidseitig, Licht scheint durch),
// dazu Jahreszeit: im Herbst gelb-orange, wo der Winter hingewandert ist kahl (Blätter fallen nach und nach).
render_mode cull_disabled;
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/autumn.gdshaderinc"
global uniform float autumn;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float evergreen = 0.0;   // Fichte: behält ihre Nadeln, trägt Schnee
uniform float snow = 0.0;        // Schneegebiet
varying float scov;
varying vec3 hue;
varying float up_y;
varying float rnd;
varying vec3 nv;

void vertex() {
	up_y = NORMAL.y;
	nv = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	scov = season_cover(o.xz).x;
	hue = autumn_hue(o.xz);
	rnd = fract(sin(dot(floor(VERTEX * 3.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void fragment() {
	vec4 t = texture(albedo_tex, UV) * albedo;
	t.rgb *= COLOR.rgb;   // Krone innen dunkler, jeder Zweig etwas anders
	t.a *= 1.0 + textureQueryLod(albedo_tex, UV).x * (0.3 - 0.12 * evergreen);   // weit weg blieben sonst nur Löcher
	if (t.a < 0.45 || rnd < (scov * 1.1 - 0.05) * (1.0 - evergreen)) {
		discard;
	}
	ALBEDO = mix(t.rgb, hue * dot(t.rgb, vec3(0.45, 0.7, 0.2)) * (1.35 + 0.5 * rnd), smoothstep(rnd * 0.5, rnd * 0.5 + 0.5, autumn) * 0.92 * (1.0 - evergreen));
	ALBEDO = mix(ALBEDO, vec3(0.9, 0.93, 0.98), evergreen * max(snow, scov) * smoothstep(0.1, 0.75, up_y + (rnd - 0.5) * 0.5 + (t.g - 0.3) * 0.8) * 0.9);
	ROUGHNESS = 0.9;
	NORMAL = normalize(nv);   // auch auf der Rückseite: die Krone wird als Ganzes beleuchtet, nicht je Karte
	SPECULAR = 0.12;   // matter: am Kronenrand spiegelte sonst der Himmel und die Blätter wurden weiß
	BACKLIGHT = ALBEDO * vec3(0.75, 0.85, 0.4);   // durchscheinendes Licht hat die Farbe des Blatts
}
