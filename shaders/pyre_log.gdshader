shader_type spatial;
// Scheite: Rinde, Spaltflächen mit Faser, an den Enden Jahresringe (scripts/log_look.gd). COLOR.r = wie verkohlt,
// COLOR.g = 0 Rinde / 0,5 Spaltfläche / 1 Schnittfläche, COLOR.b = Zufall je Scheit. Glut pulsiert in den Rissen.
render_mode cull_disabled;
uniform sampler2D bark : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float spirit = 0.0;
uniform float power = 1.0;    // tagsüber keine Glut

void fragment() {
	float n = texture(noise, UV * vec2(0.5, 0.35) + COLOR.b).r;
	float fine = texture(noise, UV * vec2(9.0, 0.7) + COLOR.b * 3.0).r;
	vec3 col;
	float high;   // Höhe für das Relief
	if (COLOR.g < 0.25) {
		vec3 b = texture(bark, UV).rgb;
		col = b * mix(vec3(0.62, 0.56, 0.5), vec3(0.85, 0.7, 0.55), COLOR.b);
		high = n * 0.01;
	} else if (COLOR.g < 0.75) {   // frisch gespalten: helle Längsfaser
		float fib = smoothstep(0.3, 0.7, fine);
		col = mix(vec3(0.52, 0.33, 0.17), vec3(0.33, 0.19, 0.09), fib * 0.75 + 0.25 * n) * mix(0.85, 1.1, COLOR.b);
		high = -fib * 0.004;
	} else {   // Jahresringe, zum Rand die dunkle Rinde, Trockenrisse vom Kern nach außen
		vec2 q = UV - vec2(0.5);
		float r = length(q) * 2.0;
		float wob = texture(noise, UV * 0.4 + COLOR.b).r;
		float ring = 0.5 + 0.5 * sin(r * 40.0 + wob * 9.0);
		col = mix(vec3(0.55, 0.36, 0.19), vec3(0.3, 0.17, 0.08), ring * 0.85) * mix(0.8, 1.05, COLOR.b);
		float a = atan(q.y, q.x) + COLOR.b * 6.0;
		float split = smoothstep(0.93, 0.995, cos(a * 3.0 + wob * 1.5)) * smoothstep(0.08, 0.3, r) * (1.0 - smoothstep(0.6, 0.95, r));
		col *= 1.0 - 0.75 * split;
		col = mix(col, vec3(0.13, 0.09, 0.06), smoothstep(0.88, 0.95, r));
		high = -split * 0.01;
	}
	float burn = clamp(COLOR.r * 1.35 + (n - 0.5) * 0.8 * smoothstep(0.02, 0.3, COLOR.r), 0.0, 1.0);
	// Holzkohle: schwarz mit rechteckigen Rissen, an den Kanten graue Asche
	vec2 cell = UV * vec2(COLOR.g > 0.75 ? 7.0 : 12.0, 16.0) + (n - 0.5) * 1.5;
	vec2 g = abs(fract(cell) - 0.5);
	float gap = smoothstep(0.38, 0.49, max(g.x, g.y));
	vec3 coal = mix(vec3(0.035, 0.032, 0.03), vec3(0.008), gap) + vec3(0.16, 0.155, 0.15) * smoothstep(0.62, 0.8, fine) * (1.0 - gap);
	float ck = smoothstep(0.35, 0.7, burn);
	col = mix(col, col * vec3(0.4, 0.3, 0.24), smoothstep(0.1, 0.4, burn));   // angesengter Rand
	ALBEDO = mix(col, coal, ck);
	high = mix(high, -gap * 0.012, ck);
	ROUGHNESS = 0.92;
	// Relief aus der Höhe, ohne Tangenten
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(high) * r1 + dFdy(high) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad * (1.0 - smoothstep(6.0, 14.0, -VERTEX.z)));
	float pulse = 0.55 + 0.45 * sin(TIME * 1.3 + n * 14.0);
	float crack = 1.0 - smoothstep(0.0, 0.05, abs(texture(noise, UV * vec2(1.1, 0.8) - COLOR.b).r - 0.5));
	EMISSION = mix(vec3(1.0, 0.24, 0.03), vec3(1.0, 0.55, 0.16), spirit) * max(crack, gap * 0.7) * smoothstep(0.5, 0.95, burn) * pulse * 3.0 * power;
}
