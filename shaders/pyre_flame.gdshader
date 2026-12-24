shader_type spatial;
// Flammen des Holzstoßes: jedes Teilchen ist eine Zunge, die aus Rauschen gerechnet wird (zerfranst, löst sich oben auf).
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float spirit = 0.0;   // 1 = frisch nachgelegt, heller und heißer
uniform float power = 1.0;    // 0 = aus, 1 = lodert
varying float life;
varying float seed;

void vertex() {
	life = INSTANCE_CUSTOM.y;
	seed = INSTANCE_CUSTOM.x * 1.7;
	// aufrecht stehend zur Kamera gedreht
	vec3 fwd = INV_VIEW_MATRIX[2].xyz;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	float s = length(MODEL_MATRIX[0].xyz) * mix(0.3, 1.35, power);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * s, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(normalize(fwd) * s, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float h = 1.0 - UV.y;
	float n1 = texture(noise, vec2(UV.x * 0.28 + seed, UV.y * 0.36 + TIME * 0.75 + seed)).r;
	float n2 = texture(noise, vec2(UV.x * 0.7 - seed, UV.y * 0.6 + TIME * 1.35 - seed)).r;
	float x = (UV.x - 0.5) * 2.0 + (n1 - 0.5) * 1.5 * h;
	float w = mix(0.72, 0.1, pow(h, 0.8));
	float v = (1.0 - abs(x) / w) + (n2 - 0.5) * 1.45 - h * 0.55 - life * 0.75 - (1.0 - power) * 0.35;
	float a = smoothstep(0.0, 0.45, v) * smoothstep(0.0, 0.22, h) * smoothstep(1.0, 0.8, h) * smoothstep(1.0, 0.75, abs(UV.x - 0.5) * 2.0);
	a *= smoothstep(0.0, 0.12, life) * smoothstep(1.0, 0.55, life);
	float t = clamp(v * 0.85 - h * 0.25, 0.0, 1.0);
	vec3 c = mix(vec3(0.55, 0.06, 0.01), vec3(1.0, 0.33, 0.03), smoothstep(0.0, 0.35, t));
	c = mix(c, vec3(1.0, 0.72, 0.22), smoothstep(0.3, 0.7, t));
	c = mix(c, vec3(1.0, 0.95, 0.72), smoothstep(0.7, 1.0, t));
	c = mix(c, vec3(max(c.r, 0.9), c.g * 0.7 + 0.38, c.b * 0.8 + 0.16), spirit * 0.7);
	// weich an Holz und Stamm
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	a *= clamp((VERTEX.z - p.z / p.w) / 0.35, 0.0, 1.0);
	ALBEDO = c * 1.7;
	ALPHA = a * 0.8 * smoothstep(0.0, 0.15, power);
}
