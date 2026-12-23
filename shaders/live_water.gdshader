shader_type spatial;
// Lebendiges Wasser (scripts/live_water.gd): die Höhe der Fläche kommt aus einem Bild je Kachel und gleitet zwischen zwei
// Rechenschritten weich. Farbe nach echter Wassertiefe (Tiefenbild), Schaum an Ufern, Stufen und in schneller Strömung.
render_mode blend_mix, cull_disabled, specular_schlick_ggx, depth_draw_opaque;

uniform sampler2D a : filter_linear, repeat_disable, hint_default_black;   // voriger Stand: R Höhe, G Tiefe, BA Strömung
uniform sampler2D b : filter_linear, repeat_disable, hint_default_black;   // neuer Stand
uniform float k = 1.0;
uniform vec3 deep_color : source_color = vec3(0.04, 0.17, 0.3);
uniform vec3 shallow_color : source_color = vec3(0.12, 0.4, 0.46);
uniform vec3 sky_color : source_color = vec3(0.55, 0.7, 0.9);
uniform float night = 0.0;
global uniform float winter;
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/water_mirror.gdshaderinc"
#include "res://shaders/rain_rings.gdshaderinc"
uniform float rain = 0.0;

varying vec3 wpos;
varying vec2 flow;
varying float deep;
varying vec3 up;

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
varying float fall;

vec4 cell(ivec2 c) {   // Rand von einem Feld
	c = clamp(c + 1, ivec2(0), ivec2(33));
	return mix(texelFetch(a, c, 0), texelFetch(b, c, 0), k);
}

void vertex() {
	ivec2 o = ivec2(UV + 0.5);
	vec4 me = cell(o);
	// Ecke = Mittel der vier Felder ringsum, aber nur, was etwa gleich hoch steht: Stufen bleiben Stufen
	ivec2 c = ivec2(VERTEX.xz + 0.5);
	vec4 s = vec4(0.0);
	float n = 0.0;
	for (int j = 0; j < 4; j++) {
		vec4 q = cell(c - ivec2(j & 1, j >> 1));
		if (abs(q.r - me.r) < 1.2) {
			s += q;
			n += 1.0;
		}
	}
	s = n > 0.0 ? s / n : me;
	// Neigung an der Ecke (nicht je Feld): benachbarte Felder teilen sie, die Fläche wirkt rund statt gekachelt
	float r00 = clamp(cell(c - ivec2(1, 1)).r - s.r, -0.6, 0.6);
	float r10 = clamp(cell(c - ivec2(0, 1)).r - s.r, -0.6, 0.6);
	float r01 = clamp(cell(c - ivec2(1, 0)).r - s.r, -0.6, 0.6);
	float r11 = clamp(cell(c).r - s.r, -0.6, 0.6);
	float hx = r10 + r11 - r00 - r01;
	float hz = r01 + r11 - r00 - r10;
	fall = 1.0 - abs(NORMAL.y);
	up = fall > 0.5 ? NORMAL : normalize(vec3(-hx, 2.0, -hz));
	NORMAL = up;
	deep = fall > 0.5 ? min(me.g, cell(ivec2(UV2 + 0.5)).g) : s.g;
	flow = s.ba;
	VERTEX.y = s.r;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float calm = smoothstep(0.05, 0.5, s.g) * (1.0 - winter);
	VERTEX.y += (sin(wpos.x * 1.3 + TIME * 1.4) + cos(wpos.z * 1.1 + TIME * 1.1)) * 0.025 * calm;
}

