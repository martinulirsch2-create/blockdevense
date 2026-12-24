shader_type spatial;
render_mode cull_disabled;
// Möwe (shore_life.gd). INSTANCE_CUSTOM.x Takt, .y 0 sitzt / 1 fliegt, .z Flügelschlag. UV.x: 1 Flügel, 2 Beine.
void vertex() {
	float fly = INSTANCE_CUSTOM.y;
	if (UV.x > 0.5 && UV.x < 1.5) {
		float s = sign(VERTEX.x);
		float r = abs(VERTEX.x) - 0.05;
		if (fly < 0.5) {   // angelegt: am Rücken entlang nach hinten gefaltet
			VERTEX = vec3(s * (0.052 + 0.03 * smoothstep(0.0, 0.12, r)) , VERTEX.y + 0.012 - r * 0.07, VERTEX.z * 0.55 + r * 0.42);
			NORMAL = normalize(vec3(s, 0.8, 0.0));
		} else {
			float w = TIME * 9.0 + INSTANCE_CUSTOM.x * 40.0;
			float a = 0.12 + sin(w) * 0.55 * INSTANCE_CUSTOM.z;   // Oberarm
			float b = a - 0.3 + sin(w - 0.9) * 0.35 * INSTANCE_CUSTOM.z;   // Handschwinge hängt nach
			float in_r = min(r, 0.28);
			float out_r = max(r - 0.28, 0.0);
			VERTEX.x = s * (0.05 + in_r * cos(a) + out_r * cos(b));
			VERTEX.y += in_r * sin(a) + out_r * sin(b);
			NORMAL = normalize(vec3(-s * sin(a), cos(a), 0.0));
		}
	} else if (UV.x > 1.5 && fly > 0.5) {
		VERTEX = vec3(VERTEX.x, 0.14, 0.1 + (0.13 - VERTEX.y) * 0.9);   // Beine nach hinten gestreckt
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
