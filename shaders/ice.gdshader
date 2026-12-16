shader_type spatial;
// Eissee: bläuliches, glattes Eis mit Rissen (Voronoi-Kanten, im Shader gerechnet) und Glitzerkörnchen.
uniform vec3 tint : source_color = vec3(0.5, 0.66, 0.8);
varying vec3 wpos;

vec2 h2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Abstand zur nächsten Zellkante (klein = auf einem Riss)
float crack_dist(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	vec2 mr = vec2(0.0);
	vec2 mg = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + h2(n + g) - f;
			float d = dot(r, r);
			if (d < md) { md = d; mr = r; mg = g; }
		}
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 r = g + h2(n + g) - f;
			if (dot(mr - r, mr - r) > 0.00001) {
				md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return md;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = wpos.xz;
	float big = crack_dist(q * 0.28);
	float fine = crack_dist(q * 0.9 + 3.7);
	float crack = 1.0 - smoothstep(0.0, 0.03, big);
	float hair = (1.0 - smoothstep(0.0, 0.02, fine)) * 0.5;
	float cloud = 0.5 + 0.5 * sin(q.x * 0.31 + sin(q.y * 0.23) * 2.0) * sin(q.y * 0.27 + 1.3);
	vec3 col = tint * (0.72 + cloud * 0.3);
	col = mix(col, vec3(0.9, 0.95, 1.0), crack * 0.8);   // Risse: weiße Bruchkanten
	col = mix(col, tint * 0.5, hair);                     // feine dunkle Haarrisse
	vec2 g = floor(q * 9.0);
	float h = h2(g).x;
	vec3 vdir = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float tw = fract(h * 13.7 + dot(vdir.xz, vec2(3.1, 2.3)) * 2.0);
	float glint = step(0.985, h) * smoothstep(0.8, 1.0, tw);   // Glitzern je nach Blickwinkel
	ALBEDO = col;
	ROUGHNESS = mix(0.22, 0.6, crack);
	SPECULAR = 0.5;
	EMISSION = vec3(0.9, 0.95, 1.0) * glint * 1.5;
}
