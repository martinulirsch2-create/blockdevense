shader_type spatial;
render_mode cull_back, shadows_disabled;
// Fallgrube: Blick in ein gerechnetes Loch unter einer flachen Platte (Erdwände, Pfähle am Grund). Das Gelände bleibt heil.
uniform float half_w = 0.9;
uniform float deep = 1.7;
varying vec3 lp;
varying vec3 lc;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float stakes(vec3 p) {   // angespitzte Pfähle
	float d = 9.0;
	for (int i = 0; i < 7; i++) {
		vec2 c = vec2(hash(vec2(float(i), 1.3)) - 0.5, hash(vec2(float(i), 7.1)) - 0.5) * 1.35;
		float h = 0.65 + 0.3 * hash(vec2(float(i), 4.0));
		float y = p.y + deep;
		c += (vec2(hash(vec2(float(i), 9.0)), hash(vec2(float(i), 11.0))) - 0.5) * 0.3 * y;
		float r = 0.06 * clamp((h - y) / 0.25, 0.0, 1.0);
		d = min(d, max(length(p.xz - c) - r, y - h));
	}
	return d * 0.7;
}
void vertex() {
	lp = VERTEX;
	lc = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	float edge = half_w - 0.02 - 0.14 * noise(lp.xz * 5.0) - 0.05 * noise(lp.xz * 17.0);
	float rim = max(abs(lp.x), abs(lp.z));
	float corner = length(max(abs(lp.xz) - edge + 0.35, 0.0)) - 0.35;
	if (corner > 0.0) discard;
	vec3 dir = normalize(lp - lc);
	float t = 0.0;
	float hit = -1.0;
	vec3 inv = 1.0 / dir;
	vec3 far = max((vec3(-edge, -deep, -edge) - lp) * inv, (vec3(edge, 0.0, edge) - lp) * inv);
	float tw = min(min(far.x, far.y), far.z);
	for (int i = 0; i < 28; i++) {
		float d = stakes(lp + dir * t);
		if (d < 0.008) { hit = t; break; }
		t += d;
		if (t > tw) break;
	}
	vec3 p = lp + dir * (hit >= 0.0 ? hit : tw);
	vec2 uv = far.y < min(far.x, far.z) ? p.xz : vec2(far.x < far.z ? p.z : p.x, p.y);
	float n = noise(uv * 6.0) * 0.5 + noise(uv * 19.0) * 0.35 + noise(uv * 47.0) * 0.15;
	vec3 col = mix(vec3(0.05, 0.034, 0.02), vec3(0.15, 0.1, 0.06), n);
	if (hit >= 0.0) col = mix(vec3(0.3, 0.2, 0.1), vec3(0.5, 0.38, 0.22), noise(vec2(p.y * 30.0, p.x * 9.0)));
	col *= mix(1.0, 0.28, clamp(-p.y / deep, 0.0, 1.0));   // unten dunkel
	col *= smoothstep(-0.16, -0.02, corner) * -0.35 + 1.0;
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
}
