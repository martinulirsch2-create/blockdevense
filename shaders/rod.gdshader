shader_type spatial;
// Angel: ein Modell, zwei Bemalungen. Griff, Rute und Metall (Rolle, Ringe, Endknopf) nach der Lage am Modell (Achse +Y, 1,5 m).
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform sampler2D nor : hint_normal, filter_linear_mipmap;
uniform vec3 wood : source_color = vec3(0.62, 0.44, 0.24);
uniform vec3 grip : source_color = vec3(0.34, 0.2, 0.11);
uniform vec3 metal : source_color = vec3(0.45, 0.43, 0.4);
uniform float gloss = 0.0;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float h = at.y;
	vec2 axis = mix(vec2(-0.008, -0.021), vec2(-0.005, -0.012), h / 1.5);
	float r = length(at.xz - axis);
	float shaft = mix(0.0225, 0.0065, clamp((h - 0.45) / 1.05, 0.0, 1.0));
	float is_metal = h < 0.29 ? step(h, 0.045) : (h < 0.49 ? smoothstep(0.026, 0.03, r) : smoothstep(shaft * 1.12, shaft * 1.25, r));
	float detail = clamp(dot(texture(tex, UV).rgb, vec3(0.33)) / 0.075, 0.55, 1.6);
	float grain = 0.9 + 0.1 * sin(h * 21.0 + sin(atan(at.z - axis.y, at.x - axis.x) * 3.0) * 1.3) * sin(h * 7.3);
	float node_ = 1.0 - 0.45 * smoothstep(0.985, 1.0, cos(h * 40.0));   // Knoten im Rohr
	float wrap_ = 0.72 + 0.28 * abs(sin(h * 330.0));                      // Lederwicklung
	vec3 c = h < 0.29 ? grip * wrap_ : wood * grain * node_;
	ALBEDO = mix(c, metal, is_metal) * mix(1.0, detail, 0.6);
	METALLIC = is_metal * 0.75;
	ROUGHNESS = mix(h < 0.29 ? 0.9 : mix(0.75, 0.28, gloss), 0.42, is_metal);
	NORMAL_MAP = texture(nor, UV).rgb;
}
