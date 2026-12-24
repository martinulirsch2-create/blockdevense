shader_type spatial;
// Erzbrocken in der Felswand (cave_deco.gd "ore"): rauer Fels mit Adern und Körnern aus Metall. COLOR = Farbe des Erzes.
uniform sampler2D rock_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;

float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vn(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = pow(abs(wn), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 q = wp * 1.7;
	vec3 c = texture(rock_c, q.zy).rgb * w.x + texture(rock_c, q.xz).rgb * w.y + texture(rock_c, q.xy).rgb * w.z;
	vec3 t = (texture(rock_n, q.zy).xyz * w.x + texture(rock_n, q.xz).xyz * w.y + texture(rock_n, q.xy).xyz * w.z) * 2.0 - 1.0;
	float l = dot(c, vec3(0.33));
	float warp = vn(wp * 9.0) * 1.4;
	float vein = 1.0 - smoothstep(0.03, 0.11, abs(vn(wp * 13.0 + warp) - 0.5));       // dünne Adern
	float grain = smoothstep(0.68, 0.8, vn(wp * 55.0) * 0.6 + vn(wp * 22.0 + 7.0) * 0.4);   // eingesprengte Körner
	float ore = clamp(vein * 0.85 + grain, 0.0, 1.0) * smoothstep(0.02, 0.12, l);
	vec3 host = c * mix(vec3(0.85), COLOR.rgb * 2.1, 0.4) * (0.75 + 0.5 * vn(wp * 5.0));
	ALBEDO = mix(host, COLOR.rgb * (0.75 + l * 1.6), ore * 0.85);
	METALLIC = ore * 0.75;
	ROUGHNESS = mix(0.95, 0.4 + 0.25 * vn(wp * 80.0), ore);
	SPECULAR = 0.3;
	vec3 bump = vec3(t.x, t.y, 0.0) * 0.9;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump - wn * dot(bump, wn), 0.0)).xyz);
}
