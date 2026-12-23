// Spiegelung im Wasser: Strahl vom Wasser weg durch das Tiefenbild verfolgen; trifft er etwas (Bäume, Ufer), dessen Bild nehmen.
// Nur in der Stufe "Hoch" (mirror = 1). Ergebnis: Farbe, a = wie sicher der Treffer ist.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float mirror = 0.0;

vec4 water_mirror(vec3 vpos, vec3 vnrm, mat4 proj, mat4 inv_proj) {
	vec3 dir = reflect(normalize(vpos), vnrm);
	float stp = 0.35;
	vec3 p = vpos + dir * 0.15;
	for (int i = 0; i < 22; i++) {
		p += dir * stp;
		stp *= 1.28;
		vec4 c = proj * vec4(p, 1.0);
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		if (c.w <= 0.0 || uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			break;
		}
		float z = textureLod(depth_tex, uv, 0.0).r;
		vec4 q = inv_proj * vec4(uv * 2.0 - 1.0, z, 1.0);
		float gap = q.z / q.w - p.z;   // > 0: vor dem Strahl liegt etwas
		if (gap > 0.0 && gap < stp * 1.6 + 0.4 && z > 0.00001) {
			vec2 e = smoothstep(vec2(0.0), vec2(0.12), uv) * smoothstep(vec2(0.0), vec2(0.12), 1.0 - uv);
			return vec4(textureLod(screen_tex, uv, 1.0).rgb, e.x * e.y);
		}
	}
	return vec4(0.0);
}
