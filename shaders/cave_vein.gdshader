shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Leuchtende Ader im Fels der Gänge (cave_ways.gd): Glut zur Lavakammer, Kristall zum See, Wurzelsaft zum Hain.
// UV.x = Meter entlang, UV.y = quer 0..1; Farbe des Netzes: Stärke. Ein Puls läuft langsam die Ader entlang.
uniform vec3 tone : source_color = vec3(1.0, 0.35, 0.08);
uniform float power = 1.0;

float h(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float vn(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(h(i), h(i + 1.0), f * f * (3.0 - 2.0 * f));
}

void fragment() {
	float mid = 0.5 + (vn(UV.x * 1.6) - 0.5) * 0.4 + (vn(UV.x * 6.0) - 0.5) * 0.2 + (vn(UV.x * 23.0) - 0.5) * 0.08;   // gezackt wie ein Riss
	float d = abs(UV.y - mid);
	float wide = 0.02 + 0.09 * vn(UV.x * 3.0 + 9.0);
	float core = 1.0 - smoothstep(wide * 0.4, wide, d);
	float halo = exp(-d * 9.0) * (1.0 - smoothstep(0.35, 0.5, d)) * 0.22;
	float beat = 0.55 + 0.45 * pow(0.5 + 0.5 * sin(UV.x * 0.8 - TIME * 1.1), 2.0);
	ALBEDO = (tone * vec3(1.0, 1.3, 1.0) * core * (0.45 + 0.55 * vn(UV.x * 9.0 + 3.0)) + tone * halo) * beat * power * COLOR.r;
}
