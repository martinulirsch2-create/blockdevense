// Grashalme und Blumen: wiegen sich im Wind (Spitzen mehr als der Fuß), unten dunkler, oben heller.
// Der Wind kommt einheitlich aus einer Richtung, Böen wandern als Wellen übers Feld.
render_mode cull_disabled, specular_disabled;
#ifdef BLOSSOM
uniform sampler2D blossom_tex : source_color, filter_linear_mipmap, repeat_disable;   // assets/textures/blossoms.png (tools/make_blossoms.py)
#endif

uniform float wind = 0.3;        // 0 ruhig ... 1 Sturm (weather_k)
uniform float wind_time = 0.0;
uniform float lift = 0.0;        // Höhe des Mesh-Ursprungs über dem Boden (Blüten, Stiele)
uniform float height = 0.45;     // ab dieser Höhe voller Ausschlag
uniform float shade = 1.0;       // 1: Halme unten dunkel, 0: gleichmäßig (Blüten)
uniform float uv2h = 0.0;        // 1: Höhe entlang des Halms steht in UV2.x (Blender-Modelle grass_tuft_*, flower_*)
uniform float square = 1.0;      // 1: Farbe quadrieren (sRGB-Tönung je Büschel), 0: Vertexfarbe ist schon linear (Blumen aus Blender)
uniform vec2 fade = vec2(100000.0, 100001.0);   // ab fade.x sinkt das Gras weich in den Boden, bei fade.y ist es weg (dort malt der Boden es)
// Niedertrampeln mit Zurückfedern (scripts/grass_trample.gd): je Feld Zeitpunkt, Gehrichtung, Fußhöhe
global uniform sampler2D trample_tex : filter_nearest;
global uniform vec4 trample_area;   // Ecke x, Ecke z, Kantenlänge (m), jetzige Uhrzeit; Kantenlänge 0 = aus
#include "res://shaders/cloud_shadow.gdshaderinc"
global uniform vec4 sun_glow;   // Richtung zur Sonne (Welt) und Stärke: Gegenlicht scheint durch die Halme
varying vec3 wpos;
#ifdef CARDS
// Gras-Karten: wenige senkrechte Flächen, auf die der Shader in drei Schichten viele spitze Halme zeichnet
// (der Rest der Fläche wird verworfen). Ein Rasen aus ~18 Dreiecken je Stück statt hunderten.
varying float cseed;
varying float tuft;   // 1: einzeln stehendes Büschel (Wegrand, Strand): Halme werden nach außen kürzer, sonst sieht es aus wie ein Heckenstück
uniform float far_card = 0.0;   // 1: Ferngras, fertig gemaltes Bild statt gerechneter Halme (tools/make_grass_far.py)
uniform vec2 fade_in = vec2(-2.0, -1.0);   // Ferngras wächst zwischen diesen Abständen hoch, während das nahe Gras versinkt
uniform sampler2D far_tex : filter_linear_mipmap, repeat_enable;
float h1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
bool card_blades(vec2 uv, float seed, out float v, out float hue) {
	const float N[3] = float[](11.0, 17.0, 25.0);   // Halme je Fläche und Schicht
	float off = uv.x * 2.0 - 1.0;
	float rim = 1.0 - mix(0.5 * off * off, 0.95, tuft) * off * off;   // auch in der Wiese keine senkrechten Kartenkanten
	for (int l = 0; l < 3; l++) {
		float x = uv.x * N[l];
		float c0 = floor(x);
		float aa = fwidth(x) * 0.55;   // in der Ferne breiter: dünne Halme flimmern nicht weg
		for (int k = -1; k <= 1; k++) {
			float c = c0 + float(k);
			float s = c * 1.37 + float(l) * 91.7 + seed;
			float bh = mix(0.45, 1.0, h1(s)) * rim;
			float foot = h1(s + 21.7) * 0.13;   // jeder Halm beginnt auf eigener Höhe und unten schmal: sonst endet das Büschel in einer geraden, dunklen Kante
			if (uv.y > bh || uv.y < foot) { continue; }
			float tt = uv.y / bh;
			float cx = c + 0.5 + (h1(s + 3.1) - 0.5) * 0.5 + (h1(s + 7.7) - 0.5) * 1.8 * tt * tt;   // nach oben zur Seite gebogen
			float w = mix(0.17, 0.32, h1(s + 5.3)) * (1.0 - tt) * mix(0.3, 1.0, smoothstep(foot, foot + 0.3, uv.y)) + aa;
			if (abs(x - cx) < w) {
				hue = h1(s + 13.3);
				v = mix(0.78, 1.12, h1(s + 9.9)) * (0.66 + 0.17 * float(l));   // hintere Schicht etwas dunkler: Tiefe
				return true;
			}
		}
	}
	return false;
}
#endif

