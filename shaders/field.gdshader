shader_type spatial;
// Acker: geharkte Erde. COLOR.r = Höhe der Furche (0 Tal, 1 Kamm), Textur nach Weltlage, damit Felder nahtlos aneinanderliegen.
uniform sampler2D soil_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wp.xz * 0.55;
	vec3 c = texture(soil_c, uv).rgb;
	float big = 0.5 + 0.5 * sin(wp.x * 0.8 + sin(wp.z * 1.1) * 1.6);
	c *= mix(vec3(0.42, 0.34, 0.28), vec3(0.86, 0.72, 0.58), COLOR.r) * mix(0.85, 1.05, big);
	ALBEDO = c;
	vec3 n = texture(soil_n, uv).xyz * 2.0 - 1.0;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(n.x, 0.0, -n.y, 0.0)).xyz * 0.9);
	AO = mix(0.55, 1.0, COLOR.r);
	ROUGHNESS = 0.96;
	SPECULAR = 0.15;
}
