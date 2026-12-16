shader_type spatial;
// Grashalme und Blumen: wiegen sich im Wind (Spitzen mehr als der Fuß), unten dunkler, oben heller.
// Der Wind kommt einheitlich aus einer Richtung, Böen wandern als Wellen übers Feld.
render_mode cull_disabled, specular_disabled;

uniform float wind = 0.3;        // 0 ruhig ... 1 Sturm (weather_k)
uniform float wind_time = 0.0;
uniform float lift = 0.0;        // Höhe des Mesh-Ursprungs über dem Boden (Blüten, Stiele)
uniform float height = 0.45;     // ab dieser Höhe voller Ausschlag
uniform float shade = 1.0;       // 1: Halme unten dunkel, 0: gleichmäßig (Blüten)

varying float hgt;
varying float wk;   // Winter an dieser Stelle (zur Wüste hin weniger)
global uniform float winter;
// Füße der Spieler (xyz, y = Fußhöhe): Halme in der Nähe biegen sich seitlich weg
global uniform vec4 grass_push_0;
global uniform vec4 grass_push_1;
global uniform vec4 grass_push_2;
global uniform vec4 grass_push_3;

vec3 step_aside(vec3 base, vec4 f) {
	vec2 d = base.xz - f.xz;
	float dist = length(d);
	const float R = 0.85;   // so weit drückt ein Spieler das Gras weg
	if (dist > R || abs(base.y - f.y) > 1.2) {
		return vec3(0.0);
	}
	float k = 1.0 - dist / R;
	k = k * k * (3.0 - 2.0 * k);
	vec2 dir = dist > 0.01 ? d / dist : vec2(1.0, 0.0);
	return vec3(dir.x * 0.42, -0.3, dir.y * 0.42) * k;
}
global uniform float autumn;
#include "res://shaders/season.gdshaderinc"

// Bodenart wie im Geländeshader: Halme/Blumen nur dort, wo der Boden wirklich Gras zeigt (nicht auf Erde, Kies, Pfad, Laub ...)
#include "res://shaders/ground_tile.gdshaderinc"
uniform float ground_check = 0.0;   // 1, sobald die Bodenkarten gesetzt sind

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float base_y = base.y;
	hgt = clamp((wp.y - base_y + lift) / height, 0.0, 1.0);
	float t = wind_time;   // vom Spiel aufsummiert: Windänderungen ohne Phasensprung
	vec2 dir = normalize(vec2(0.85, 0.45));
	float gust = sin(dot(wp.xz, dir) * 0.18 - t * 0.9) * 0.5 + 0.5;          // Böe wandert übers Feld
	float flutter = sin(t * 2.7 + wp.x * 1.7 + wp.z * 1.3) * 0.3;
	float amt = (0.04 + wind * 0.16) * (0.4 + gust * 0.9 + flutter) * hgt * hgt;
	vec3 push = vec3(dir.x, 0.0, dir.y) * amt;
	push.y = -amt * 0.35;   // beim Biegen etwas tiefer
	// Spieler laufen durch: Halme (nach oben hin stärker) weichen zur Seite und ducken sich
	vec3 aside = step_aside(base, grass_push_0) + step_aside(base, grass_push_1) + step_aside(base, grass_push_2) + step_aside(base, grass_push_3);
	push += aside * hgt;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
	// Winter: die meisten Halme liegen unter dem Schnee, der Rest ist niedrig und bereift; am Wüstenrand bleibt das trockene Gras
	// Schnee- oder Wüstengrenze ist hergewandert: Halme verschwinden unter Schnee bzw. im Sand, der Rest ist bereift/dürr
	vec2 sc = season_cover(base.xz);
	wk = sc.x;
	if (fract(sin(dot(floor(base.xz * 3.0), vec2(12.9898, 78.233))) * 43758.5453) < max(wk * 0.85, sc.y * 0.9)) {
		VERTEX = vec3(0.0);
	}
	VERTEX.y *= 1.0 - wk * 0.5;
	if (ground_check > 0.5) {
		float wet = 0.0;
		if (abs(ground_tile(vec3(0.0, 1.0, 0.0), base.xz, wet) - t_grass) > 0.5) {
			VERTEX = vec3(0.0);   // kein Gras hier: alle Ecken auf einen Punkt, der Halm verschwindet
		}
	}
}

void fragment() {
	vec3 col = COLOR.rgb;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	col = col * col;   // Vulkan: Halmfarben wirkten blass (Farbraum); quadrieren ≈ sRGB → linear
#endif
	float k = mix(1.0, mix(0.5, 1.18, hgt), shade);
	ALBEDO = col * k;
	if (shade < 0.5) {
		// Blüte: innen etwas dunkler, außen hell; die Mitte (UV.x = 1) gelb-braun
		ALBEDO = col * mix(0.72, 1.12, UV.y);
		ALBEDO = mix(ALBEDO, vec3(0.92, 0.68, 0.12), UV.x);
	}
	ALBEDO = mix(ALBEDO, ALBEDO * vec3(1.25, 0.95, 0.5), autumn * 0.6);   // Herbst: gelb-braun
	ALBEDO = mix(ALBEDO, vec3(0.82, 0.86, 0.9) * (0.7 + 0.3 * hgt), wk * 0.75);   // Winter: bereift
	ROUGHNESS = 0.9;
	// leicht durchscheinend wirken: Rückseite nicht schwarz
	BACKLIGHT = vec3(0.25) * col;
}
