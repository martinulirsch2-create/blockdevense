// Wolkenschatten: langsam mit dem Wind wandernde, weiche Flecken über Wiese und Gelände.
// cloud_shadow = (Windrichtung x, z, Zeit, Stärke); Stärke 0 = aus (Nacht, Tests).
global uniform vec4 cloud_shadow;

float _cs_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float _cs_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(_cs_hash(i), _cs_hash(i + vec2(1.0, 0.0)), f.x), mix(_cs_hash(i + vec2(0.0, 1.0)), _cs_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 0 = Sonne, 1 = voller Wolkenschatten (mal Stärke)
float cloud_shade(vec2 xz) {
	if (cloud_shadow.w <= 0.0) {
		return 0.0;
	}
	vec2 p = xz * 0.011 - cloud_shadow.xy * cloud_shadow.z * 0.035;
	float n = _cs_noise(p) * 0.65 + _cs_noise(p * 2.3 + 17.0) * 0.35;
	return smoothstep(0.52, 0.68, n) * cloud_shadow.w;
}
