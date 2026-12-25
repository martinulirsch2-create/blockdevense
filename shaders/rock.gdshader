shader_type spatial;
// Fels (Brocken, Steinbruch): Bild und Relief des Modells, darüber feine Struktur in Weltgröße (Risse, Körnung), Moos auf
// den Oberseiten, dunkle, feuchte Stellen unten, bei Regen nass, im Schneegebiet mit Schneehaube.
render_mode specular_schlick_ggx;

uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // assets/ground/rock_c (a = Höhe)
uniform sampler2D rock_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_c : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float metal = 0.0;
uniform float rough = 0.9;
uniform float grain = 1.0;      // Meter je Bild der feinen Struktur
uniform float moss = 1.0;
uniform float foot = 0.0;       // Höhe des Fußes über dem Ursprung
uniform float damp_h = 0.4;     // so hoch zieht die Feuchte
uniform float wet = 0.0;        // Regen (world.gd)
uniform vec4 shake = vec4(0.0);        // Treffer: Drehpunkt und Winkel (tree.gd _tilt), damit Risse und Moos mitwackeln
uniform vec3 shake_axis = vec3(0.0, 0.0, 1.0);
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/cloud_shadow.gdshaderinc"

varying vec3 wpos;
varying vec3 wnrm;
varying float over;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	if (shake.w != 0.0) {   // zurück in die Ruhelage
		float ca = cos(shake.w);
		float sa = -sin(shake.w);
		vec3 q = wpos - shake.xyz;
		wpos = shake.xyz + q * ca + cross(shake_axis, q) * sa + shake_axis * dot(shake_axis, q) * (1.0 - ca);
		wnrm = wnrm * ca + cross(shake_axis, wnrm) * sa + shake_axis * dot(shake_axis, wnrm) * (1.0 - ca);
	}
	over = wpos.y - MODEL_MATRIX[3].y - foot;
}

float sm(vec2 p) {
	return _cs_noise(p) * 0.6 + _cs_noise(p * 2.7 + 9.1) * 0.4;
}

void fragment() {
	vec3 col = texture(base_tex, UV).rgb;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	vec3 n = normalize(wnrm);
	vec3 bw = pow(abs(n), vec3(5.0));
	bw /= bw.x + bw.y + bw.z;
	float near = 1.0 - smoothstep(14.0, 34.0, length(VERTEX));
	float h = 0.5;
	vec3 off = vec3(0.0);
	if (near > 0.0) {
		vec4 c = vec4(0.0);
		vec2 uv[3] = vec2[](wpos.zy, wpos.xz, wpos.xy);
		for (int i = 0; i < 3; i++) {
			if (bw[i] < 0.06) { continue; }
			vec2 u = uv[i] / grain;
			c += texture(rock_c, u) * bw[i];
			vec2 d = texture(rock_n, u).rg - 0.5;
			off += (i == 0 ? vec3(0.0, -d.y, d.x) : (i == 1 ? vec3(d.x, 0.0, d.y) : vec3(d.x, -d.y, 0.0))) * bw[i];
		}
		h = c.a;
		float l = dot(c.rgb, vec3(0.3, 0.59, 0.11));
		col *= mix(1.0, clamp(l / 0.16, 0.35, 1.8), 0.6 * near);
		col *= 1.0 - 0.45 * near * smoothstep(0.34, 0.12, h);   // Ritzen dunkel
	}
	col *= tint.rgb;
	float ro = rough;
	float patches = sm(wpos.xz * 0.9 + wpos.y * 0.6);
	// unten feucht und dunkel
	vec2 zone = season_cover(wpos.xz);   // x = Schnee, y = Sand
	float damp = (1.0 - zone.y) * (1.0 - smoothstep(0.0, damp_h, over + (patches - 0.5) * damp_h * 0.9)) * 0.55;
	// Moos: Oberseiten und Absätze, fleckig, in den Vertiefungen zuerst
	float up = smoothstep(0.45, 0.85, n.y + (h - 0.5) * -0.5);
	float mk = moss * (1.0 - zone.y) * up * smoothstep(0.5, 0.68, patches + (0.5 - h) * 0.3);
	if (mk > 0.01) {
		vec3 mc = texture(moss_c, wpos.xz / 1.3).rgb;
		col = mix(col, mc * vec3(0.9, 0.95, 0.8), mk);
		ro = mix(ro, 0.95, mk);
	}
	col = mix(col, vec3(0.62, 0.48, 0.3) * (0.8 + 0.4 * patches), zone.y * mix(0.18, 0.6, up * smoothstep(0.35, 0.6, patches)));   // Wüste: warmer Stein, Flugsand auf den Absätzen
	float w = max(damp, wet * 0.8);
	col *= 1.0 - 0.45 * w;
	ro = mix(ro, 0.35, w * 0.7 * (1.0 - mk));
	float snow = zone.x * smoothstep(0.35, 0.65, n.y + (h - 0.5) * 0.3);
	col = mix(col, vec3(0.88, 0.91, 0.96), snow);
	ro = mix(ro, 0.8, snow);
	ALBEDO = col * (1.0 - cloud_shade(wpos.xz) * 0.4 * smoothstep(0.2, 0.6, n.y));
	ROUGHNESS = ro;
	METALLIC = metal * (1.0 - max(mk, snow));
	SPECULAR = 0.4;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(off * 1.6 * near * (1.0 - snow), 0.0)).xyz);
}
