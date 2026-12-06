shader_type spatial;
// Teichwasser: sanfte Wellen, bewegte Lichtreflexe, am Rand heller Schaum, von der Seite spiegelnder (Fresnel).
// Schaum steckt in der Vertexfarbe (rot = Nähe zum Ufer), damit kein Tiefenbild nötig ist (läuft auch mit GL Compatibility).
render_mode blend_mix, cull_disabled, specular_schlick_ggx, depth_draw_opaque;

uniform vec3 deep_color : source_color = vec3(0.04, 0.17, 0.3);
uniform vec3 shallow_color : source_color = vec3(0.12, 0.4, 0.46);
uniform vec3 sky_color : source_color = vec3(0.55, 0.7, 0.9);
uniform float night = 0.0;

varying vec3 wpos;
varying float shore;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float waves(vec2 p, float t) {
	return noise(p * 0.9 + vec2(t * 0.35, t * 0.2)) * 0.55 + noise(p * 2.3 - vec2(t * 0.5, -t * 0.3)) * 0.3 + noise(p * 5.1 + vec2(t * 0.9, t * 0.7)) * 0.15;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shore = COLOR.r;
	VERTEX.y += (sin(wpos.x * 1.3 + TIME * 1.4) + cos(wpos.z * 1.1 + TIME * 1.1)) * 0.025;
}

void fragment() {
	float t = TIME;
	float h = waves(wpos.xz, t);
	float e = 0.08;
	float hx = waves(wpos.xz + vec2(e, 0.0), t);
	float hz = waves(wpos.xz + vec2(0.0, e), t);
	vec3 n = normalize(vec3((h - hx) * 2.2, 1.0, (h - hz) * 2.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 water = mix(deep_color, shallow_color, shore * 0.7 + h * 0.25);
	water = mix(water, sky_color * 0.8, fres * 0.3);
	// Schaumkranz am Ufer, flackert mit den Wellen
	float foam = smoothstep(0.78, 1.0, shore + (noise(wpos.xz * 3.0 + t * 0.6) - 0.5) * 0.35);
	water = mix(water, vec3(0.88, 0.94, 0.96), foam * 0.6);
	ALBEDO = water * mix(0.8, 0.3, night);
	ROUGHNESS = mix(0.04, 0.5, foam);
	SPECULAR = 0.65;
	ALPHA = clamp(0.72 + fres * 0.25 + foam * 0.2, 0.0, 0.97);
}
