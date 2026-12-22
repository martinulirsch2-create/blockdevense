shader_type spatial;
// Weiche Wolke: jedes Puff ist ein Viereck, das sich zur Kamera dreht (Mitte in VERTEX, Ecke in UV2).
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;

uniform sampler2D puff : filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float grow = 1.0;   // Regen/Sturm: größere, dichtere Haufen
uniform float cover = 1.0;  // 0 = keine Wolken (Sonnenschein)

void vertex() {
	vec4 c = MODELVIEW_MATRIX * vec4(VERTEX * vec3(grow, 1.0, grow), 1.0);
	c.xy += UV2 * grow;
	POSITION = PROJECTION_MATRIX * c;
}

void fragment() {
	vec4 p = texture(puff, UV);
	ALBEDO = COLOR.rgb * tint.rgb * mix(0.86, 1.0, p.r);
	ALPHA = p.a * COLOR.a * tint.a * cover;
}
