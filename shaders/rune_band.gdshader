shader_type spatial;
// Senkrechtes Band eingemeißelter Runen (aus wenigen Strichen je Zeichen); glimmt langsam auf und ab, nachts deutlicher.
render_mode cull_back, shadows_disabled;
uniform vec4 glow : source_color = vec4(0.62, 0.28, 1.0, 1.0);
uniform float count = 7.0;   // Zeichen übereinander
uniform float power = 2.2;
varying float seed;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	seed = floor(fract(dot(o.xz, vec2(0.37, 0.71))) * 50.0);
}

float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0));
}

void fragment() {
	float row = floor(UV.y * count);
	vec2 p = vec2(UV.x * 2.0 - 1.0, fract(UV.y * count) * 2.0 - 1.0) * vec2(1.0, 1.15);
	float n = row + seed * 13.0;
	float d = seg(p, vec2(-0.1, -0.8), vec2(-0.1, 0.8));   // Stab, davon gehen zwei bis drei Äste ab
	for (int i = 0; i < 3; i++) {
		float r = h1(n * 3.7 + float(i) * 1.9);
		float side = h1(n + float(i) * 5.3) > 0.4 ? 0.62 : -0.68;
		float y0 = mix(-0.75, 0.6, floor(r * 4.0) / 3.0);
		if (i < 2 || r > 0.5) {
			d = min(d, seg(p, vec2(-0.1, y0), vec2(side, y0 + (h1(r * 91.0) > 0.5 ? 0.45 : -0.4))));
		}
	}
	float line = 1.0 - smoothstep(0.07, 0.13, d);
	float halo = exp(-d * 7.0) * 0.35;
	if (line + halo < 0.05) {
		discard;
	}
	float beat = 0.55 + 0.45 * sin(TIME * 0.7 - row * 0.55 + seed);
	ALBEDO = vec3(0.03);
	EMISSION = glow.rgb * (line * power + halo) * (0.35 + 0.65 * beat);
	ALPHA = clamp(line + halo, 0.0, 1.0);
	ROUGHNESS = 0.9;
}
