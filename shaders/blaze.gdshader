shader_type spatial;
// Feuerballen als Teilchen (fireball.gd _particles): glüht gelbweiß, reißt auf, wird orange, dunkelrot und zuletzt Ruß.
// CPUParticles3D: INSTANCE_CUSTOM.x Drehung, .y Alter 0 ... 1, .z Zufall. Vormultipliziert: heiß = leuchtet dazu, kalt = deckt ab.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float soot = 1.0;
varying float age;
varying float seed;

void vertex() {
	age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	seed = INSTANCE_CUSTOM.z;
	mat4 bb = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	bb = bb * mat4(vec4(cos(INSTANCE_CUSTOM.x), -sin(INSTANCE_CUSTOM.x), 0.0, 0.0), vec4(sin(INSTANCE_CUSTOM.x), cos(INSTANCE_CUSTOM.x), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	bb = bb * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
}

void fragment() {
	vec2 o = UV * 2.0 - 1.0;
	vec2 q = UV * 0.42 + vec2(seed * 7.3, seed * 3.1);
	float a1 = texture(noise, q + vec2(age * 0.07, -age * 0.12)).r;
	float a2 = texture(noise, q * 2.3 + vec2(-age * 0.1, age * 0.16) + 0.4).r;
	float n = a1 * 0.62 + a2 * 0.38;
	float body = 1.0 - length(o) + (n - 0.5) * 1.5;
	float gone = age * age * 0.95;   // frisst sich auf
	float a = smoothstep(gone, gone + 0.28, body) * smoothstep(1.0, 0.75, length(o));
	float heat = clamp(body * 0.85 + (a2 - 0.45) * 0.8 + 0.24 - age * 1.15, 0.0, 1.0);
	vec3 c = mix(vec3(0.035, 0.03, 0.028), vec3(0.55, 0.045, 0.006), smoothstep(0.0, 0.3, heat));
	c = mix(c, vec3(1.0, 0.24, 0.02), smoothstep(0.22, 0.52, heat));
	c = mix(c, vec3(1.35, 0.72, 0.2), smoothstep(0.5, 0.82, heat));
	c = mix(c, vec3(1.5, 1.25, 0.75), smoothstep(0.82, 1.0, heat));
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	a *= clamp((VERTEX.z - p.z / p.w) / 0.3, 0.0, 1.0) * smoothstep(0.2, 1.2, -VERTEX.z);
	float cover = mix(0.5 * soot * smoothstep(1.0, 0.6, age), 0.8, smoothstep(0.1, 0.6, heat));
	ALBEDO = c;
	ALPHA = a * cover;
	PREMUL_ALPHA_FACTOR = a * mix(cover, 0.95, smoothstep(0.3, 0.8, heat));
}
