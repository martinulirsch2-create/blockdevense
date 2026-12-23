shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Weit sichtbares Leuchten, das immer zur Kamera schaut (dusk.gd): 0 weicher Punkt (Fackeln), 1 Augenpaar der Endburg, 2 Schein hinter der Burg
uniform int kind = 0;
uniform vec3 col : source_color = vec3(1.0, 0.5, 0.15);
uniform float k = 1.0;
uniform float shift = 0.0;      // Meter auf die Kamera zu (hinter die Burg: negativ)
uniform float near_a = 0.0;     // näher als das ist es unsichtbar ...
uniform float near_b = 0.0;     // ... ab hier voll da
uniform float min_angle = 0.0;  // kleiner wird es auch in der Ferne nicht
varying float amount;
varying float rnd;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - c;
	float d = length(to);
	amount = near_b > 0.0 ? smoothstep(near_a, near_b, d) : 1.0;
	rnd = kind == 0 ? INSTANCE_CUSTOM.x : 0.0;
	if (kind == 0) amount *= INSTANCE_CUSTOM.y * (0.8 + 0.12 * sin(TIME * 7.3 + rnd * 60.0) + 0.08 * sin(TIME * 13.1 + rnd * 90.0));
	c += to / max(d, 0.01) * shift;
	vec3 v = (VIEW_MATRIX * vec4(c, 1.0)).xyz;
	v.xy += VERTEX.xy * max(1.0, d * min_angle);
	VERTEX = v;
	POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
}

float eye(vec2 p) {   // schräge Mandel, außen hochgezogen
	p.y -= p.x * 0.35;
	float lid = 1.0 - smoothstep(0.75, 1.0, length(p * vec2(1.0, 2.6 + p.x * 0.8)));
	return lid;
}

void fragment() {
	vec2 e = (UV - vec2(0.5)) * vec2(2.0, -2.0);
	float r = length(e);
	float a = 0.0;
	vec3 c = col;
	if (kind == 1) {
		vec2 p = vec2(abs(e.x) - 0.42, e.y * 0.5) / 0.26;
		float lid = eye(p);
		float open = 1.0 - step(0.985, sin(TIME * 0.45)) ;   // selten ein Blinzeln
		a = lid * open * 1.6 + (1.0 - smoothstep(0.0, 1.9, length(p))) * 0.45;
		c = mix(col, vec3(1.0, 0.75, 0.3), lid * open * smoothstep(0.9, 0.0, length(p)));
	} else {
		a = pow(max(0.0, 1.0 - r), kind == 2 ? 1.6 : 2.4);
		if (kind == 0) c = mix(col, vec3(1.0, 0.85, 0.5), smoothstep(0.75, 1.0, 1.0 - r));
	}
	ALBEDO = c * a * k * amount;
}