varying float hgt;
varying float glow_k;   // Stärke des Gegenlicht-Glühens (im Fragment berechnet, im Licht mit Schatten angewandt)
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
uniform float wild = 0.0;   // 1: Farn und Kräuter wachsen auch auf Moos und Laub
varying vec3 gtint;   // Farbe nach Ort: trockene und saftige Flecken wie der Boden darunter
uniform sampler2D gap : filter_linear, repeat_disable, hint_default_black;   // Zellen ohne Gras (world.gd _grass_gap)
uniform float ground_check = 0.0;   // 1, sobald die Bodenkarten gesetzt sind

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float base_y = base.y;
	hgt = uv2h > 0.5 ? UV2.x : clamp((wp.y - base_y + lift) / height, 0.0, 1.0);
	wpos = wp;
#ifdef CARDS
	tuft = 0.0;
	cseed = fract(base.x * 0.137 + base.z * 0.291) * 300.0;
#endif
	float t = wind_time;   // vom Spiel aufsummiert: Windänderungen ohne Phasensprung
	vec2 dir = normalize(vec2(0.85, 0.45));
	float gust = sin(dot(wp.xz, dir) * 0.18 - t * 0.9) * 0.5 + 0.5;          // Böe wandert übers Feld
	float flutter = sin(t * 2.7 + wp.x * 1.7 + wp.z * 1.3) * 0.3;
	float amt = (0.04 + wind * 0.16) * (0.4 + gust * 0.9 + flutter) * hgt * hgt;
	vec3 push = vec3(dir.x, 0.0, dir.y) * amt;
	push.y = -amt * 0.35;   // beim Biegen etwas tiefer
	// Spieler laufen durch: Halme (nach oben hin stärker) weichen zur Seite und ducken sich
	if (trample_area.z > 0.0) {
		// niedergetreten: erst flach in Gehrichtung, nach ~0,8 s federt der Halm mit leichtem Überschwingen zurück
		vec2 tuv = (base.xz - trample_area.xy) / trample_area.z;
		if (tuv.x > 0.0 && tuv.y > 0.0 && tuv.x < 1.0 && tuv.y < 1.0) {
			vec4 tr = texture(trample_tex, tuv);
			float age = trample_area.w - tr.r;
			if (age >= 0.0 && age < 6.0 && abs(base.y - tr.a) < 1.3) {
				float a2 = max(age - 0.8, 0.0);
				float k = exp(-a2 * 1.3) * cos(a2 * 2.6);   // 1 = flach, darunter federt er zurück (leicht über die Ruhelage)
				vec2 d = tr.gb;
				push += vec3(d.x * 0.55, -0.42, d.y * 0.55) * k * hgt;
				push.xz *= 1.0 - max(k, 0.0) * 0.6;   // niedergedrückt wiegt er kaum im Wind
			}
		}
	} else {
		vec3 aside = step_aside(base, grass_push_0) + step_aside(base, grass_push_1) + step_aside(base, grass_push_2) + step_aside(base, grass_push_3);
		push += aside * hgt;
	}
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
	// Wuchshöhe wechselt in großen und kleinen Flecken; an Wegen, Ufern und um das Lager läuft die Wiese niedrig aus
	float dry = dry_patch(base.xz);
	if (uv2h > 0.5) {
		float hp = vnoise(base.xz * 0.085 + 4.0) * 0.65 + vnoise(base.xz * 0.45 + 9.0) * 0.35;
		float hk = mix(0.72, 1.45, smoothstep(0.2, 0.8, hp)) * (1.0 - 0.25 * dry);
		float edge = max(grass_edge(base.xz), 1.0 - smoothstep(10.0, 13.5, length(base.xz)));
#ifdef CARDS
		// Rand der Wiese (Feld ohne Gras oder andere Bodenart daneben): niedrig und rund, sonst steht dort eine geschnittene Hecke
		vec2 dv = base.xz - CAMERA_POSITION_WORLD.xz;
		for (int i = 0; i < 4; i++) {
			vec2 q = base.xz + vec2(i < 2 ? 0.65 : -0.65, (i & 1) == 0 ? 0.65 : -0.65);
			edge = max(edge, smoothstep(0.3, 0.95, texture(gap, (q + world_half) / world_size).r));
			if (ground_check > 0.5 && edge < 0.8 && dot(dv, dv) < 900.0) {
				float nw = 0.0;
				edge = max(edge, 0.8 * step(0.5, abs(ground_tile(vec3(0.0, 1.0, 0.0), q, nw) - t_grass)) * (1.0 - smoothstep(20.0, 30.0, length(dv))));
			}
		}
#endif
		VERTEX.xz *= mix(1.0, 0.5, edge * (1.0 - wild));   // im Ganzen kleiner: nur flachgedrückt lägen die Halme wie Sterne da
		VERTEX.y *= mix(hk, 0.4, edge * (1.0 - wild));
#ifdef CARDS
		tuft = edge;
#endif
	}
	gtint = mix(vec3(0.95, 0.97, 1.1), vec3(1.55, 1.06, 0.62), dry) * (0.84 + 0.3 * vnoise(base.xz * 0.27 + 2.0));
	// weich ein- und ausblenden: je Stück nach Abstand zur Kamera flacher, statt am Sichtweitenrand aufzuploppen
	float fd = 1.0 - smoothstep(fade.x, fade.y, length(base - CAMERA_POSITION_WORLD));
