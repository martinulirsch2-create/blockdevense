shader_type spatial;
// Grashalme und Blumen: wiegen sich im Wind (Spitzen mehr als der Fuß), unten dunkler, oben heller.
// Der Wind kommt einheitlich aus einer Richtung, Böen wandern als Wellen übers Feld.
render_mode cull_disabled, specular_disabled;

uniform float wind = 0.3;        // 0 ruhig ... 1 Sturm (weather_k)
uniform float lift = 0.0;        // Höhe des Mesh-Ursprungs über dem Boden (Blüten, Stiele)
uniform float height = 0.45;     // ab dieser Höhe voller Ausschlag
uniform float shade = 1.0;       // 1: Halme unten dunkel, 0: gleichmäßig (Blüten)

varying float hgt;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float base_y = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).y;
	hgt = clamp((wp.y - base_y + lift) / height, 0.0, 1.0);
	float t = TIME * (1.1 + wind * 1.6);
	vec2 dir = normalize(vec2(0.85, 0.45));
	float gust = sin(dot(wp.xz, dir) * 0.18 - t * 0.9) * 0.5 + 0.5;          // Böe wandert übers Feld
	float flutter = sin(t * 2.7 + wp.x * 1.7 + wp.z * 1.3) * 0.3;
	float amt = (0.04 + wind * 0.16) * (0.4 + gust * 0.9 + flutter) * hgt * hgt;
	vec3 push = vec3(dir.x, 0.0, dir.y) * amt;
	push.y = -amt * 0.35;   // beim Biegen etwas tiefer
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	float k = mix(1.0, mix(0.5, 1.18, hgt), shade);
	ALBEDO = COLOR.rgb * k;
	ROUGHNESS = 0.9;
	// leicht durchscheinend wirken: Rückseite nicht schwarz
	BACKLIGHT = vec3(0.25) * COLOR.rgb;
}
