shader_type spatial;
// Scheite im Holzstoß: Rinde, am Ende Jahresringe; COLOR.r = wie verkohlt, COLOR.g = Schnittfläche. Glut pulsiert in den Rissen.
uniform sampler2D bark : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float spirit = 0.0;
uniform float power = 1.0;    // tagsüber bleibt nur verkohltes Holz

void fragment() {
	vec3 b = texture(bark, UV).rgb * 0.9;
	float r = length(UV - vec2(0.5)) * 2.0;
	vec3 cut = mix(vec3(0.52, 0.36, 0.2), vec3(0.36, 0.23, 0.12), 0.5 + 0.5 * sin(r * 38.0 + texture(noise, UV * 0.4).r * 9.0));
	b = mix(b, cut, step(0.5, COLOR.g));
	float n = texture(noise, UV * vec2(0.5, 0.35) + COLOR.b).r;
	float burn = clamp(COLOR.r * 1.5 + (n - 0.5) * 0.9, 0.0, 1.0);
	ALBEDO = mix(b, vec3(0.022, 0.02, 0.019), smoothstep(0.25, 0.75, burn));
	ROUGHNESS = 0.95;
	float crack = 1.0 - smoothstep(0.0, 0.05, abs(texture(noise, UV * vec2(1.1, 0.8) - COLOR.b).r - 0.5));
	float pulse = 0.55 + 0.45 * sin(TIME * 1.3 + n * 14.0);
	EMISSION = mix(vec3(1.0, 0.24, 0.03), vec3(1.0, 0.55, 0.16), spirit) * crack * smoothstep(0.45, 0.95, burn) * pulse * 3.0 * power;
}
