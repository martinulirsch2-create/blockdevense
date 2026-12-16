shader_type spatial;
// Blöcke aus dem Texturatlas mit PBR: Höhe, Rauheit und Metall stehen im zweiten Atlas (pbr: r = Höhe,
// g = Rauheit, b = Metall). Parallax Occlusion Mapping lässt Fugen, Risse und Erzbrocken in die Tiefe gehen.
// Der Strahl bleibt in seiner Kachel (keine fremden Pixel vom Nachbarn), die Blockkanten ändern sich nicht.
// Die Tangenten kommen aus den Bildschirm-Ableitungen: die Netze brauchen keine eigenen Tangenten.
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D pbr : filter_nearest, repeat_disable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float tiles = 20.0;
uniform float depth = 0.035;       // wie tief die dunkelsten Stellen gehen (in Kachelbreiten)
uniform float bump = 1.0;          // Stärke der Normalen aus der Höhe
uniform float pom_far = 16.0;      // ab hier (Meter) kein Parallax mehr, nur noch Normalen
uniform float texel = 16.0;        // Pixel je Kachel
uniform float sway = 0.0;          // Bäume: Krone schwankt im Wind (0 = steht still)
// Bauraster (nur Gelände): Linien auf den Kachelgrenzen um den Bauplatz, Fußabdruck und Böschung getönt
uniform float grid_on = 0.0;
uniform vec2 grid_center = vec2(0.0);
uniform float grid_radius = 9.0;
uniform vec4 grid_fp = vec4(0.0);  // Fußabdruck: x0, z0, x1, z1 (Welt)
uniform float grid_falloff = 0.0;  // Breite der Böschung in Kacheln
uniform float grid_ok = 1.0;

varying vec3 wpos;

// Gleiche Lage -> gleiche Verschiebung: benachbarte Würfel bleiben lückenlos zusammen.
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (sway > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float k = sway * smoothstep(2.0, 6.5, VERTEX.y);
		float t = TIME * 1.3 + MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.23;
		VERTEX.x += k * (0.07 * sin(t) + 0.025 * sin(t * 2.7 + wp.y * 1.3 + wp.z));
		VERTEX.z += k * (0.05 * sin(t * 0.8 + 1.7) + 0.02 * sin(t * 3.1 + wp.x));
	}
}

vec2 to_atlas(vec2 luv, float tile) {
	vec2 c = clamp(luv, vec2(0.001), vec2(0.999));
	return vec2((tile + c.x) / tiles, c.y);
}

float height_at(vec2 luv, float tile) {
	return texture(pbr, to_atlas(luv, tile)).r;
}

void fragment() {
	float tile = floor(UV.x * tiles);
	vec2 luv = vec2(UV.x * tiles - tile, UV.y);
	vec3 N = normalize(NORMAL);
	// Tangentenraum aus den Ableitungen von Lage und Kachel-UV
	vec3 dp1 = dFdx(VERTEX);
	vec3 dp2 = dFdy(VERTEX);
	vec2 duv1 = dFdx(UV) * vec2(tiles, 1.0);
	vec2 duv2 = dFdy(UV) * vec2(tiles, 1.0);
	vec3 dp2perp = cross(dp2, N);
	vec3 dp1perp = cross(N, dp1);
	vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;
	float inv = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-12));
	T *= inv;
	B *= inv;
	float dist = length(VERTEX);
	float fade = 1.0 - smoothstep(pom_far * 0.6, pom_far, dist);
	if (tile > 0.5 && fade > 0.0) {
		vec3 V = normalize(-VERTEX);
		vec3 vt = vec3(dot(V, T), dot(V, B), dot(V, N));
		float steps = mix(14.0, 5.0, clamp(abs(vt.z), 0.0, 1.0));
		vec2 shift = vt.xy / max(abs(vt.z), 0.2) * depth * fade;
		vec2 delta = shift / steps;
		float layer = 1.0 / steps;
		float cur = 0.0;
		vec2 p = luv;
		float d = 1.0 - height_at(p, tile);
		for (int i = 0; i < 16; i++) {
			if (cur >= d) {
				break;
			}
			p -= delta;
			p = clamp(p, vec2(0.001), vec2(0.999));
			d = 1.0 - height_at(p, tile);
			cur += layer;
		}
		luv = p;
	}
	vec2 auv = to_atlas(luv, tile);
	vec3 px = texture(pbr, auv).rgb;
	// Normale aus den Höhen der Nachbarpixel in derselben Kachel
	float e = 1.0 / texel;
	float hx = height_at(luv + vec2(e, 0.0), tile) - height_at(luv - vec2(e, 0.0), tile);
	float hy = height_at(luv + vec2(0.0, e), tile) - height_at(luv - vec2(0.0, e), tile);
	float nk = bump * (0.35 + 0.65 * fade) * step(0.5, tile);
	vec3 n = normalize(N - (T * hx + B * hy) * nk);
	NORMAL = n;
	ALBEDO = albedo_color.rgb * COLOR.rgb * texture(atlas, auv).rgb;
	ROUGHNESS = px.g;
	METALLIC = px.b;
	SPECULAR = 0.35;
	if (grid_on > 0.5) {
		float r = length(wpos.xz - grid_center);
		float a = 1.0 - smoothstep(grid_radius * 0.6, grid_radius, r);
		vec2 g = abs(fract(wpos.xz) - 0.5);           // 0,5 auf der Kachelkante
		vec2 w = fwidth(wpos.xz) * 1.2;
		float line = max(smoothstep(0.5 - w.x, 0.5, g.x), smoothstep(0.5 - w.y, 0.5, g.y));
		vec3 ok_col = grid_ok > 0.5 ? vec3(0.35, 0.95, 0.45) : vec3(1.0, 0.3, 0.25);
		// Abstand zum Fußabdruck in Kacheln (0 = drin)
		vec2 dd = max(max(grid_fp.xy - wpos.xz, wpos.xz - grid_fp.zw), vec2(0.0));
		float dfp = max(dd.x, dd.y);
		float in_fp = 1.0 - step(0.001, dfp);
		float in_fall = (1.0 - in_fp) * (1.0 - step(grid_falloff, dfp)) * step(0.01, grid_falloff);
		ALBEDO = mix(ALBEDO, ok_col, in_fp * 0.35 + in_fall * 0.12);
		ALBEDO = mix(ALBEDO, mix(vec3(1.0), ok_col, in_fp), line * a * mix(0.35, 0.8, in_fp));
		EMISSION = ok_col * line * a * in_fp * 0.25;
	}
}
