shader_type spatial;
// Kleidung in der Farbe eines fremden Lagers. COLOR.r (von rival.gd gesetzt): 1 = Kopf und Hände, bleiben wie sie sind.
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 cloth : source_color = vec3(0.7, 0.1, 0.1);
uniform bool white_only = false;   // König: nur der weiße Stoff wird gefärbt, Pelz, Leder und Gold bleiben

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	float lum = pow(dot(c, vec3(0.3, 0.59, 0.11)), 1.0 / 2.2);
	float k = white_only ? 0.95 * smoothstep(0.62, 0.78, lum) : 0.3;
	ALBEDO = mix(mix(c, cloth * (0.1 + lum * (white_only ? 0.6 : 1.5)), k), c, smoothstep(0.35, 0.65, COLOR.r));
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = 0.85;
}
