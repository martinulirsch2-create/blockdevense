shader_type spatial;
// Teichwasser: sanfte Wellen, bewegte Lichtreflexe, am Rand heller Schaum, von der Seite spiegelnder (Fresnel).
// Schaum steckt in der Vertexfarbe (rot = Nähe zum Ufer), damit kein Tiefenbild nötig ist (läuft auch mit GL Compatibility).
render_mode blend_mix, cull_disabled, specular_schlick_ggx, depth_draw_opaque;

uniform vec3 deep_color : source_color = vec3(0.04, 0.17, 0.3);
uniform vec3 shallow_color : source_color = vec3(0.12, 0.4, 0.46);
uniform vec3 sky_color : source_color = vec3(0.55, 0.7, 0.9);
uniform float night = 0.0;
uniform sampler2D live_mask : filter_nearest, repeat_disable, hint_default_black;   // hier zeichnet das lebendige Wasser
uniform float live_on = 0.0;
uniform float world_half = 336.0;
uniform float world_size = 672.0;
global uniform float winter;
#include "res://shaders/lake_ice.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/water_mirror.gdshaderinc"
#include "res://shaders/water_look.gdshaderinc"
#include "res://shaders/rain_rings.gdshaderinc"
uniform float rain = 0.0;
uniform float view_end = 9999.0;   // Sichtweite: davor läuft das Meer in den Dunst aus

varying vec3 wpos;
varying float shore;
varying vec2 flow;
varying float sea;   // Meer (Vertexfarbe 0,1,0,1): tiefer und fast undurchsichtig, der Grund schimmert nicht eckig durch   // Bach: Fließrichtung (Seen: 0)

// ohne sin(): bleibt auch weit draußen (Meer am Weltrand, |x| > 300) fein statt streifig
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// Eisschollen: Vieleckmuster der Kantenlänge g. x = Abstand zur Bruchkante (m), y = Zufall je Scholle, z = Eisdichte an ihrer Mitte
float ice_amount(vec2 c) {   // außerhalb der Karte weiter wie am Rand, aber mit dem Abstand zur Insel dünner
	float out_d = max(max(abs(c.x), abs(c.y)) - season_half + 6.0, 0.0);
	vec2 w = (vec2(noise(c * 0.02 + 5.0), noise(c * 0.02 + 31.0)) - 0.5) * min(out_d, 120.0) * 1.6;   // sonst zieht der Kartenrand gerade Streifen
	float lim = season_half - 6.0;
	return season_cover(clamp(c + w, vec2(-lim), vec2(lim))).x * mix(0.35, 1.0, smoothstep(0.25, 0.6, noise(c * 0.045 + 11.0))) * (1.0 - 0.96 * smoothstep(8.0, 170.0, out_d + (noise(c * 0.03) - 0.5) * 60.0));
}
vec3 floe(vec2 p, float g) {
	vec2 q = p / g;
	vec2 i = floor(q);
	float d1 = 9.0;
	vec2 c1 = vec2(0.0);
	vec2 id = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 n = i + vec2(float(x), float(y));
			vec2 c = n + 0.5 + (vec2(hash(n), hash(n + 57.3)) - 0.5) * 0.8;
			float d = distance(q, c);
			if (d < d1) { d1 = d; c1 = c; id = n; }
		}
	}
	float e = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 n = id + vec2(float(x), float(y));
			vec2 c = n + 0.5 + (vec2(hash(n), hash(n + 57.3)) - 0.5) * 0.8;
			if (x != 0 || y != 0) { e = min(e, dot((c1 + c) * 0.5 - q, normalize(c - c1))); }
		}
	}
	return vec3(e * g, hash(id + 13.7), ice_amount(c1 * g));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shore = COLOR.r;
	sea = (COLOR.a > 0.99 && COLOR.g > 0.99 && COLOR.b < 0.01) ? 1.0 : 0.0;
	flow = (COLOR.gb * 2.0 - 1.0) * (1.0 - COLOR.a);
	VERTEX.y += (sin(wpos.x * 1.3 + TIME * 1.4) + cos(wpos.z * 1.1 + TIME * 1.1)) * 0.025 * (1.0 - winter);   // Eis wogt nicht
}

