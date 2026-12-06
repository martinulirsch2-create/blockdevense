shader_type spatial;
// Nordlicht: wehende Lichtvorhänge, unten hellgrün, nach oben violett verblassend.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform float strength = 0.0;

float h1(float x) { return fract(sin(x * 127.1) * 43758.5453); }
float n1(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(h1(i), h1(i + 1.0), f * f * (3.0 - 2.0 * f));
}

void fragment() {
	float x = UV.x;
	float y = 1.0 - UV.y;   // 0 unten .. 1 oben
	float t = TIME * 0.05;
	// Unterkante wellt sich langsam
	float base = 0.22 + 0.10 * sin(x * 7.0 + t * 6.0) + 0.06 * sin(x * 17.0 - t * 9.0) + 0.05 * (n1(x * 9.0 + t * 4.0) - 0.5);
	float above = y - base;
	float band = smoothstep(-0.02, 0.02, above) * exp(-max(above, 0.0) * 3.2);
	// senkrechte Strahlen, die wandern
	float rays = 0.45 + 0.55 * n1(x * 90.0 + t * 30.0) * n1(x * 33.0 - t * 12.0 + 5.0);
	float edge = smoothstep(0.0, 0.12, x) * smoothstep(1.0, 0.88, x);
	float pulse = 0.75 + 0.25 * sin(t * 11.0 + x * 3.0);
	vec3 green = vec3(0.15, 1.0, 0.45);
	vec3 violet = vec3(0.55, 0.2, 0.9);
	vec3 col = mix(green, violet, smoothstep(0.05, 0.45, above));
	ALBEDO = col * band * rays * edge * pulse * strength * 0.85;
}
