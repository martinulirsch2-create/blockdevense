shader_type spatial;
// Baumrinde: Stellen des Original-Atlas, die nicht grün sind (Stamm, Äste), bekommen eine kachelbare Rindentextur.
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D bark : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float scale = 6.0;
uniform float depth = 0.0;     // echte Tiefe der Furchen (Anteil einer Rindenkachel): Parallaxe, nur aus der Nähe
uniform float relief = 0.16;   // Tiefe der Rindenfurchen
uniform bool brown_mask = false;
uniform vec2 trunk_uv = vec2(-1.0);   // Stelle im Atlas, auf der der ganze glatte Stamm liegt (Fichte): dort immer Rinde
uniform float snow = 0.0;   // Schneegebiet: Schnee auf allem, was nach oben zeigt   // Fichte: Nadeln sind matt grün, nur bräunliche Stellen sind Rinde   // Wiederholungen pro Modelleinheit
global uniform float winter;
#include "res://shaders/season.gdshaderinc"
varying vec3 lp;
uniform float flare = 0.75;   // Ausladung der Wurzeln in Metern
uniform float dark_foot = 0.0;   // Birke: unten dunkle, rissige Borke statt Weiß
uniform vec4 foot = vec4(0.0);   // Stammmitte xz, Bodenhöhe, ein Meter (alles in Modelleinheiten): dort läuft der Stamm in Wurzeln aus

// Höhe der Rinde (Helligkeit gegen ihre weiche Umgebung) für Relief und dunkle Furchen
float bark_h(vec3 p, vec3 w) {
	vec3 k = vec3(0.33);
	float a = dot(texture(bark, p.zy).rgb, k) * w.x + dot(texture(bark, p.xz).rgb, k) * w.y + dot(texture(bark, p.xy).rgb, k) * w.z;
	float m = dot(textureLod(bark, p.zy, 5.0).rgb, k) * w.x + dot(textureLod(bark, p.xz, 5.0).rgb, k) * w.y + dot(textureLod(bark, p.xy, 5.0).rgb, k) * w.z;
	return a - m;
}

// Rohe Rindenhelligkeit mit fester Detailstufe (in der Schleife gibt es keine brauchbaren Ableitungen)
float bark_l(vec3 p, vec3 w, float lod) {
	float a = 0.0;
	if (w.x > 0.02) { a += textureLod(bark, p.zy, lod).g * w.x; }
	if (w.y > 0.02) { a += textureLod(bark, p.xz, lod).g * w.y; }
	if (w.z > 0.02) { a += textureLod(bark, p.xy, lod).g * w.z; }
	return a;
}
varying float scov;
varying vec3 ln;

