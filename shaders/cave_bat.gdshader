shader_type spatial;
render_mode cull_disabled;
// Fledermaus (cave_life.gd). INSTANCE_CUSTOM.x = Takt, .y = 0 hängt mit angelegten Flügeln, 1 fliegt.
varying float wing;

void vertex() {
	float side = sign(VERTEX.x);
	float r = max(abs(VERTEX.x) - 0.03, 0.0);
	wing = smoothstep(0.0, 0.06, r);
	float fly = INSTANCE_CUSTOM.y;
	float beat = sin(TIME * 21.0 + INSTANCE_CUSTOM.x * 40.0 - r * 5.0);
	float a = mix(1.35, beat * 0.95 + 0.15, fly);   // hängend: um den Leib gelegt
	float span = mix(0.42, 1.0, fly);
	if (r > 0.0) {
		VERTEX.x = side * (0.03 + r * span * cos(a));
		VERTEX.y += r * span * sin(a);
	}
}

void fragment() {
	ALBEDO = mix(vec3(0.03, 0.02, 0.016), vec3(0.035, 0.018, 0.015), wing);
	BACKLIGHT = vec3(0.1, 0.03, 0.02) * wing;
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
}
