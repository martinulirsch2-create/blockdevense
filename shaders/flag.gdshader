shader_type spatial;
render_mode cull_disabled;
// Fahne im Wind: UV.x läuft vom Mast (0) zur Spitze (1), UV.y von oben nach unten. Schwalbenschwanz, goldener Rand und Raute.
uniform vec3 cloth : source_color = vec3(0.55, 0.05, 0.05);
uniform vec3 trim : source_color = vec3(0.78, 0.55, 0.16);
uniform float wind = 1.0;
uniform float wind_time = 0.0;   // aufsummiert in world.gd: TIME * wind ließe die Fahne bei Wetterwechsel zittern
uniform float len = 2.0;
uniform float sway = 1.0;   // klein: hängendes Tuch

void vertex() {
	float at = NODE_POSITION_WORLD.x * 0.37 + NODE_POSITION_WORLD.z * 0.53;
	float k = UV.x;
	float t = TIME * 2.2 + wind_time * 1.6 + at;
	float hang = mix(0.35, 1.0, clamp(sway, 0.0, 1.0));   // hängendes Tuch schwingt nur wenig, sonst schlägt es durch die Wand dahinter
	float a = k * len * (0.07 + 0.045 * wind) * hang;
	float w = sin(t - k * 5.5 + UV.y * 1.2) * a + sin(t * 1.9 - k * 10.0) * a * 0.3;
	float turn = sin(TIME * 0.43 + at) * 0.45 + sin(TIME * 0.97 + at * 2.0) * 0.15;
	turn *= sway;   // der Wind dreht ein wenig
	vec3 p = VERTEX;
	p.x += w;
	p.y -= sway * k * k * len * mix(0.3, 0.07, clamp(wind, 0.0, 1.0));   // bei wenig Wind hängt sie durch
	p.xz = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn))) * p.xz;
	VERTEX = p;
	float dw = cos(t - k * 5.5 + UV.y * 1.2) * -5.5 * (0.07 + 0.045 * wind) * k * hang;
	NORMAL = normalize(vec3(cos(turn), 0.0, -sin(turn)) + vec3(sin(turn), 0.0, cos(turn)) * -dw);
}

void fragment() {
	float y = abs(UV.y - 0.5) * 2.0;
	if (UV.x > 0.72 + 0.28 * y) {
		discard;
	}
	float edge = max(max(step(0.86, y), step(UV.x, 0.05)), step(0.64 + 0.28 * y, UV.x));
	float d = abs(UV.x - 0.34) * 2.4 + y;
	float sign_ = step(d, 0.52) - step(d, 0.32);
	float weave = 0.93 + 0.07 * sin(UV.x * 260.0) * sin(UV.y * 180.0);
	ALBEDO = mix(cloth, trim, max(edge, sign_)) * weave;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
