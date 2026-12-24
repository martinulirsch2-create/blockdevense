shader_type spatial;
// Palisade der Feindlager: dasselbe Modell wie die eigene, aber verwittert (grau, je Stamm anders, Schlammspritzer, Moos, Ruß an den Spitzen).
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float ground = 0.0;
varying vec3 wp;
varying vec3 wn;

float h1(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 4758.54);
}

float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = texture(paint, UV).rgb;
	float l = dot(c, vec3(0.35, 0.5, 0.15));
	float y = wp.y - ground;
	float along = wp.x * 0.8 + wp.z * 0.93;   // läuft um den Ring
	float part = n2(vec2(along * 2.4, 3.0));   // Stämme verschieden alt
	c = mix(c, l * vec3(1.02, 0.95, 0.86), 0.45 + 0.35 * part) * (0.42 + 0.3 * part);
	float streak = n2(vec2(along * 9.0, y * 0.7));
	c *= 0.82 + 0.3 * streak;   // Regenbahnen
	float mud = (1.0 - smoothstep(0.1, 0.75, y + (n2(vec2(along * 3.0, y * 3.0)) - 0.5) * 0.7)) * 0.75;
	c = mix(c, vec3(0.07, 0.05, 0.033) * (0.7 + 0.6 * n2(vec2(along * 11.0, y * 11.0))), mud);
	float moss = smoothstep(0.6, 0.78, n2(vec2(along * 1.3 + 9.0, y * 1.6)) * 0.7 + n2(vec2(along * 7.0, y * 7.0)) * 0.3) * smoothstep(1.5, 0.3, y);
	c = mix(c, vec3(0.055, 0.085, 0.025), moss * 0.8);
	c *= mix(1.0, 0.45, smoothstep(1.72, 2.05, y));   // im Feuer gehärtete Spitzen
	ALBEDO = c;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
