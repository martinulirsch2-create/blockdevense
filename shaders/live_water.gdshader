shader_type spatial;
// Lebendiges Wasser (scripts/live_water.gd): die Höhe der Fläche kommt aus einem Bild je Kachel und gleitet zwischen zwei
// Rechenschritten weich. Farbe nach echter Wassertiefe (Tiefenbild), Schaum an Ufern, Stufen und in schneller Strömung.
render_mode blend_mix, cull_disabled, specular_schlick_ggx, depth_draw_opaque;

uniform sampler2D state_old : filter_linear, repeat_disable, hint_default_black;   // voriger Stand: R Höhe, G Tiefe, BA Strömung
uniform sampler2D state_new : filter_linear, repeat_disable, hint_default_black;   // neuer Stand
uniform float glide = 1.0;   // nicht "k": so heißen Werte in den eingebundenen Dateien
uniform vec3 deep_color : source_color = vec3(0.04, 0.17, 0.3);
uniform vec3 shallow_color : source_color = vec3(0.12, 0.4, 0.46);
uniform vec3 sky_color : source_color = vec3(0.55, 0.7, 0.9);
uniform float night = 0.0;
global uniform float winter;
#include "res://shaders/lake_ice.gdshaderinc"
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/water_mirror.gdshaderinc"
#include "res://shaders/water_look.gdshaderinc"
#include "res://shaders/rain_rings.gdshaderinc"
#include "res://shaders/fall_look.gdshaderinc"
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
varying float fall;
varying vec3 fall_at;   // quer, Fallzeit, Höhe
varying float splash;   // 1: hier schlägt Wasser von oben auf

vec4 cell(ivec2 c) {   // Rand von einem Feld
	c = clamp(c + 1, ivec2(0), ivec2(33));
	return mix(texelFetch(state_old, c, 0), texelFetch(state_new, c, 0), glide);
}

vec4 corner(ivec2 c, vec4 me) {   // Ecke = Mittel der Felder ringsum, die etwa gleich hoch stehen
	vec4 s = vec4(0.0);
	float n = 0.0;
	for (int j = 0; j < 4; j++) {
		vec4 q = cell(c - ivec2(j & 1, j >> 1));
		if (abs(q.r - me.r) < 1.2) {
			s += q;
			n += 1.0;
		}
	}
	return n > 0.0 ? s / n : me;
}

void vertex() {
	ivec2 o = ivec2(UV + 0.5);
	vec4 me = cell(o);
	// Ecke = Mittel der vier Felder ringsum, aber nur, was etwa gleich hoch steht: Stufen bleiben Stufen
	ivec2 c = ivec2(VERTEX.xz + 0.5);
	vec4 s = corner(c, me);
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
	deep = s.g;
	splash = 0.0;
	fall_at = vec3(0.0);
	flow = s.ba;
	VERTEX.y = s.r;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float calm = smoothstep(0.05, 0.5, s.g) * (1.0 - winter);
	float bob = (sin(wpos.x * 1.3 + TIME * 1.4) + cos(wpos.z * 1.1 + TIME * 1.1)) * 0.025 * calm;
	VERTEX.y += bob;
	if (fall > 0.5) {   // Stufe: das Wasser schießt über die Kante und fällt im Bogen
		vec4 other = cell(ivec2(UV2 + 0.5));
		vec4 so = corner(c, other);
		vec4 hi = s.r > so.r ? s : so;
		vec4 lo = s.r > so.r ? so : s;
		float drop = hi.r - lo.r;
		float way = COLOR.r;
		vec2 out_dir = -vec2(hx, hz);   // vom hohen zum tiefen Feld, an der Ecke für alle Flächen gleich: keine Fugen
		out_dir = length(out_dir) > 0.01 ? normalize(out_dir) : NORMAL.xz * (me.r > other.r ? 1.0 : -1.0);
		float reach = fall_reach(drop) * smoothstep(0.1, 0.6, drop);
		fall_at = vec3(wpos.x + wpos.z, way, drop);
		VERTEX.y = hi.r + bob - (drop + 0.08) * way * way;
		VERTEX.xz += out_dir * reach * way;
		up = normalize(vec3(out_dir.x * 2.0 * drop * way, reach + 0.05, out_dir.y * 2.0 * drop * way));
		NORMAL = up;
		deep = min(me.g, other.g) > 0.012 ? clamp(max(me.g, other.g) * 2.0, 0.05, 1.0) * smoothstep(0.12, 0.4, drop) : 0.0;
		wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	} else {
		for (int j = 0; j < 4; j++) {
			vec4 q = cell(c - ivec2(j & 1, j >> 1));
			splash = max(splash, smoothstep(0.7, 1.6, q.r - s.r) * step(0.02, q.g));
		}
	}
}

