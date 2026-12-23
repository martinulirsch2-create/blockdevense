shader_type spatial;
render_mode cull_disabled;
// Verwitterter Stein: eigene Textur des Modells, Moos auf allem, was nach oben zeigt, und in dunklen Fugen (world.gd mossy).
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rm : hint_default_white, filter_linear_mipmap;
uniform sampler2D moss_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float moss = 0.5;
uniform vec3 tint : source_color = vec3(1.0);
uniform float holes = 1000.0;   // ab dieser Höhe fehlen einzelne Bretter
varying vec3 p;
varying vec3 n;

float h2(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float cloud(vec3 q) {
	return (noise(q.xy + q.z * 0.7) + noise(q.zy * 1.1 + 7.3) + noise(q.xz * 0.9 + 3.1)) / 3.0;
}

void vertex() {
	p = VERTEX;
	n = NORMAL;
}

void fragment() {
	if (p.y > holes) {   // ganze Bretter (quer zum First 13 cm breit) mit ausgefranstem Ende
		float b = floor(p.x / 0.13), side = step(0.0, p.z);
		float from = holes + (h2(vec2(b, side)) - 0.62) * 1.6 + noise(vec2(p.x * 60.0, side)) * 0.05;
		if (h2(vec2(b * 3.0 + 1.0, side + 5.0)) > 0.7 && p.y < from + 0.55 && p.y > from) discard;
	}
	vec3 c = texture(tex, UV).rgb * tint;
	vec3 w = pow(abs(normalize(n)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec2 a = p.zy * 0.9, b2 = p.xz * 0.9, c2 = p.xy * 0.9;
	vec3 mc = texture(moss_c, a).rgb * w.x + texture(moss_c, b2).rgb * w.y + texture(moss_c, c2).rgb * w.z;
	vec3 mn = texture(moss_n, a).rgb * w.x + texture(moss_n, b2).rgb * w.y + texture(moss_n, c2).rgb * w.z;
	float cl = cloud(p * 2.3) * 0.6 + cloud(p * 9.0) * 0.4;
	float dark = 1.0 - smoothstep(0.05, 0.3, dot(c, vec3(0.33)));
	float k = smoothstep(0.62, 0.78, cl + (moss - 0.5) * 0.5 + n.y * 0.28 + dark * 0.1);
	ALBEDO = mix(c, mc * vec3(1.15, 1.2, 0.85), k);
	NORMAL_MAP = mix(texture(nor, UV).rgb, mn, k);
	ROUGHNESS = mix(texture(rm, UV).g, 1.0, k);
	SPECULAR = mix(0.4, 0.2, k);
}
