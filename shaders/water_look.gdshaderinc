// Gemeinsames Aussehen von See, Bach und lebendigem Wasser: feine Wellen mit genauer Neigung, klarer Grund mit
// Lichtbrechung, Schlucken nach Farbe (Rot zuerst) und Lichtnetze am Boden. Braucht screen_tex/depth_tex (water_mirror).
float wl_hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }

vec3 wl_noise(vec2 p) {   // Wert und Neigung in einem
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	float a = wl_hash(i);
	float b = wl_hash(i + vec2(1.0, 0.0));
	float c = wl_hash(i + vec2(0.0, 1.0));
	float d = wl_hash(i + vec2(1.0, 1.0));
	return vec3(a + (b - a) * u.x + (c - a) * u.y + (a - b - c + d) * u.x * u.y,
		du * (vec2(b - a, c - a) + (a - b - c + d) * u.yx));
}

// x = Höhe 0..1, yz = Neigung. foot = Größe eines Bildpunkts auf dem Wasser: was feiner ist, fällt weg statt zu flimmern.
vec3 wave_field(vec2 p, float t, float foot) {
	vec3 s = vec3(0.0);
	mat2 r = mat2(1.0);
	const mat2 turn = mat2(vec2(0.28, 0.96), vec2(-0.96, 0.28));
	float f = 0.8;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		float w = 1.0 - smoothstep(0.3, 0.8, foot * f);
		vec3 d = wl_noise(r * p * f + vec2(0.31, 0.22) * t * (1.0 + float(i) * 0.75) + float(i) * 7.3);
		s.x += mix(0.5, d.x, w) * amp;
		s.yz += (d.yz * r) * f * amp * w;
		r = turn * r;
		f *= 2.2;
		amp *= 0.47;
	}
	return s;
}

// Lichtnetz der Wellen am Grund: 0..1
float wl_caustic(vec2 p, float t) {
	vec2 w = wl_noise(p * 0.7 + t * 0.12).yz * 0.16;
	float a = 1.0 - abs(wl_noise((p + w) * 1.7 + vec2(t * 0.35, -t * 0.2)).x * 2.0 - 1.0);
	float b = 1.0 - abs(wl_noise((p.yx - w) * 2.1 + vec2(-t * 0.25, t * 0.3)).x * 2.0 - 1.0);
	return smoothstep(0.78, 1.0, a) * 0.6 + smoothstep(0.78, 1.0, b) * 0.6;
}

const vec3 WL_SOAK = vec3(0.95, 0.36, 0.30);   // je Meter

// Was vom Grund durchs Wasser zu sehen ist (schon beleuchtet, also als EMISSION); a = wie viel davon noch durchkommt
vec4 water_through(vec2 suv, vec3 vpos, vec2 bend, float vert, mat4 inv_proj, mat4 inv_view, float t, float dim) {
	vec2 at = suv + bend * clamp(vert, 0.0, 1.2) / max(1.0, -vpos.z);
	float z = textureLod(depth_tex, at, 0.0).r;
	vec4 q = inv_proj * vec4(at * 2.0 - 1.0, z, 1.0);
	if (q.z / q.w > vpos.z - 0.02) {   // dort steht etwas vor dem Wasser
		at = suv;
		q = inv_proj * vec4(at * 2.0 - 1.0, textureLod(depth_tex, at, 0.0).r, 1.0);
	}
	vec3 ground = q.xyz / q.w;
	vec3 through = exp(-WL_SOAK * min(distance(ground, vpos), 40.0));
	vec3 col = textureLod(screen_tex, at, 0.0).rgb;
	float near = 1.0 - smoothstep(18.0, 40.0, -vpos.z);
	if (near > 0.0 && vert > 0.04) {
		col *= 1.0 + wl_caustic((inv_view * vec4(ground, 1.0)).xz, t) * near * smoothstep(0.04, 0.3, vert) * (1.0 - dim) * 0.9;
	}
	return vec4(col * through, dot(through, vec3(0.3, 0.4, 0.3)));
}
