shader_type spatial;
// Steinerne Figur: Falten, Gesicht und Rüstung aus der Bemalung des Modells, entfärbt, dazu Steinkorn, Staub oben und Moos unten.
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.5);
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float l = dot(texture(paint, UV).rgb, vec3(0.35, 0.5, 0.15));
	float g = texture(grain, UV * 5.0).g;
	vec3 c = tint * (0.5 + 1.1 * smoothstep(0.0, 0.55, l)) * (0.8 + 0.4 * g);
	c = mix(c, tint * 1.45, 0.4 * smoothstep(0.5, 1.0, wn.y));   // Staub
	// Relief aus den Helligkeiten der Bemalung
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	float hx = dFdx(l), hy = dFdy(l);
	vec3 r1 = cross(dy, NORMAL), r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (hx * r1 + hy * r2);
	NORMAL = normalize(abs(det) * NORMAL - 0.02 * grad);
	ALBEDO = c;
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
}
