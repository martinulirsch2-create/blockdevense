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
#include "res://shaders/season.gdshaderinc"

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
float waves(vec2 p, float t) {
	return noise(p * 0.9 + vec2(t * 0.35, t * 0.2)) * 0.55 + noise(p * 2.3 - vec2(t * 0.5, -t * 0.3)) * 0.3 + noise(p * 5.1 + vec2(t * 0.9, t * 0.7)) * 0.15;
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
	float e = 0.08;
	float h;
	float hx;
	float hz;
	if (dot(flow, flow) < 0.0004) {
		h = waves(wpos.xz, t);
		hx = waves(wpos.xz + vec2(e, 0.0), t);
		hz = waves(wpos.xz + vec2(0.0, e), t);
	} else {
		float p0 = fract(t * 0.4);
		float p1 = fract(t * 0.4 + 0.5);
		float m = abs(p0 * 2.0 - 1.0);   // 0: Phase 0 frisch, 1: Phase 1 frisch
		vec2 w0 = wpos.xz - flow * p0 * 2.75;
		vec2 w1 = wpos.xz - flow * p1 * 2.75 + vec2(3.7, 1.3);
		h = mix(waves(w0, t), waves(w1, t), m);
		hx = mix(waves(w0 + vec2(e, 0.0), t), waves(w1 + vec2(e, 0.0), t), m);
		hz = mix(waves(w0 + vec2(0.0, e), t), waves(w1 + vec2(0.0, e), t), m);
	}
	vec3 n = normalize(vec3((h - hx) * 2.2, 1.0, (h - hz) * 2.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 water = mix(deep_color, shallow_color, shore * 0.35 + h * 0.25);
	water = mix(water, sky_color * 0.8, fres * 0.3);
	// Schaumkranz am Ufer, flackert mit den Wellen
	float foam = smoothstep(0.78, 1.0, shore + (noise(wpos.xz * 3.0 + t * 0.6) - 0.5) * 0.35);
	foam *= 0.25;   // nur ein Hauch, sonst leuchten die eckigen Randkacheln weiß
	water = mix(water, vec3(0.88, 0.94, 0.96), foam * 0.6);
	ALBEDO = water * mix(0.8, 0.3, night);
	ROUGHNESS = mix(0.04, 0.5, foam);
	SPECULAR = 0.65;
	ALPHA = clamp(0.72 + fres * 0.25 + foam * 0.2, 0.0, 0.97);
	ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.8, 0.92, 1.0), sea * 0.5);
	ALPHA = mix(ALPHA, 0.96, sea);
	// Winter: Eis (nicht in der Wüste) – hell, matt, mit Rissen
	float ice = smoothstep(0.4, 0.6, season_cover(wpos.xz).x);   // Winter: wo der Schnee hingewandert ist
	if (ice > 0.01) {
		float crack = smoothstep(0.47, 0.5, noise(wpos.xz * 0.9)) * (1.0 - smoothstep(0.5, 0.53, noise(wpos.xz * 0.9)));
		vec3 icec = mix(vec3(0.62, 0.76, 0.86), vec3(0.86, 0.92, 0.97), noise(wpos.xz * 0.35)) * (1.0 - crack * 0.35);
		ALBEDO = mix(ALBEDO, icec * mix(1.0, 0.35, night), ice);
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, ice));
		ROUGHNESS = mix(ROUGHNESS, 0.25, ice);
		ALPHA = mix(ALPHA, 0.96, ice);
	}
}