void vertex() {
	if (foot.w > 0.0) {
		vec2 o = VERTEX.xz - foot.xy;
		float up = (VERTEX.y - foot.z) / foot.w;
		float a = atan(o.y, o.x);
		float root = 0.5 + 0.35 * cos(a * 4.0 + 0.7) + 0.2 * cos(a * 7.0 + 2.0);
		VERTEX.xz += o * step(up, 1.3) * exp(-max(up, -0.35) / 0.32) * mix(0.25, 1.0, root) * flare;
	}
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
	vec3 q0 = lp * scale;
	vec3 dx = dFdx(q0);
	vec3 dy = dFdy(q0);
	float deep = 1.0;
	float dk = depth * m * (1.0 - smoothstep(4.0, 7.5, -VERTEX.z)) * smoothstep(0.6, 0.9, COLOR.r);
	if (dk > 0.002) {   // Blick wandert in die Rinde hinein, bis er auf eine Platte oder den Grund einer Furche trifft
		vec3 n0 = normalize(ln);
		vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
		vec3 v = normalize(lp - cam);
		float vn = max(-dot(v, n0), 0.22);
		float lod = max(0.0, textureQueryLod(bark, q0.xy).x) + 1.5;   // geglättete Höhe: feines Korn würde sonst ausfransen
		float mean = bark_l(q0, w, 5.0);
		const float STEPS = 18.0;
		float t0 = 0.0;
		float g0 = -1.0;
		vec3 q = q0;
		for (float i = 0.0; i < STEPS; i++) {
			float t1 = i / STEPS;
			vec3 qn = q0 + v * (t1 * dk / vn);
			float hole = clamp(0.35 - (bark_l(qn, w, lod) - mean) * 2.6, 0.0, 1.0);   // 0 = Platte oben, 1 = tiefste Furche
			float g1 = t1 - hole;
			if (g1 >= 0.0) {
				float f = g0 < 0.0 ? g0 / (g0 - g1) : 0.0;
				t1 = mix(t0, t1, f);
				q = q0 + v * (t1 * dk / vn);
				t0 = t1;
				break;
			}
			t0 = t1;
			g0 = g1;
			q = qn;
		}
		q0 = q;
		deep = mix(1.0, mix(1.12, 0.3, smoothstep(0.1, 0.85, t0)), dk / depth);   // unten kommt kaum Licht hin
	}
	vec3 b = textureGrad(bark, q0.zy, dx.zy, dy.zy).rgb * w.x + textureGrad(bark, q0.xz, dx.xz, dy.xz).rgb * w.y + textureGrad(bark, q0.xy, dx.xy, dy.xy).rgb * w.z;
	b *= deep;
	float near = m * (1.0 - smoothstep(9.0, 16.0, -VERTEX.z));   // Relief nur aus der Nähe
	if (near > 0.0) {
		vec3 n = normalize(ln);
		vec3 e1 = normalize(cross(n, abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 e2 = cross(n, e1);
		vec3 q = q0;
		float h = bark_h(q, w);
		float d = 0.006;
		vec3 g = (e1 * (bark_h(q + e1 * d, w) - h) + e2 * (bark_h(q + e2 * d, w) - h)) / d;
		NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n - g * relief, 0.0)).xyz), near));
		b *= mix(1.0, clamp(1.0 + h * 3.0, 0.35, 1.35), near);
	}
	if (dark_foot > 0.0 && foot.w > 0.0) {
		float up = (lp.y - foot.z) / foot.w;
		float rag = dot(texture(bark, vec2(atan(lp.z - foot.y, lp.x - foot.x) * 0.32, lp.y * scale * 0.35)).rgb, vec3(0.33));
		b *= mix(vec3(1.0), vec3(0.34, 0.3, 0.27), dark_foot * (1.0 - smoothstep(0.2, 2.6, up + (rag - 0.5) * 3.0)));
	}
	ALBEDO = mix(o.rgb, b * tint.rgb, m) * mix(vec3(0.3, 0.2, 0.15), vec3(1.0), COLOR.r);   // dünne Birkenzweige sind braun (Vertexfarbe)
	float snow2 = max(snow, scov);   // Winter: Schnee auch außerhalb des Schneegebiets
	if (snow2 > 0.0) {
		float up = normalize(ln).y;
		float speck = fract(sin(dot(floor(lp * 40.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float sk = snow2 * smoothstep(0.15, 0.55, up + (speck - 0.5) * 0.3);
		float blow = normalize((MODEL_MATRIX * vec4(ln, 0.0)).xyz).x * 0.8 + (fract(sin(dot(floor(lp.xy * vec2(60.0, 22.0)), vec2(41.3, 289.1))) * 4758.5) - 0.5) * 0.7 + (bark_h(q0, w) * 2.0);
		sk = max(sk, snow2 * m * smoothstep(0.35, 0.75, blow) * 0.9);   // angewehter Schnee auf der Wetterseite des Stamms
		ALBEDO = mix(ALBEDO, dot(ALBEDO, vec3(0.35, 0.5, 0.15)) * vec3(1.12, 0.98, 0.88), snow2 * m * 0.6);   // Kälte bleicht die Rinde
		ALBEDO = mix(ALBEDO, vec3(0.9, 0.93, 0.98), sk);
	}
	ROUGHNESS = 0.92;
}