#ifdef CARDS
	fd *= smoothstep(fade_in.x, fade_in.y, length(base - CAMERA_POSITION_WORLD));
#endif
	VERTEX.y *= fd;
	if (fd <= 0.0) {
		VERTEX = vec3(0.0);
	}
	// Winter: die meisten Halme liegen unter dem Schnee, der Rest ist niedrig und bereift; am Wüstenrand bleibt das trockene Gras
	// Schnee- oder Wüstengrenze ist hergewandert: Halme verschwinden unter Schnee bzw. im Sand, der Rest ist bereift/dürr
	vec2 sc = season_cover(base.xz);
	wk = sc.x;
	if (fract(sin(dot(floor(base.xz * 3.0), vec2(12.9898, 78.233))) * 43758.5453) < max(wk * 0.85, sc.y * 0.9)) {
		VERTEX = vec3(0.0);
	}
	VERTEX.y *= 1.0 - wk * 0.5;
	if (max(abs(base.x), abs(base.z)) > world_half - 40.0) {   // Strand: Gras läuft in einzelnen, niedrigen Büscheln in den Sand aus statt an der Kachelkante
		float dune = smoothstep(1.65, 3.0, base_y + (vnoise(base.xz * 0.35 + 2.0) - 0.5) * 0.9);
		float roll = fract(sin(dot(base.xz, vec2(39.346, 11.135))) * 24634.63);
		VERTEX *= step(roll, dune * 1.25) * mix(0.45, 1.0, dune);
#ifdef CARDS
		tuft = max(tuft, 1.0 - dune * dune);
#endif
	}
	if (ground_check > 0.5) {
		float wet = 0.0;
		float gt = ground_tile(vec3(0.0, 1.0, 0.0), base.xz, wet);
		if (abs(gt - t_grass) > 0.5 && (wild < 0.5 || (abs(gt - t_moss) > 0.5 && abs(gt - t_leaf) > 0.5))) {
			VERTEX = vec3(0.0);   // kein Gras hier: alle Ecken auf einen Punkt, der Halm verschwindet
		}
	}
}

void fragment() {
	vec3 col = COLOR.rgb;
#ifdef BLOSSOM
	if (UV2.y > 0.5) {   // Blütenkopf: Foto-Blüte aus dem Atlas, Rand ausgestanzt
		vec4 bt = texture(blossom_tex, UV);
		if (bt.a < 0.5) {
			discard;
		}
		col = bt.rgb;
		if (wild > 0.5) {
			NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);   // Rückseiten der Wedel nicht von unten beleuchten: sie wären schwarz
		}
	}
