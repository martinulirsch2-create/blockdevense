shader_type spatial;
// Mondlichtsaum um Gegner: im Dunkeln heben sie sich aus der Ferne vom Boden ab. Tagsüber und in Höhlen 0 (Fx.rim_night).
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform float night = 0.0;

void fragment() {
	float d = length(VERTEX);
	float deep = smoothstep(6.0, 24.0, d);   // in der Ferne ist ein dünner Saum schmaler als ein Bildpunkt: breiter und heller
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), mix(3.0, 1.9, deep)) + 0.09 * deep;
	float up = 0.55 + 0.45 * (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;   // von oben beschienen
	float far = mix(0.12, 1.0, smoothstep(5.0, 22.0, d)) * (1.0 - smoothstep(60.0, 95.0, d));   // nah wirkt schon das Licht des Dorfs, ganz fern der Nebel
	ALBEDO = vec3(0.2, 0.28, 0.46) * edge * up * far * mix(1.0, 1.2, deep) * night;
}
