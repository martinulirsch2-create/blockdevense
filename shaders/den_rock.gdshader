shader_type spatial;
// Fels der Höhleneingänge (den_look.gd): Schichten, Wasserstreifen, Moos auf allem, was nach oben zeigt; im Schneeland Schnee, in der Wüste Sand.
uniform sampler2D rock_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D moss_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform int land = 0;    // 0 Wiese, 1 Schnee, 2 Wüste
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float h2(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = wp * 0.4;
	vec3 c = texture(rock_c, p.zy).rgb * w.x + texture(rock_c, p.xz).rgb * w.y + texture(rock_c, p.xy).rgb * w.z;
	vec3 tx = texture(rock_n, p.zy).xyz * 2.0 - 1.0;
	vec3 ty = texture(rock_n, p.xz).xyz * 2.0 - 1.0;
	vec3 tz = texture(rock_n, p.xy).xyz * 2.0 - 1.0;
	vec3 bump = vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
	float l = dot(c, vec3(0.33));
	float along = wp.x * 0.8 + wp.z * 0.6;
	float cloud = vn(wp.xz * 0.9 + wp.y * 0.6) * 0.6 + vn(wp.zy * 2.7 + 5.0) * 0.4;
	float layer = vn(vec2(along * 0.25, wp.y * 2.4 + 0.5 * vn(wp.xz * 0.6)));   // waagrechte Gesteinsschichten
	c = mix(vec3(l), c, 0.65) * mix(0.72, 1.12, layer) * (0.8 + 0.35 * cloud);
	float wet = smoothstep(0.55, 0.8, vn(vec2(along * 2.6, wp.y * 0.22))) * (1.0 - abs(n.y));   // Regen zieht dunkle Streifen
	c *= 1.0 - 0.38 * wet;
	float rough = 0.92 - 0.25 * wet;
	float open = smoothstep(0.35, 0.8, COLOR.r);   // im Gang wächst nichts
	if (land == 0) {
		float moss = smoothstep(0.42, 0.72, n.y * 0.62 + cloud * 0.5 + (0.35 - l) * 0.7 + wet * 0.1) * open;
		vec3 mc = (texture(moss_c, wp.xz * 0.5).rgb * w.y + texture(moss_c, wp.xy * 0.5).rgb * w.z + texture(moss_c, wp.zy * 0.5).rgb * w.x) * vec3(0.85, 0.95, 0.62);
		c = mix(c, mc, moss * 0.9);
		bump *= 1.0 - 0.5 * moss;
		float lich = smoothstep(0.62, 0.7, vn((w.x > 0.5 ? wp.zy : wp.xy) * 34.0)) * smoothstep(0.5, 0.75, vn((w.x > 0.5 ? wp.zy : wp.xy) * 1.7 + 11.0)) * (1.0 - moss) * open;   // Flechten
		c = mix(c, vec3(0.42, 0.42, 0.28) * (0.7 + l), lich * 0.3);
	} else if (land == 1) {
		float s = smoothstep(0.45, 0.62, n.y + (cloud - 0.5) * 0.5) * open;
		c = mix(c * vec3(0.85, 0.92, 1.0), vec3(0.86, 0.9, 0.97), s);
		bump *= 1.0 - 0.8 * s;
	} else {
		float s = smoothstep(0.5, 0.8, n.y + (cloud - 0.5) * 0.6) * open;
		c = mix(c * vec3(1.25, 1.08, 0.8), vec3(0.36, 0.26, 0.15) * (0.8 + 0.4 * cloud), s * 0.85);
		bump *= 1.0 - 0.7 * s;
	}
	ALBEDO = c * COLOR.rgb;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + bump * 0.75), 0.0)).xyz);
}
