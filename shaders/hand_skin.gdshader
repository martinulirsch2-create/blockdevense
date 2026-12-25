shader_type spatial;
// Haut der eigenen Hände: Licht scheint am Schattenrand rötlich durch, feine Poren, kein Schattenmuster vom unsichtbaren Körper.
render_mode cull_back;

uniform sampler2D skin_color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D skin_normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D skin_rough_map : hint_roughness_g, filter_linear_mipmap_anisotropic;
uniform sampler2D skin_pore_map : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 skin_tint = vec3(1.0);
uniform float skin_cold = 0.0;   // 0 warm, 1 durchgefroren: blass und bläulich

void fragment() {
	vec3 skin = texture(skin_color_map, UV).rgb * skin_tint;
	float grey = dot(skin, vec3(0.3, 0.55, 0.15));
	ALBEDO = mix(skin, mix(vec3(grey), skin, 0.55) * vec3(0.90, 0.98, 1.12), skin_cold);
	vec3 bump = texture(skin_normal_map, UV).rgb;
	bump.xy += (texture(skin_pore_map, UV * 9.0).rg - 0.5) * 0.35;
	NORMAL_MAP = bump;
	ROUGHNESS = clamp(texture(skin_rough_map, UV).g * 0.92, 0.2, 1.0);
	SPECULAR = 0.42;
	LIGHT_VERTEX = VERTEX + NORMAL * 0.04 + vec3(0.0, 0.12, -0.3);   // der Schattenkörper steckt fast genau in den sichtbaren Händen: Schatten ein Stück davor ablesen
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	vec3 wrap = vec3(0.30, 0.15, 0.10);   // Rot dringt am weitesten durch die Haut
	DIFFUSE_LIGHT += clamp((nl + wrap) / ((1.0 + wrap) * (1.0 + wrap)), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	float nlc = max(nl, 0.0);
	vec3 half_dir = normalize(VIEW + LIGHT);
	float nh = max(dot(NORMAL, half_dir), 0.0);
	float nv = max(dot(NORMAL, VIEW), 0.05);
	float a = ROUGHNESS * ROUGHNESS;
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float ggx = a * a / (PI * d * d);
	float fres = 0.028 + 0.972 * pow(1.0 - max(dot(LIGHT, half_dir), 0.0), 5.0);
	SPECULAR_LIGHT += ggx * fres * 0.25 / mix(nv, 1.0, a) * nlc * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
}
