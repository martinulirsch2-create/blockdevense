shader_type canvas_item;
// Symbol als Tuschezeichnung: Umrisse und Kanten als Strich, dunkle Stellen schraffiert.
uniform vec4 ink : source_color = vec4(0.2, 0.12, 0.06, 1.0);

float lum(sampler2D t, vec2 uv) {
	vec4 c = textureLod(t, uv, 0.0);
	return mix(1.0, dot(c.rgb, vec3(0.3, 0.55, 0.15)), c.a);
}

void fragment() {
	vec2 p = TEXTURE_PIXEL_SIZE * 1.3;
	float gx = lum(TEXTURE, UV + vec2(p.x, 0.0)) - lum(TEXTURE, UV - vec2(p.x, 0.0));
	float gy = lum(TEXTURE, UV + vec2(0.0, p.y)) - lum(TEXTURE, UV - vec2(0.0, p.y));
	float line = smoothstep(0.1, 0.32, length(vec2(gx, gy)));
	vec4 c = texture(TEXTURE, UV);
	float dark = 1.0 - dot(c.rgb, vec3(0.3, 0.55, 0.15));
	vec2 q = UV * 64.0;
	float h1 = smoothstep(0.55, 0.95, abs(sin((q.x + q.y) * 1.6))) * smoothstep(0.45, 0.7, dark);
	float h2 = smoothstep(0.55, 0.95, abs(sin((q.x - q.y) * 1.6))) * smoothstep(0.68, 0.85, dark);
	float wash = c.a * mix(0.06, 0.3, dark);   // dünne Lavierung darunter
	float a = max(max(line * 0.95, c.a * max(h1, h2) * 0.55), wash);
	COLOR = vec4(mix(ink.rgb, c.rgb * 0.6, 0.18), a * ink.a);
}