void fragment() {
	float t = TIME;
	float speed = length(flow);
	vec2 dir = flow * 0.55;
	float e = 0.08;
	// Muster treibt mit der Strömung, zwei Phasen wechseln sich ab (sonst Streifen in Kurven)
	float p0 = fract(t * 0.4);
	float p1 = fract(t * 0.4 + 0.5);
	float m = abs(p0 * 2.0 - 1.0);
	vec2 w0 = wpos.xz - dir * p0 * 2.75;
	vec2 w1 = wpos.xz - dir * p1 * 2.75 + vec2(3.7, 1.3);
	float h = mix(waves(w0, t), waves(w1, t), m);
	float hx = mix(waves(w0 + vec2(e, 0.0), t), waves(w1 + vec2(e, 0.0), t), m);
	float hz = mix(waves(w0 + vec2(0.0, e), t), waves(w1 + vec2(0.0, e), t), m);
	float rough = 2.2 + min(speed, 2.5) * 1.1;
	vec3 n = normalize(up + vec3((h - hx) * rough, 0.0, (h - hz) * rough));
	if (rain > 0.05 && length(VERTEX) < 30.0) {   // Regentropfen
		vec2 rg = rain_rings(wpos.xz, t) * rain * (1.0 - smoothstep(15.0, 30.0, length(VERTEX)));
		n = normalize(n + vec3(rg.x, 0.0, rg.y) * 0.5);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// echte Wasserdicke bis zum Grund entlang des Blicks, auf senkrechte Tiefe umgerechnet
	float z = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float thick = max(0.0, length(q.xyz / q.w) - length(VERTEX));
	vec3 view_w = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float vert = thick * clamp(abs(view_w.y), 0.08, 1.0);
	vec3 water = mix(shallow_color, deep_color, 1.0 - exp(-vert * 3.2));
	water = mix(water, shallow_color, h * 0.22);
	water = mix(water, sky_color * 0.8, fres * 0.3);
	// Schaum: schmaler, atmender Saum am Ufer; Weißwasser an Stufen und in Schnellen
	float edge = 1.0 - smoothstep(0.0, 0.09 + 0.05 * sin(t * 1.3 + noise(wpos.xz * 0.6) * 9.0), vert);
	float grain = mix(noise(w0 * 6.0), noise(w1 * 6.0), m) * 0.6 + mix(noise(w0 * 13.0), noise(w1 * 13.0), m) * 0.4;
	float steep = smoothstep(0.93, 0.72, up.y);
	float rapid = smoothstep(1.3, 3.0, speed) * 0.7 + steep;
	float foam = smoothstep(0.62, 0.9, grain + edge * 0.35) * edge * 0.7;
	foam = max(foam, smoothstep(0.72 - 0.42 * clamp(rapid, 0.0, 1.0), 0.95, grain) * clamp(rapid * 1.4, 0.0, 1.0) * 0.85);
	water = mix(water, vec3(0.88, 0.94, 0.96), foam);
	ALBEDO = water * mix(0.8, 0.3, night);
	ROUGHNESS = mix(0.04, 0.55, foam);
	SPECULAR = 0.65;
	float body = mix(0.4, 0.86, 1.0 - exp(-vert * 4.0));
	ALPHA = clamp(body + fres * 0.25 + foam * 0.35, 0.0, 0.97) * smoothstep(0.0, 0.035, vert) * smoothstep(0.0, 0.03, deep);
	if (fall > 0.5) {   // Wasserfall an einer Stufe
		float side = wpos.x + wpos.z;
		float st = noise(vec2(side * 5.0, wpos.y * 0.9 + t * 3.4)) * 0.6 + noise(vec2(side * 14.0, wpos.y * 1.7 + t * 5.0)) * 0.4;
		float white = smoothstep(0.35, 0.8, st);
		ALBEDO = mix(shallow_color * 1.3, vec3(0.9, 0.95, 0.97), white) * mix(0.9, 0.35, night);
		ROUGHNESS = 0.4;
		ALPHA = (0.6 + white * 0.35) * smoothstep(0.02, 0.1, deep);
	}
	float ice = smoothstep(0.4, 0.6, season_cover(wpos.xz).x);
	if (mirror > 0.5 && max(ice, fall) < 0.5) {   // Hoch: Bäume und Ufer spiegeln sich, je flacher der Blick, desto klarer
		vec4 mr = water_mirror(VERTEX, normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.55)), PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		float mk = mr.a * clamp(0.12 + fres * 1.3, 0.0, 0.75) * (1.0 - foam);
		EMISSION = mr.rgb * mk;
		ALBEDO *= 1.0 - mk;
		SPECULAR *= 1.0 - mk;
		ALPHA = max(ALPHA, mk);
	}
	if (ice > 0.01) {
		float c = noise(wpos.xz * 0.9);
		float crack = smoothstep(0.47, 0.5, c) * (1.0 - smoothstep(0.5, 0.53, c));
		vec3 icec = mix(vec3(0.62, 0.76, 0.86), vec3(0.86, 0.92, 0.97), noise(wpos.xz * 0.35)) * (1.0 - crack * 0.35);
		ALBEDO = mix(ALBEDO, icec * mix(1.0, 0.35, night), ice * 0.8);
		ROUGHNESS = mix(ROUGHNESS, 0.25, ice);
	}
}
