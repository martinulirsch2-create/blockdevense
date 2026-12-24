shader_type spatial;
// aufspritzender Regentropfen: kleine Tröpfchen fliegen in Bögen auseinander
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float now = 0.0;
uniform float lit = 1.0;   // Tageslicht
varying float age;
varying float seed;

void vertex() {
	age = (now - INSTANCE_CUSTOM.x) / 0.34;
	seed = INSTANCE_CUSTOM.y;
	if (age < 0.0 || age > 1.0) {
		VERTEX = vec3(0.0);
	} else {   // aufrecht, zur Kamera gedreht
		vec3 o = MODEL_MATRIX[3].xyz;
		vec3 to = normalize(vec3(CAMERA_POSITION_WORLD.x - o.x, 0.0001, CAMERA_POSITION_WORLD.z - o.z));
		VERTEX = cross(vec3(0.0, 1.0, 0.0), to) * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	}
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 1.5, 1.0 - UV.y);
	float a = 0.0;
	for (int i = 0; i < 6; i++) {
		float h = fract(sin(float(i) * 12.99 + seed * 78.2) * 43758.5);
		float vx = (float(i) / 5.0 - 0.5) * 1.15 + (h - 0.5) * 0.2;
		float vy = 2.0 + h * 1.5;
		vec2 c = vec2(vx * age, vy * age - 3.6 * age * age);
		a = max(a, 1.0 - smoothstep(0.03, 0.075, length((p - c) * vec2(1.0, 0.8))));
	}
	float ring = 1.0 - smoothstep(0.02, 0.05, abs(length(p * vec2(1.0, 4.0)) - age * 0.5));
	a = max(a, ring * 0.5 * (1.0 - age));
	ALBEDO = vec3(0.72, 0.78, 0.86) * lit;
	ALPHA = a * 0.6 * (1.0 - age * 0.6);
}
