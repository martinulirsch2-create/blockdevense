shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Bodennebel am Waldrand: breite, weiche Schwaden, die zur Kamera schauen (dusk.gd). INSTANCE_CUSTOM: x Zufall, y Deckkraft
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 col : source_color = vec3(0.2, 0.25, 0.36);
varying float rnd;
varying float amount;

float h2(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	rnd = INSTANCE_CUSTOM.x;
	amount = INSTANCE_CUSTOM.y;
	vec3 c = MODEL_MATRIX[3].xyz + vec3(sin(TIME * 0.05 + rnd * 40.0) * 5.0, 0.0, cos(TIME * 0.04 + rnd * 70.0) * 5.0);
	vec3 to = c - CAMERA_POSITION_WORLD;
	to.y = 0.0;
	float d = length(to);
	to /= max(d, 0.01);
	amount *= smoothstep(6.0, 20.0, d);   // nie direkt vor dem Gesicht
	vec3 side = cross(to, vec3(0.0, 1.0, 0.0));
	vec3 w = c + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec2 q = UV * vec2(4.0, 1.6) + vec2(rnd * 50.0 + TIME * 0.05, rnd * 90.0);
	float n = noise(q) * 0.6 + noise(q * 2.3 + TIME * 0.04) * 0.4;
	vec2 e = (UV - vec2(0.5)) * 2.0;
	float edge = (1.0 - smoothstep(0.35, 1.0, abs(e.x))) * smoothstep(0.0, 0.75, UV.y) * (1.0 - smoothstep(0.85, 1.0, UV.y) * 0.6);
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float soft = clamp((v.z / v.w - VERTEX.z) / -2.5, 0.0, 1.0);
	ALBEDO = col;
	ALPHA = amount * edge * smoothstep(0.15, 0.7, n) * soft;
}
