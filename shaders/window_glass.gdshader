shader_type spatial;
render_mode unshaded;
// Fenster der begehbaren Häuser (house_room.gd): Rautenscheiben in Blei, dahinter verschwommen Himmel, Bäume und Wiese.
// Das Zimmer liegt unter der Welt, die Aussicht ist deshalb gemalt; sie wandert mit dem Blick mit.
uniform float day = 1.0;
uniform vec3 land : source_color = vec3(0.3, 0.42, 0.16);
uniform vec3 sun : source_color = vec3(1.0);   // Abendrot
varying vec3 at;
varying vec3 eye;

float h2(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	at = VERTEX;
	eye = VERTEX - (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec2 q = vec2(at.x * 1.25, at.y);
	vec2 r = vec2(q.x + q.y, q.x - q.y) / 0.3;   // Rauten
	vec2 id = floor(r);
	vec2 f = fract(r);
	float e = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float w = fwidth(r.x) + fwidth(r.y);
	float lead = 1.0 - smoothstep(0.03, 0.045 + w * 0.5, e);
	vec2 tilt = vec2(h2(id), h2(id + 9.0)) - 0.5;   // jede Scheibe sitzt etwas schief und ist wellig
	vec3 d = normalize(eye);
	vec2 o = at.xy * 0.5 + d.xy / max(abs(d.z), 0.25) * 1.2 + tilt * 0.13 + vec2(0.0, 0.42) + (noise(at.xy * 16.0) - 0.5) * 0.07;
	float hill = 0.12 + 0.3 * noise(vec2(o.x * 1.6, 2.0)) + 0.1 * noise(vec2(o.x * 6.0, 7.0));
	vec3 sky = mix(vec3(0.93, 0.95, 0.93), vec3(0.66, 0.8, 0.93), clamp(o.y * 0.7, 0.0, 1.0));
	vec3 c = mix(mix(land * 0.6, sky, 0.35), sky, smoothstep(hill - 0.09, hill + 0.09, o.y));
	c = mix(mix(land, sky, 0.12) * (0.95 + 0.3 * noise(o * 5.0)), c, smoothstep(-0.12, 0.06, o.y));
	c *= sun;
	c = mix(vec3(0.02, 0.035, 0.075) * (0.5 + c), c, day);
	c *= mix(vec3(1.0), mix(vec3(0.86, 0.97, 0.84), vec3(1.0, 0.94, 0.78), h2(id + 3.0)), 0.8) * (0.86 + 0.2 * h2(id + 5.0));
	c += vec3(0.1, 0.09, 0.07) * smoothstep(0.32, 0.0, length(f - vec2(0.35, 0.6))) * h2(id + 7.0) * (0.25 + day);   // Glanz im Glas
	ALBEDO = mix(c, vec3(0.05, 0.05, 0.055) * (0.4 + 0.6 * day), lead);
}
