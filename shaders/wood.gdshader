shader_type spatial;
// Balken und Bretter aus der Dielentextur (assets/textures/wood_planks.jpg). Jedes Holz bekommt beim Bauen
// (high_build._bar) seine eigene Diele als UV; Rillen und Risse kommen als Relief aus der Helligkeit.
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D wood : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);   // Schaden dunkelt ab (structure.gd)
uniform float bump = 1.1;

float lum(vec2 uv) {
	return dot(texture(wood, uv).rgb, vec3(0.35, 0.5, 0.15));
}

void fragment() {
	vec3 N = normalize(NORMAL);
	vec3 dp1 = dFdx(VERTEX);
	vec3 dp2 = dFdy(VERTEX);
	vec2 duv1 = dFdx(UV);
	vec2 duv2 = dFdy(UV);
	vec3 dp2perp = cross(dp2, N);
	vec3 dp1perp = cross(N, dp1);
	vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;
	float inv = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-12));
	vec3 px = texture(wood, UV).rgb;
	float fade = 1.0 - smoothstep(8.0, 20.0, length(VERTEX));
	if (fade > 0.0) {
		float e = 1.0 / 1024.0;
		float hx = lum(UV + vec2(e, 0.0)) - lum(UV - vec2(e, 0.0));
		float hy = lum(UV + vec2(0.0, e)) - lum(UV - vec2(0.0, e));
		NORMAL = normalize(N - (T * hx + B * hy) * inv * bump * fade * 2.0);
	}
	ALBEDO = albedo_color.rgb * COLOR.rgb * px;
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
}
