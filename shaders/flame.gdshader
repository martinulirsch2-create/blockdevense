shader_type spatial;
// Flamme von Fackel, Feuerschale und Lagerfeuer (torch_flame.gd): je Exemplar eine aufrechte Zunge aus Rauschen,
// unten rund, oben zerfranst, einzelne Fetzen lösen sich ab. INSTANCE_CUSTOM: x Zufall, yz Fahrtwind (Weltrichtung), w Lebhaftigkeit.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 tint = vec3(1.0, 0.55, 0.18);
varying float seed;
varying float live;

void vertex() {
	seed = INSTANCE_CUSTOM.x;
	live = INSTANCE_CUSTOM.w;
	float h = 1.0 - UV.y;
	float s = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	vec3 fwd = INV_VIEW_MATRIX[2].xyz;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	vec3 back = cross(right, vec3(0.0, 1.0, 0.0));
	vec3 up = normalize(vec3(0.0, 1.0, 0.0) + back * clamp(fwd.y, -0.75, 0.75) * 0.8);   // von oben gesehen kippt sie zur Kamera, sonst bliebe ein Strich
	vec3 p = MODEL_MATRIX[3].xyz + right * VERTEX.x * s + up * VERTEX.y * tall;
	p += vec3(INSTANCE_CUSTOM.y, 0.0, INSTANCE_CUSTOM.z) * pow(h, 1.4) * tall;
	p += right * sin(TIME * 3.1 + seed * 40.0) * 0.05 * h * h * tall;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	float h = 1.0 - UV.y;
	float t = TIME * live;
	float n1 = texture(noise, vec2(UV.x * 0.22 + seed, UV.y * 0.3 + t * 0.55 + seed * 3.0)).r - 0.5;
	float n2 = texture(noise, vec2(UV.x * 0.6 - seed, UV.y * 0.5 + t * 1.05 - seed)).r - 0.5;
	float n3 = texture(noise, vec2(UV.x * 1.3 + seed * 5.0, UV.y * 1.0 + t * 1.7)).r - 0.5;
	float x = (UV.x - 0.5) * 2.0 + n1 * 1.7 * h + n2 * 0.6 * h;
	float w = 0.62 * smoothstep(-0.06, 0.2, h) * pow(max(1.0 - h, 0.0), 0.7);
	float v = 1.0 - abs(x) / max(w, 0.001);
	v += (n2 * 1.5 + n3 * 0.9) * smoothstep(0.05, 0.6, h) - h * 0.35;
	float a = smoothstep(0.0, 0.3, v) * smoothstep(1.0, 0.85, h) * smoothstep(1.0, 0.8, abs(UV.x - 0.5) * 2.0);
	float k = clamp(v * 0.95 - h * 0.42 + 0.04, 0.0, 1.0);
	vec3 deep = pow(tint, vec3(3.2)) * 0.6;
	vec3 mid = pow(tint, vec3(1.75));
	vec3 light = pow(tint, vec3(0.62));
	vec3 c = mix(deep, mid, smoothstep(0.0, 0.32, k));
	c = mix(c, light, smoothstep(0.34, 0.85, k));
	c = mix(c, mix(light, vec3(1.0), 0.65), smoothstep(0.82, 1.05, k));
	// am Docht durchsichtig und dunkler, man sieht das Holz
	float foot = smoothstep(0.0, 0.2, h);
	a *= mix(0.35, 0.92, foot);
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	a *= clamp((VERTEX.z - q.z / q.w) / 0.06, 0.0, 1.0);
	ALBEDO = c * mix(1.1, 1.45, k);
	ALPHA = a;
}
