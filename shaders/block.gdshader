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

// Gleiche Lage -> gleiche Verschiebung: benachbarte Würfel bleiben lückenlos zusammen.
void vertex() {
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
}
