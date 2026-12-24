shader_type spatial;
// Krabbe (shore_life.gd). INSTANCE_CUSTOM.x Zufall, .y Lauftempo 0..1. UV.x: 2 Bein (UV.y Takt), 3 Schere.
varying float tone;

void vertex() {
	tone = INSTANCE_CUSTOM.x;
	float run = INSTANCE_CUSTOM.y;
	if (UV.x > 1.5 && UV.x < 2.5) {
		float reach = smoothstep(0.05, 0.15, abs(VERTEX.x));
		float w = TIME * mix(9.0, 30.0, run) + UV.y * 6.283;
		VERTEX.x += cos(w) * 0.028 * reach * min(run * 3.0, 1.0);
		VERTEX.y += max(sin(w), 0.0) * 0.03 * reach * min(run * 3.0, 1.0);
	} else if (UV.x > 2.5) {
		VERTEX.y += (sin(TIME * 1.7 + tone * 30.0) * 0.5 + 0.5) * 0.018 * (0.08 - VERTEX.z) * 8.0 * (1.0 - run);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * mix(vec3(0.75, 0.9, 1.0), vec3(1.2, 1.0, 0.8), tone);
	ROUGHNESS = 0.45;
}
