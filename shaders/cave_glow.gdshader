shader_type spatial;
render_mode cull_disabled;
// Kerzen, Laternen, Baumschwämme (cave_deco.gd): was an der Eckfarbe über 1 liegt, leuchtet.
varying vec3 hot;
varying vec3 base;

void vertex() {
	hot = max(COLOR.rgb - 1.0, vec3(0.0));
	base = COLOR.rgb;
	hot *= 0.9 + 0.1 * sin(TIME * 7.0 + MODEL_MATRIX[3].x * 5.0) * sin(TIME * 4.3 + MODEL_MATRIX[3].z * 3.0);
}

void fragment() {
	ALBEDO = pow(clamp(base, 0.0, 1.0), vec3(2.2)) * (1.0 - 0.75 * smoothstep(0.0, 0.08, max(hot.r, max(hot.g, hot.b))));   // was leuchtet, soll im Lampenlicht nicht weiß werden
	EMISSION = hot * 1.6;
	ROUGHNESS = 0.6;
}
