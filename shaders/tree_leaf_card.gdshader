shader_type spatial;
// Laubkarten der Laubbäume (Birke): wie das Standardmaterial (ausgestanzt, beidseitig, Licht scheint durch),
// dazu Jahreszeit: im Herbst gelb-orange, wo der Winter hingewandert ist kahl (Blätter fallen nach und nach).
render_mode cull_disabled;
#include "res://shaders/season.gdshaderinc"
global uniform float autumn;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 albedo : source_color = vec4(1.0);
varying float scov;
varying float rnd;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	scov = season_cover(o.xz).x;
	rnd = fract(sin(dot(floor(VERTEX * 3.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void fragment() {
	vec4 t = texture(albedo_tex, UV) * albedo;
	if (t.a < 0.45 || rnd < scov * 1.1 - 0.05) {
		discard;
	}
	ALBEDO = mix(t.rgb, t.rgb * vec3(1.55, 0.95, 0.4), autumn * (0.6 + 0.4 * rnd));
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.22, 0.26, 0.14);
}
