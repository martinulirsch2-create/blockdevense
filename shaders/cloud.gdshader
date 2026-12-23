shader_type spatial;
// Weiche Wolke: jedes Puff ist ein Viereck, das sich zur Kamera dreht (Mitte in VERTEX, Ecke in UV2).
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;

uniform sampler2D puff : filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float grow = 1.0;   // Regen/Sturm: größere, dichtere Haufen
uniform float cover = 1.0;  // 0 = keine Wolken (Sonnenschein)

varying float born;   // jeder Bausch entsteht zu seiner eigenen Zeit: die Decke wächst, statt auf einmal da zu sein

void vertex() {
	float r = fract(sin(dot(VERTEX.xz + NODE_POSITION_WORLD.zz, vec2(12.9898, 78.233))) * 43758.5453);
	born = smoothstep(r * 0.75, r * 0.75 + 0.25, cover);
	vec2 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	born *= 1.0 - smoothstep(330.0, 410.0, max(abs(at.x), abs(at.y)));   // am Rand der Welt ausblenden (dort springt die Wolke zurück)
	vec4 c = MODELVIEW_MATRIX * vec4(VERTEX * vec3(grow, 1.0, grow), 1.0);
	c.xy += UV2 * grow * mix(0.35, 1.0, born);
	POSITION = PROJECTION_MATRIX * c;
}

void fragment() {
	vec4 p = texture(puff, UV);
	ALBEDO = COLOR.rgb * tint.rgb * mix(0.86, 1.0, p.r);
	ALPHA = p.a * COLOR.a * tint.a * born;
}
