shader_type spatial;
// Schaum im Becken unter einem Wasserfall (mountain_streams.gd): innen dicht, außen in treibenden Ringen und Flocken auslaufend.
render_mode blend_mix, cull_disabled, depth_draw_never, specular_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 6.5;
	float r = length(p);
	vec2 d = p / max(r, 0.01);
	float a0 = fract(TIME * 0.45);
	float a1 = fract(TIME * 0.45 + 0.5);
	float n0 = noise((p - d * a0 * 1.3) * 3.2) * 0.6 + noise((p - d * a0 * 1.3) * 8.0) * 0.4;
	float n1 = noise((p - d * a1 * 1.3) * 3.2 + 9.0) * 0.6 + noise((p - d * a1 * 1.3) * 8.0 + 9.0) * 0.4;
	float n = mix(n0, n1, abs(a0 * 2.0 - 1.0));
	float body = 1.0 - smoothstep(0.7, 3.1, r);
	float z = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float gap = length(q.xyz / q.w) - length(VERTEX);
	ALBEDO = vec3(0.9, 0.95, 0.98);
	ROUGHNESS = 0.8;
	ALPHA = smoothstep(0.85 - body * 0.6, 1.05 - body * 0.5, n) * body * 0.85 * smoothstep(0.0, 0.15, gap);
}
