shader_type spatial;
render_mode specular_schlick_ggx;
// Burgen (castle_model.gd): das Bild des Modells reicht bei 26 m Burg nur für die Ferne. Auf grauen, steilen Flächen liegt darum
// das Mauerwerk der eigenen Mauern in Weltgröße; Fenster, Holz und Dächer bleiben vom Modell und bekommen feine Körnung.
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // a = Höhe
uniform sampler2D stone_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 col = texture(tex, UV).rgb;
	vec3 broad = textureLod(tex, UV, 3.5).rgb;   // nur die groben Flecken, nicht die verwaschenen Fugen
	vec3 n = normalize(wnrm);
	vec3 f = normalize(cross(dFdy(wpos), dFdx(wpos)));   // wahre Flächenrichtung (weiche Normalen zögen das Muster lang)
	f *= sign(dot(f, n));
	vec3 af = abs(f);
	float hi = max(broad.r, max(broad.g, broad.b));
	float grey = 1.0 - smoothstep(0.26, 0.42, (hi - min(broad.r, min(broad.g, broad.b))) / max(hi, 0.01));   // Holz ist braun, Dach blau
	float blum = max(dot(broad, vec3(0.3, 0.59, 0.11)), 0.01);
	float open = smoothstep(0.07, 0.115, dot(textureLod(tex, UV, 1.5).rgb, vec3(0.3, 0.59, 0.11)));   // Fensterlöcher bleiben dunkel
	float wall = grey * open * (1.0 - smoothstep(0.5, 0.7, af.y)) * (1.0 - smoothstep(0.13, 0.2, f.y));   // schräg nach oben = Dach

	bool side = af.x > af.z;
	vec2 us = vec2(side ? wpos.z : wpos.x, -wpos.y) * vec2(0.25, 0.5);
	vec4 s = texture(stone, us);
	vec3 brick = mix(vec3(dot(s.rgb, vec3(0.33))), s.rgb, 0.5) * mix(0.55, 1.0, s.a);
	vec3 masonry = brick * clamp(blum * 6.0, 0.7, 1.5) * broad / blum;
	vec2 d = texture(stone_n, us).xy * 2.0 - 1.0;
	vec3 bump = (side ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)) * d.x + vec3(0.0, 1.0, 0.0) * d.y;

	vec2 g = (af.y > 0.6 ? wpos.xz : (side ? wpos.zy : wpos.xy)) / 1.4;   // Zinnenkronen, Holz und Dach: feine Körnung
	vec4 r = texture(rock_c, g);
	vec2 rd = texture(rock_n, g).xy - 0.5;
	vec3 fine = col * mix(1.0, clamp(dot(r.rgb, vec3(0.3, 0.59, 0.11)) / 0.16, 0.45, 1.6), 0.35 + 0.25 * grey);
	vec3 rb = af.y > 0.6 ? vec3(rd.x, 0.0, rd.y) : (side ? vec3(0.0, -rd.y, rd.x) : vec3(rd.x, -rd.y, 0.0));

	ALBEDO = mix(fine, masonry, wall);
	NORMAL_MAP = mix(texture(nor, UV).rgb, vec3(0.5, 0.5, 1.0), wall);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(mix(rb * 0.7, bump, wall), 0.0)).xyz);
	ROUGHNESS = 0.93;
	SPECULAR = 0.3;
}
