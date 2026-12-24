shader_type spatial;
// Fell in verschiedenen Farben aus einer Textur: grey nimmt die Farbe heraus, tint gibt die neue
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nor : hint_normal, filter_linear_mipmap;
uniform vec3 tint = vec3(0.62, 0.56, 0.58);
uniform float grey = 0.0;

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	ALBEDO = clamp(mix(c, vec3(dot(c, vec3(0.45, 0.45, 0.1))), grey) * tint, 0.0, 1.0);
	NORMAL_MAP = texture(nor, UV).rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.35;
}
