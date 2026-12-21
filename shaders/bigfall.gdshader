shader_type spatial;
// Wasserfall eines Bergbachs (mountain_streams.gd): oben glasig, nach unten immer weißer, Strähnen stürzen beschleunigt hinab.
// UV.x = quer (m), UV.y = von der Kante abwärts (m), UV2.x = 0 oben .. 1 unten.
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform vec3 water_color : source_color = vec3(0.2, 0.38, 0.42);
uniform vec3 foam_color : source_color = vec3(0.93, 0.97, 1.0);
global uniform float winter;

float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	VERTEX += NORMAL * sin(UV.x * 4.0 + UV.y * 1.7 - TIME * 6.0) * 0.05 * UV2.x;
}

void fragment() {
	float y = sqrt(UV.y + 0.15) * 2.6;   // im Fallen schneller: Strähnen werden nach unten länger
	float t = TIME;
	float s = noise(vec2(UV.x * 2.6, y * 1.1 - t * 2.4)) * 0.4
		+ noise(vec2(UV.x * 7.0 + 7.0, y * 1.7 - t * 3.4)) * 0.35
		+ noise(vec2(UV.x * 19.0, y * 3.0 - t * 5.0)) * 0.25;
	float low = clamp(UV2.x, 0.0, 1.0);
	float white = smoothstep(0.6 - low * 0.32, 0.88 - low * 0.25, s);
	white = max(white, smoothstep(0.75, 1.0, low) * 0.8);
	ALBEDO = mix(water_color * (0.8 + s * 0.5), foam_color, white);
	ROUGHNESS = mix(0.12, 0.7, white);
	SPECULAR = 0.4;
	BACKLIGHT = vec3(0.12, 0.2, 0.22);
	float edge = smoothstep(0.0, 0.35, UV2.y + (s - 0.5) * 0.7 * low);   // ausgefranster Rand
	float roll = smoothstep(-0.2, 0.0, UV2.x);                          // oben nahtlos aus dem Becken
	float foot = 1.0 - smoothstep(0.93, 1.0, low) * 0.6;
	ALPHA = clamp(0.7 + white * 0.3 - smoothstep(0.5, 0.28, s) * low * 0.4, 0.0, 0.97) * edge * roll * foot;
}
