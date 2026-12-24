// Herbstfarbe eines Baums nach seinem Platz: gelbgrün, gold, orange oder rot. Im Ursprung (Aufnahme der fernen Baumbilder) genau orange.
vec3 autumn_hue(vec2 o) {
	float h = dot(o, o) < 0.01 ? 0.55 : fract(sin(dot(floor(o * 2.0), vec2(12.9898, 78.233))) * 43758.5453);
	vec3 a = mix(vec3(0.72, 0.8, 0.16), vec3(1.05, 0.76, 0.12), smoothstep(0.08, 0.25, h));
	a = mix(a, vec3(1.05, 0.5, 0.08), smoothstep(0.4, 0.55, h));
	return mix(a, vec3(0.85, 0.2, 0.07), smoothstep(0.7, 0.88, h));
}
