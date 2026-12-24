shader_type spatial;
// Leuchtpilz der großen Höhle (Modell 1 m hoch, Hut ab etwa 0,6 m): dunkler Hut mit Leuchtpunkten und hellem Rand,
// strahlende Lamellen, der Stiel glimmt nach oben hin. Je Pilz türkis, blau oder violett; atmet langsam.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
varying vec3 mp;
varying vec3 mn;
varying vec3 hue;
varying float beat;

float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

void vertex() {
	mp = VERTEX;
	mn = NORMAL;
	vec3 o = MODEL_MATRIX[3].xyz;
	float r = h3(floor(o * 3.0));
	hue = r < 0.45 ? vec3(0.1, 0.85, 0.75) : (r < 0.8 ? vec3(0.12, 0.45, 1.0) : vec3(0.62, 0.25, 1.0));
	beat = 0.8 + 0.2 * sin(TIME * 1.1 + r * 40.0);
}

void fragment() {
	float grey = dot(texture(albedo_tex, UV).rgb, vec3(0.333));
	float cap = smoothstep(0.52, 0.62, mp.y);
	float under = cap * smoothstep(0.05, -0.35, mn.y);
	// Punkte auf dem Hut: ein Tupfen je Zelle, unterschiedlich groß
	vec3 q = mp * 9.0;
	float dots = 0.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 c = floor(q) + vec3(float(x), float(y), float(z));
		vec3 at = c + 0.5 + 0.35 * (vec3(h3(c), h3(c + 7.0), h3(c + 13.0)) * 2.0 - 1.0);
		float r = 0.16 + 0.26 * h3(c + 3.0);
		dots = max(dots, 1.0 - smoothstep(r * 0.7, r, length(q - at)));
	}
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float gill = 0.55 + 0.45 * sin(atan(mp.x, mp.z) * 46.0);
	vec3 top = mix(vec3(0.06, 0.05, 0.1), hue * 0.22, 0.45) * mix(0.7, 1.3, grey);
	vec3 stem = mix(vec3(0.34, 0.33, 0.36), hue, 0.18) * mix(0.5, 1.1, grey);
	ALBEDO = mix(stem, mix(top, hue * 0.8, dots), cap);
	EMISSION = hue * beat * (cap * (1.0 - under) * (dots * 1.5 + rim * 0.9 + 0.05)
		+ under * (0.5 + 1.3 * gill) + (1.0 - cap) * 0.45 * smoothstep(0.1, 0.6, mp.y));
	ROUGHNESS = mix(0.8, 0.35, cap);
}