void fragment() {
	float t = TIME;
	float speed = length(flow);
	vec2 dir = flow * 0.55;
	// Muster treibt mit der Strömung, zwei Phasen wechseln sich ab (sonst Streifen in Kurven)
	float p0 = fract(t * 0.4);
	float p1 = fract(t * 0.4 + 0.5);
	float m = abs(p0 * 2.0 - 1.0);
	vec2 w0 = wpos.xz - dir * p0 * 2.75;
	vec2 w1 = wpos.xz - dir * p1 * 2.75 + vec2(3.7, 1.3);
	float foot = length(VERTEX) * 0.0012 / max(abs((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).y), 0.12);
	vec3 wf = mix(wave_field(w0, t, foot), wave_field(w1, t, foot), m);
	float h = wf.x;
	float rough = (0.13 + min(speed, 2.5) * 0.07) * mix(0.55, 1.3, noise(wpos.xz * 0.06 + t * 0.03));   // Böen: hier glatt, dort gekräuselt
	vec3 n = normalize(up - vec3(wf.y, 0.0, wf.z) * rough);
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
	if (splash > 0.01) {   // Aufprall: brodelnder Schaum, der ringsum ausläuft
		float boil = fall_noise(wpos.xz * 4.0 + vec2(t * 1.7, -t * 1.3)) * 0.55 + fall_noise(wpos.xz * 11.0 - vec2(t * 2.3, t * 1.9)) * 0.45;
		foam = max(foam, smoothstep(1.0 - splash * 0.8, 1.45 - splash * 0.75, boil + 0.2) * (0.6 + 0.35 * fall_noise(wpos.xz * 23.0 + t * 2.0)));
	}
	vec4 th = water_through(SCREEN_UV, VERTEX, (VIEW_MATRIX * vec4(n.x, 0.0, n.z, 0.0)).xy * 0.4, vert, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, t, night);
	bool below = view_w.y < 0.0;   // Blick von unten gegen die Fläche
	if (fall <= 0.5 && !below) {
		water *= 1.0 - th.a * 0.85;
		EMISSION = th.rgb * (1.0 - foam) * (1.0 - fres * 0.75);
	}
	water = mix(water, vec3(0.88, 0.94, 0.96), foam);
	ALBEDO = water * mix(0.8, 0.3, night);
	ROUGHNESS = mix(0.04, 0.55, foam);
	SPECULAR = 0.65;
	ALPHA = smoothstep(0.0, 0.05, vert) * smoothstep(0.0, 0.03, deep);
	if (below && fall <= 0.5) {   // steil nach oben sieht man hinaus, flach spiegelt die Fläche das Dunkel
		float out_k = smoothstep(0.55, 0.8, abs(dot(n, view_w)));
		ALBEDO = mix(vec3(0.05, 0.2, 0.24), vec3(0.4, 0.62, 0.66), out_k * 0.6 + h * 0.3) * mix(0.8, 0.25, night);
		ALPHA = mix(0.95, 0.35, out_k);
		ROUGHNESS = 0.6;
	}
	if (fall > 0.5) {   // Wasserfall an einer Stufe
		vec2 fl = fall_look(fall_at.x, fall_at.y, fall_at.z, t);
		ALBEDO = mix(shallow_color * 0.9, vec3(0.86, 0.92, 0.94), fl.x) * mix(0.9, 0.35, night);
		ROUGHNESS = mix(0.08, 0.6, fl.x);
		ALPHA = fl.y * smoothstep(0.0, 0.1, deep);
	}
	float ice = smoothstep(0.4, 0.6, season_cover(wpos.xz).x);
	if (mirror > 0.5 && !below && max(ice, fall) < 0.5) {   // Hoch: Bäume und Ufer spiegeln sich, je flacher der Blick, desto klarer
		vec4 mr = water_mirror(VERTEX, normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.55)), PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		float mk = mr.a * clamp(0.12 + fres * 1.3, 0.0, 0.75) * (1.0 - foam);
		EMISSION = mix(EMISSION, mr.rgb, mk);
		ALBEDO *= 1.0 - mk;
		SPECULAR *= 1.0 - mk;
		ALPHA = max(ALPHA, mk);
	}
	if (ice > 0.01) {
		vec2 bump;
		vec4 li = lake_ice(wpos.xz, normalize(wpos - CAMERA_POSITION_WORLD), length(VERTEX), bump);
		ALBEDO = mix(ALBEDO, li.rgb * mix(1.0, 0.35, night), ice * 0.9);
		ROUGHNESS = mix(ROUGHNESS, li.a, ice);
		EMISSION *= 1.0 - ice;
	}
}
