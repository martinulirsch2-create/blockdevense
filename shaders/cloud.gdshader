shader_type spatial;
// Wolke aus Bauschen: jedes Viereck dreht sich zur Kamera (Mitte in VERTEX, Ecke in UV2). Der Umriss wird von Rauschen in
// Weltlage angefressen, dadurch verschmelzen die Bausche zu einer Form. Licht: sonnige Seite hell, Unterseite dunkel,
// dünne Ränder leuchten gegen die Sonne.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;

uniform sampler2D puff : filter_linear_mipmap, repeat_enable;   // nahtloses Rauschen
uniform vec4 tint : source_color = vec4(1.0);
uniform float grow = 1.0;   // Regen/Sturm: größere, dichtere Haufen
uniform float cover = 1.0;  // 0 = keine Wolken (Sonnenschein)
global uniform vec4 sun_glow;

varying float born;   // jeder Bausch entsteht zu seiner eigenen Zeit: die Decke wächst, statt auf einmal da zu sein
varying vec3 wp;
varying float seed;

void vertex() {
	float r = fract(sin(dot(VERTEX.xz + NODE_POSITION_WORLD.zz, vec2(12.9898, 78.233))) * 43758.5453);
	seed = r;
	born = smoothstep(r * 0.75, r * 0.75 + 0.25, cover);
	vec2 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	born *= 1.0 - smoothstep(330.0, 410.0, max(abs(at.x), abs(at.y)));   // am Rand der Welt ausblenden (dort springt die Wolke zurück)
	vec4 c = MODELVIEW_MATRIX * vec4(VERTEX * vec3(grow, 1.0, grow), 1.0);
	c.xy += UV2 * grow * mix(0.7, 1.3, born);
	wp = (INV_VIEW_MATRIX * c).xyz;
	POSITION = PROJECTION_MATRIX * c;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	if (r > 1.0) { discard; }
	vec2 drift = vec2(TIME * 0.0011, 0.0);
	vec2 k = vec2(wp.x + wp.y * 0.6, wp.z + wp.y * 0.8);
	float n = texture(puff, k * 0.0052 - drift).r * 0.6 + texture(puff, k * 0.019 + drift * 2.0 + seed * 0.13).r * 0.4;
	n = clamp((n - 0.5) * 1.7 + 0.5, 0.0, 1.0);
	float d = (1.0 - r * r) * 1.0 - (1.0 - n) * 0.95 - (1.0 - born) * 0.8;   // entsteht aus Fetzen, nicht als blasser Kreis
	float a = smoothstep(0.0, 0.34, d);
	vec3 nv = normalize(vec3(q, sqrt(max(0.0, 1.0 - r * r)) + 0.25) + vec3(n - 0.5) * 0.9);
	vec3 nw = (INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz;
	vec3 sd = normalize(sun_glow.xyz + vec3(0.0, 0.001, 0.0));
	float lit = clamp(dot(nw, sd) * 0.5 + 0.5, 0.0, 1.0);
	float bottom = smoothstep(-0.7, 0.5, nw.y + (n - 0.5));
	float body = mix(0.58, 1.0, bottom) * mix(0.8, 1.12, lit) * COLOR.r;
	vec3 view = normalize(wp - CAMERA_POSITION_WORLD);
	float rim = pow(clamp(dot(view, sd), 0.0, 1.0), 7.0) * (1.0 - smoothstep(0.1, 0.8, a)) * sun_glow.w;
	ALBEDO = tint.rgb * body * mix(vec3(0.93, 0.96, 1.04), vec3(1.02, 1.0, 0.97), lit) + vec3(1.0, 0.9, 0.7) * rim;
	ALPHA = a * COLOR.a * tint.a * smoothstep(0.0, 0.3, born) * 0.92;
}
