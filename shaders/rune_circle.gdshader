shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled;
// Glühender Ritualkreis auf dem Boden: zwei Ringe, Siebenstern und umlaufende Zeichen (dungeon_deco.gd)
uniform vec3 glow : source_color = vec3(0.6, 0.22, 1.0);
uniform float power = 1.0;

float line(float d, float w) {
	return smoothstep(w, w * 0.35, abs(d)) + 0.35 * smoothstep(w * 5.0, 0.0, abs(d));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + TIME * 0.06;
	float c = line(r - 0.95, 0.012) + line(r - 0.74, 0.01) + line(r - 0.2, 0.012);
	for (int i = 0; i < 7; i++) {   // Stern: jede Ecke mit der übernächsten verbunden
		float g0 = float(i) * 6.28318 / 7.0 - TIME * 0.06;
		float g1 = g0 + 3.0 * 6.28318 / 7.0;
		vec2 s = vec2(cos(g0), sin(g0)) * 0.74;
		vec2 e = vec2(cos(g1), sin(g1)) * 0.74;
		vec2 d = e - s;
		float t = clamp(dot(p - s, d) / dot(d, d), 0.0, 1.0);
		c += line(length(p - s - d * t), 0.008) * 0.8;
	}
	float cell = a / 6.28318 * 21.0;   // Zeichen zwischen den Ringen: Striche in einem 3x4-Raster
	vec2 q = vec2(fract(cell), (r - 0.775) / 0.14);
	if (q.y > 0.0 && q.y < 1.0 && q.x > 0.2 && q.x < 0.8) {
		vec2 k = vec2((q.x - 0.2) / 0.6 * 3.0, q.y * 4.0);
		float id = floor(cell);
		float on = step(0.52, hash(floor(k) + id * 7.0));
		c += on * smoothstep(0.5, 0.25, abs(fract(k.x) - 0.5)) * 0.9;
	}
	float pulse = 0.75 + 0.25 * sin(TIME * 1.3 + r * 5.0);
	ALBEDO = glow * (c * pulse + 0.10 * smoothstep(1.0, 0.0, r)) * 1.6 * power * smoothstep(1.0, 0.985, r);
}
