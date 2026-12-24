shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Blinde Leuchtfische im Höhlensee (cave_stir.gd): kreisen im Schwarm, schlängeln und weichen dem aus, der ans Wasser tritt.
// INSTANCE_CUSTOM: x Zufall, y Halbmesser, z Tiefe, w Tempo (mit Drehsinn). Netz: Kopf bei +Z.
uniform vec3 fear = vec3(1e5, 0.0, 0.0);   // im Raum des Sees
varying float glow;

void vertex() {
	float s = INSTANCE_CUSTOM.x;
	float a = s * 6.2832 + TIME * INSTANCE_CUSTOM.w / INSTANCE_CUSTOM.y;
	float r = INSTANCE_CUSTOM.y + sin(TIME * 0.31 + s * 30.0) * 0.8;
	vec2 c = vec2(sin(TIME * 0.07 + floor(s * 3.0) * 2.1), cos(TIME * 0.09 + floor(s * 3.0) * 1.3)) * 1.4;
	vec2 at = c + vec2(cos(a), sin(a)) * r;
	vec2 dir = vec2(-sin(a), cos(a)) * sign(INSTANCE_CUSTOM.w);
	vec2 off = at - fear.xz;
	float push = max(0.0, 3.2 - length(off));
	at += off / max(length(off), 0.1) * push * 0.9;
	dir = normalize(dir + off / max(length(off), 0.1) * push * 0.6);
	vec3 v = VERTEX;
	float wave = (0.5 - v.z * 1.6) * 0.055;
	v.x += sin(TIME * (7.0 + 3.0 * s) + v.z * 11.0 + s * 50.0) * wave;
	vec3 fwd = vec3(dir.x, 0.0, dir.y);
	vec3 side = vec3(fwd.z, 0.0, -fwd.x);
	VERTEX = vec3(at.x, INSTANCE_CUSTOM.z + sin(TIME * 0.6 + s * 20.0) * 0.1, at.y) + side * v.x + vec3(0.0, v.y, 0.0) + fwd * v.z;
	NORMAL = side * NORMAL.x + vec3(0.0, NORMAL.y, 0.0) + fwd * NORMAL.z;
	glow = UV.x;
}

void fragment() {
	ALBEDO = vec3(0.04, 0.1, 0.11);
	EMISSION = mix(vec3(0.0, 0.42, 0.36), vec3(0.15, 2.4, 1.8), glow);
	ROUGHNESS = 0.4;
}
