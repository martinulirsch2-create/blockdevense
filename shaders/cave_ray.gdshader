shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Tageslicht, das durch ein Loch in der Höhlendecke fällt (cave_life.gd). UV.x rundum, UV.y 0 oben .. 1 am Boden.
uniform vec3 tone : source_color = vec3(0.8, 0.9, 1.0);
uniform float day = 1.0;

float h(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float bands(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(h(mod(i, 24.0)), h(mod(i + 1.0, 24.0)), f * f * (3.0 - 2.0 * f));
}

void fragment() {
	float b = bands(UV.x * 24.0 + TIME * 0.05) * 0.6 + bands(fract(UV.x + TIME * 0.004) * 24.0) * 0.4;
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);   // am Umriss weich auslaufen
	float fade = (1.0 - smoothstep(0.55, 1.0, UV.y)) * smoothstep(0.0, 0.04, UV.y);
	float near = smoothstep(0.4, 2.2, -VERTEX.z);
	ALBEDO = tone * edge * fade * near * (0.25 + 0.75 * b) * 0.13 * day * (1.0 - 0.45 * UV.y);
}
