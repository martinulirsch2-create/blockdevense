shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Schweifband: UV.x = 0 am Geschoss ... 1 am Ende, UV.y quer. COLOR = Farbe, a = Stärke.
uniform float hot = 1.0;   // Magie leuchtet, Luft und Rauch nicht

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float a = 1.0 - abs(UV.y * 2.0 - 1.0);
	float n = n2(vec2(UV.x * 9.0 - TIME * 7.0, UV.y * 3.0)) * 0.6 + n2(vec2(UV.x * 21.0 - TIME * 11.0, UV.y * 6.0)) * 0.4;
	float body = smoothstep(0.0, 0.75, a - (0.15 + UV.x) * n * 1.1);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), pow(a, 5.0) * pow(1.0 - UV.x, 2.0) * 0.4 * hot) * (1.0 + hot * 0.6);
	ALPHA = COLOR.a * body * pow(1.0 - UV.x, 1.3) * smoothstep(0.0, 0.03, UV.x + 0.01);
}
