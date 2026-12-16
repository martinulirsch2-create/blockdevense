shader_type spatial;
// Kleiner Wasserfall an Bachstufen: helle Streifen laufen nach unten, oben dichter, unten schäumend.
// UV.y = Blöcke von der Kante abwärts (0 oben), UV.x = quer.
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform vec3 water_color : source_color = vec3(0.32, 0.55, 0.68);
uniform vec3 foam_color : source_color = vec3(0.9, 0.95, 1.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	float flow = noise(vec2(uv.x * 9.0, uv.y * 2.2 - TIME * 3.2)) * 0.6 + noise(vec2(uv.x * 23.0, uv.y * 4.0 - TIME * 4.5)) * 0.4;
	float streak = smoothstep(0.45, 0.85, flow);
	float bottom = smoothstep(0.55, 0.95, fract(uv.y) * step(0.0, uv.y)) * 0.0;
	vec3 col = mix(water_color, foam_color, clamp(streak * 0.8 + bottom, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.25;
	SPECULAR = 0.6;
	ALPHA = clamp(0.62 + streak * 0.35, 0.0, 0.95);
}