#endif
#ifdef CARDS
	float bv;
	float hue = 0.5;
	if (far_card > 0.5) {
		vec2 fuv = vec2(UV.x + cseed * 0.37, 1.0 - UV.y);
		vec4 ft = texture(far_tex, fuv);
		if (ft.a * (1.0 + textureQueryLod(far_tex, fuv).x * 0.35) < 0.5) {   // kleiner gerechnete Stufen: Halme nicht ausdünnen
			discard;
		}
		bv = ft.r * 1.2;
	} else if (!card_blades(UV, cseed, bv, hue)) {
		discard;
	}
	col = mix(col, vec3(0.62, 0.58, 0.3), step(0.88, hue) * 0.55);   // einzelne strohige Halme
	col = mix(col, vec3(0.34, 0.52, 0.26), step(hue, 0.18) * 0.6);   // und bläulich-grüne
	col *= bv * mix(mix(0.6, 0.8, far_card), 1.0, sqrt(UV.y));   // Fernkarten kaum dunkel am Fuß: sonst Streifen wie gestapelte Scheiben
	// unten im Rasen dunkel (Eigenschatten), Spitzen hell
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.6));   // beleuchtet wie eine Wiese, nicht wie eine Wand
#endif
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if (square > 0.5) {
		col = col * col;   // Vulkan: Halmfarben wirkten blass (Farbraum); quadrieren ≈ sRGB → linear
	}
#endif
	if (shade > 0.5) {
		col *= gtint;
		col = mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 0.94) * vec3(0.6, 0.7, 0.56);   // sattes Wiesengrün: hellere Töne bleicht der Tonemapper zu Stroh aus
	}
	float k = mix(1.0, mix(0.5, 1.18, hgt), shade);
#ifdef CARDS
	k = mix(max(k, 0.62 + 0.3 * tuft), 0.9 + 0.12 * hgt, far_card);   // fern: Fuß und Spitze fast gleich hell, sonst hat jeder Hang Querstreifen
#endif
	ALBEDO = col * k;
	if (shade < 0.5) {
		// Blüte: innen etwas dunkler, außen hell; die Mitte (UV.x = 1) gelb-braun
		ALBEDO = col * mix(0.72, 1.12, UV.y);
		ALBEDO = mix(ALBEDO, vec3(0.92, 0.68, 0.12), UV.x);
	}
	ALBEDO = mix(ALBEDO, ALBEDO * vec3(1.7, 0.98, 0.5), autumn * 0.8);   // Herbst: gelb-braun
	ALBEDO = mix(ALBEDO, vec3(0.82, 0.86, 0.9) * (0.7 + 0.3 * hgt), wk * 0.75);   // Winter: bereift
	ROUGHNESS = mix(0.95, 0.6, hgt * shade);   // Spitzen glänzen leicht
	// Gegenlicht: die Sonne scheint warm durch Halme und Blüten, an den dünnen Spitzen am stärksten (Subsurface-Ersatz)
	BACKLIGHT = col * vec3(1.15, 1.0, 0.55) * mix(0.15, 0.5, hgt);
	float cs = cloud_shade(wpos.xz);
	ALBEDO *= 1.0 - cs * 0.45;
	BACKLIGHT *= 1.0 - cs;   // im Wolkenschatten scheint nichts durch
	glow_k = hgt * hgt * sun_glow.w * (1.0 - cs);
}

// Eigenes Licht, damit Gegenlicht und Glühen im Schatten (Hügel, Bäume, Häuser) wegfallen: vorher leuchtete
// das Gras als Emission auch dort, wo der Boden daneben im Schatten lag.
void light() {
	float nl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR * ATTENUATION / PI;
	DIFFUSE_LIGHT += clamp(nl, 0.0, 1.0) * lc;
	DIFFUSE_LIGHT += BACKLIGHT * clamp(-nl * 0.5 + 0.5, 0.0, 1.0) * lc;   // durchscheinend
	if (LIGHT_IS_DIRECTIONAL) {   // Richtung Sonne geschaut: dünne Spitzen glühen warm (Subsurface-Ersatz)
		float back = pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 5.0);
		DIFFUSE_LIGHT += vec3(1.2, 0.95, 0.4) * 4.0 * back * glow_k * ATTENUATION * LIGHT_COLOR / 1.15;
	}
}