void fragment() {
	if (live_on > 0.5 && texture(live_mask, (wpos.xz + world_half) / world_size).r > 0.5) {
		discard;
	}
	float t = TIME;
	// Bach: Wellenmuster treibt mit der Strömung. Zwei Phasen, die sich abwechselnd zurücksetzen – sonst
	// zieht sich das Muster überall dort mit der Zeit in Streifen, wo sich die Fließrichtung ändert (Mündung, Kurven).
	vec3 view_w = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float foot = length(VERTEX) * 0.0012 / max(abs(view_w.y), 0.12);
	vec3 wf;
	float streak = 0.0;   // Strömung: Schaumfäden, die mit dem Bach treiben
	if (dot(flow, flow) < 0.0004) {
		wf = wave_field(wpos.xz, t, foot);
	} else {
		float p0 = fract(t * 0.4);
		float p1 = fract(t * 0.4 + 0.5);
		float m = abs(p0 * 2.0 - 1.0);   // 0: Phase 0 frisch, 1: Phase 1 frisch
		vec2 w0 = wpos.xz - flow * p0 * 2.75;
		vec2 w1 = wpos.xz - flow * p1 * 2.75 + vec2(3.7, 1.3);
		wf = mix(wave_field(w0, t, foot), wave_field(w1, t, foot), m);
		float r0 = 1.0 - abs(noise(w0 * 2.1 + noise(w0 * 0.9) * 2.0) * 2.0 - 1.0);
		float r1 = 1.0 - abs(noise(w1 * 2.1 + noise(w1 * 0.9) * 2.0) * 2.0 - 1.0);
		float br = noise(wpos.xz * 9.0 + t * 0.4);
		streak = mix(smoothstep(0.9, 1.0, r0), smoothstep(0.9, 1.0, r1), m) * smoothstep(0.3, 0.7, br) * smoothstep(0.05, 0.4, length(flow)) * (1.0 - smoothstep(18.0, 55.0, length(VERTEX)));   // von weitem nur Körner
	}
	float h = wf.x;
	float rough = mix(0.13, 0.2, max(sea, min(1.0, length(flow)))) * mix(0.55, 1.3, noise(wpos.xz * 0.06 + t * 0.03));   // Böen: hier glatt, dort gekräuselt
	vec3 n = normalize(vec3(-wf.y * rough, 1.0, -wf.z * rough));
	if (rain > 0.05 && length(VERTEX) < 30.0) {   // Regentropfen
		vec2 rg = rain_rings(wpos.xz, t) * rain * (1.0 - smoothstep(15.0, 30.0, length(VERTEX)));
		n = normalize(n + vec3(rg.x, 0.0, rg.y) * 0.5);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// echte Wasserdicke bis zum Grund (Tiefenbild), auf senkrechte Tiefe umgerechnet
	float zb = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 qb = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zb, 1.0);
	float thick = max(0.0, length(qb.xyz / qb.w) - length(VERTEX));
	float real = thick * clamp(abs((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).y), 0.08, 1.0);
	float vert = mix(real, 3.0, sea);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 water = mix(shallow_color, deep_color, 1.0 - exp(-vert * 2.6));
	water = mix(water, shallow_color, h * 0.22);
	water = mix(water, sky_color * 0.8, fres * 0.3);
	// Schaumkranz am Ufer, flackert mit den Wellen
	// (nach echter Wassertiefe: folgt der Uferlinie statt den Kacheln), dazu eine zweite Linie, die mit der Welle ausläuft
	float grain = noise(wpos.xz * 7.0 + vec2(t * 0.3, -t * 0.2)) * 0.6 + noise(wpos.xz * 15.0 - t * 0.35) * 0.4;
	float swash = 0.045 + 0.02 * sin(t * 1.1 + noise(wpos.xz * 0.5) * 9.0);
	float edge = 1.0 - smoothstep(0.0, swash, vert);
	float line = smoothstep(0.035, 0.0, abs(vert - swash * 2.2)) * smoothstep(0.45, 0.7, noise(wpos.xz * 1.4 + 3.0));
	float foam = clamp(smoothstep(0.35, 0.75, grain + edge * 0.45) * edge * 0.6 + smoothstep(0.45, 0.75, grain) * line * 0.35, 0.0, 1.0);
	// Strömung sichtbar: helle Schlieren ziehen mit dem Bach
	foam = max(foam, streak * 0.4 * smoothstep(0.02, 0.1, vert));
	if (sea > 0.5) {   // Brandung: Wellenkämme laufen auf den Strand zu und brechen im Flachen, am Saum leckt das Wasser hoch
		float run = real * 0.55 + t * 0.13 + noise(wpos.xz * 0.11) * 1.3;
		float f = fract(run);
		float crest = smoothstep(0.0, 0.05, f) * exp(-f * 5.5) * (1.0 - smoothstep(0.5, 2.3, real));
		float lick = 1.0 - smoothstep(0.0, 0.12 + 0.07 * sin(t * 0.8 + noise(wpos.xz * 0.3) * 8.0), real);
		foam = clamp(smoothstep(0.3, 0.62, grain + crest * 0.7 - 0.25) * crest * 1.5 + lick * smoothstep(0.2, 0.6, grain + 0.15), 0.0, 1.0) * (1.0 - winter * 0.5);
		water = mix(vec3(0.2, 0.55, 0.55), water, smoothstep(0.1, 2.4, real));
	}
	vec4 th = water_through(SCREEN_UV, VERTEX, (VIEW_MATRIX * vec4(n.x, 0.0, n.z, 0.0)).xy * 0.4, real, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, t, night);
	bool below = view_w.y < 0.0;   // Blick von unten gegen die Fläche
	float clear = below ? 0.0 : mix(1.0, 1.0 - smoothstep(0.0, 1.9, real), sea);
	water *= 1.0 - th.a * 0.85 * clear;
	EMISSION = th.rgb * clear * (1.0 - foam) * (1.0 - fres * 0.75);
	water = mix(water, vec3(0.88, 0.94, 0.96), foam);
	ALBEDO = water * mix(0.8, 0.3, night);
	ROUGHNESS = mix(0.04, 0.5, foam);
	SPECULAR = 0.65;
	ALPHA = smoothstep(0.0, 0.05, vert);
	ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.8, 0.92, 1.0), sea * 0.5);
	ALPHA = mix(ALPHA, smoothstep(0.0, 0.05, real), sea);
	if (below) {   // steil nach oben sieht man hinaus, flach spiegelt die Fläche das Dunkel
		float out_k = smoothstep(0.55, 0.8, abs(dot(n, view_w)));
		ALBEDO = mix(vec3(0.05, 0.2, 0.24), vec3(0.4, 0.62, 0.66), out_k * 0.6 + h * 0.3) * mix(0.8, 0.25, night);
		ALPHA = mix(0.95, 0.35, out_k);
		ROUGHNESS = 0.6;
	}
	// Winter: Eis (nicht in der Wüste) – hell, matt, mit Rissen
	float ice = smoothstep(0.4, 0.6, season_cover(wpos.xz).x);   // Winter: wo der Schnee hingewandert ist
	if (mirror > 0.5 && !below && ice < 0.5) {   // Hoch: Bäume und Ufer spiegeln sich, je flacher der Blick, desto klarer
		vec4 mr = water_mirror(VERTEX, normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.55)), PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		float mk = mr.a * clamp(0.12 + fres * 1.3, 0.0, 0.75) * (1.0 - foam);
		EMISSION = mix(EMISSION, mr.rgb, mk);
		ALBEDO *= 1.0 - mk;
		SPECULAR *= 1.0 - mk;
		ALPHA = max(ALPHA, mk);
	}
	if (sea > 0.5) {
		ice = 0.0;
		float near_ice = ice_amount(wpos.xz);
		if (near_ice > 0.02 || ice_amount(wpos.xz + vec2(9.0, 0.0)) + ice_amount(wpos.xz - vec2(9.0, 0.0)) + ice_amount(wpos.xz + vec2(0.0, 9.0)) + ice_amount(wpos.xz - vec2(0.0, 9.0)) > 0.02) {
			vec2 q = wpos.xz + (vec2(noise(wpos.xz * 0.6), noise(wpos.xz * 0.6 + 40.0)) - 0.5) * 1.6 + vec2(sin(t * 0.11), cos(t * 0.09)) * 0.25;   // zackige Kanten, treibt sacht
			vec3 big = floe(q, 11.0);
			vec3 small = floe(q + 70.0, 3.2);
			float eb = step(big.y * 0.8 + 0.12, big.z) * (big.x - 0.05 - 1.3 * (1.0 - big.z) * (0.4 + big.y));   // > 0: auf der Scholle
			float es = step(small.y * 0.9 + 0.1, small.z) * (small.x - 0.04 - 0.35 * (1.0 - small.z));
			float ed = max(eb == 0.0 ? -9.0 : eb, es == 0.0 ? -9.0 : es);
			ice = smoothstep(0.0, 0.07, ed);
			float under = smoothstep(-0.5, 0.0, ed) * (1.0 - ice);   // Fuß der Scholle schimmert türkis durchs Wasser
			ALBEDO = mix(ALBEDO, vec3(0.1, 0.42, 0.46) * mix(1.0, 0.3, night), under * 0.7);
			float rnd = eb > 0.0 ? big.y : small.y;
			float snow = smoothstep(0.35, 0.62, noise(wpos.xz * 0.13 + rnd * 9.0) * 0.6 + noise(wpos.xz * 0.6) * 0.4 + (rnd - 0.5) * 0.3) * smoothstep(0.05, 0.5, ed);
			float vein = 1.0 - smoothstep(0.0, 0.05, abs(noise(wpos.xz * 0.35 + noise(wpos.xz * 1.7) * 0.5) - 0.5));   // feine Risse im blanken Eis
			vec3 bare = mix(vec3(0.09, 0.25, 0.34), vec3(0.2, 0.38, 0.46), noise(wpos.xz * 0.8)) + vein * 0.16;
			vec3 icec = mix(bare, vec3(0.6, 0.65, 0.7) * (0.8 + 0.2 * noise(wpos.xz * 2.3)), snow);
			icec = mix(icec, vec3(0.66, 0.74, 0.78), (1.0 - smoothstep(0.07, 0.2, ed)) * 0.6);   // aufgeworfener, bereifter Rand
			ALBEDO = mix(ALBEDO, icec * mix(1.0, 0.35, night), ice);
			vec3 nup = normalize((VIEW_MATRIX * vec4((noise(wpos.xz * 1.9) - 0.5) * 0.3, 1.0, (noise(wpos.xz * 1.9 + 20.0) - 0.5) * 0.3, 0.0)).xyz);
			NORMAL = normalize(mix(NORMAL, nup, ice));
			ROUGHNESS = mix(ROUGHNESS, mix(0.18, 0.85, snow), ice);
			SPECULAR = mix(SPECULAR, 0.4, ice);
			ALPHA = mix(ALPHA, smoothstep(0.0, 0.1, real), ice);
			EMISSION *= 1.0 - ice;
		}
	} else if (ice > 0.01) {
		vec2 bump;
		vec4 li = lake_ice(wpos.xz, normalize(wpos - CAMERA_POSITION_WORLD), length(VERTEX), bump);
		ALBEDO = mix(ALBEDO, li.rgb * mix(1.0, 0.35, night), ice);
		NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * vec4(-bump.x, 1.0, -bump.y, 0.0)).xyz), ice));
		ROUGHNESS = mix(ROUGHNESS, li.a, ice);
		ALPHA = mix(ALPHA, 0.96, ice);
		EMISSION *= 1.0 - ice;
	}
	ALPHA *= 1.0 - sea * smoothstep(0.45, 0.97, length(VERTEX) / view_end);
}
