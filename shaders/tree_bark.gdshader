shader_type spatial;
// Baumrinde: Stellen des Original-Atlas, die nicht grün sind (Stamm, Äste), bekommen eine kachelbare Rindentextur.
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D bark : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float scale = 6.0;
uniform float relief = 0.16;   // Tiefe der Rindenfurchen
uniform bool brown_mask = false;
uniform vec2 trunk_uv = vec2(-1.0);   // Stelle im Atlas, auf der der ganze glatte Stamm liegt (Fichte): dort immer Rinde
uniform float snow = 0.0;   // Schneegebiet: Schnee auf allem, was nach oben zeigt   // Fichte: Nadeln sind matt grün, nur bräunliche Stellen sind Rinde   // Wiederholungen pro Modelleinheit
global uniform float winter;
#include "res://shaders/season.gdshaderinc"
varying vec3 lp;

// Höhe der Rinde (Helligkeit gegen ihre weiche Umgebung) für Relief und dunkle Furchen
float bark_h(vec3 p, vec3 w) {
	vec3 k = vec3(0.33);
	float a = dot(texture(bark, p.zy).rgb, k) * w.x + dot(texture(bark, p.xz).rgb, k) * w.y + dot(texture(bark, p.xy).rgb, k) * w.z;
	float m = dot(textureLod(bark, p.zy, 5.0).rgb, k) * w.x + dot(textureLod(bark, p.xz, 5.0).rgb, k) * w.y + dot(textureLod(bark, p.xy, 5.0).rgb, k) * w.z;
	return a - m;
}
varying float scov;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	scov = season_cover((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz).x;
	ln = NORMAL;
}

void fragment() {
	vec4 o = texture(atlas, UV);
	float green = o.g - max(o.r, o.b);
	float m = brown_mask ? smoothstep(0.01, 0.06, o.r - o.g) : 1.0 - smoothstep(0.03, 0.10, green);
	m = distance(UV, trunk_uv) < 0.002 ? 1.0 : m;
	vec3 w = pow(abs(normalize(ln)), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 b = texture(bark, lp.zy * scale).rgb * w.x + texture(bark, lp.xz * scale).rgb * w.y + texture(bark, lp.xy * scale).rgb * w.z;
	float near = m * (1.0 - smoothstep(9.0, 16.0, -VERTEX.z));   // Relief nur aus der Nähe
	if (near > 0.0) {
		vec3 n = normalize(ln);
		vec3 e1 = normalize(cross(n, abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 e2 = cross(n, e1);
		vec3 q = lp * scale;
		float h = bark_h(q, w);
		float d = 0.006;
		vec3 g = (e1 * (bark_h(q + e1 * d, w) - h) + e2 * (bark_h(q + e2 * d, w) - h)) / d;
		NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n - g * relief, 0.0)).xyz), near));
		b *= mix(1.0, clamp(1.0 + h * 3.0, 0.35, 1.35), near);
	}
	ALBEDO = mix(o.rgb, b * tint.rgb, m) * mix(vec3(0.3, 0.2, 0.15), vec3(1.0), COLOR.r);   // dünne Birkenzweige sind braun (Vertexfarbe)
	float snow2 = max(snow, scov);   // Winter: Schnee auch außerhalb des Schneegebiets
	if (snow2 > 0.0) {
		float up = normalize(ln).y;
		float speck = fract(sin(dot(floor(lp * 40.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float sk = snow2 * smoothstep(0.15, 0.55, up + (speck - 0.5) * 0.3);
		ALBEDO = mix(ALBEDO, vec3(0.9, 0.93, 0.98), sk);
	}
	ROUGHNESS = 0.92;
}
