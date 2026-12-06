shader_type spatial;
// Regenbogen: farbiger Ring um den Gegenpunkt der Sonne, unter dem Horizont ausgeblendet.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform float strength = 0.0;
uniform float cam_y = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 hue(float h) {
	return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;     // 0 Mitte .. 1 Rand (45 Grad)
	float t = (d - 0.80) / 0.09;                // Band innen violett .. außen rot
	float band = smoothstep(0.0, 0.15, t) * smoothstep(1.0, 0.85, t);
	vec3 col = hue(clamp(0.78 - t * 0.78, 0.0, 0.78));
	float sky = smoothstep(0.0, 40.0, wpos.y - cam_y);   // nur über dem Horizont
	ALBEDO = col;
	ALPHA = band * 0.34 * strength * sky;
}
