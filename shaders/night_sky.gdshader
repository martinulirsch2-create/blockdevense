shader_type spatial;
// Milchstraße: blasses Band mit dunklen Staubwolken quer über den Nachthimmel (ambient_fx.gd, dreht sich mit den Sternen).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float strength = 0.0;
varying vec3 dir;

float h3(vec3 p) {   // ohne sin: das rundet je Zelle anders und gäbe sichtbare Nähte
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}
float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return n3(p) * 0.5 + n3(p * 2.1) * 0.27 + n3(p * 4.3) * 0.15 + n3(p * 9.0) * 0.08; }

void vertex() { dir = VERTEX; }

void fragment() {
	vec3 d = normalize(dir);
	float lat = dot(d, normalize(vec3(0.55, 0.35, -0.76)));   // Abstand von der Bandmitte (gleiche Achse wie ambient_fx.MILKY)
	float n = fbm(d * 3.0 + 7.0);
	float band = exp(-pow((lat + (n - 0.5) * 0.22) / 0.2, 2.0));
	float dust = smoothstep(0.42, 0.68, fbm(d * 5.0 + 20.0)) * exp(-pow(lat / 0.11, 2.0));   // dunkle Staubbahnen in der Mitte
	vec3 c = mix(vec3(0.16, 0.2, 0.42), vec3(0.62, 0.52, 0.5), exp(-pow(lat / 0.09, 2.0)) * n);
	ALBEDO = c * band * (0.35 + n) * (1.0 - 0.8 * dust) * smoothstep(-0.02, 0.3, d.y) * strength * 0.24;
}
