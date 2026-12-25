shader_type spatial;
// Kleiner Wasserfall an Bachstufen: helle Streifen laufen nach unten, oben dichter, unten schäumend.
// UV.y = Fallzeit 0 (Kante) bis 1 (Fuß), UV.x = quer, UV2.x = Fallhöhe. Muster und Farbe: fall_look.gdshaderinc.
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform vec3 water_color : source_color = vec3(0.32, 0.55, 0.68);
uniform vec3 foam_color : source_color = vec3(0.9, 0.95, 1.0);
uniform sampler2D live_mask : filter_nearest, repeat_disable, hint_default_black;   // hier zeichnet das lebendige Wasser
uniform float live_on = 0.0;
uniform float world_half = 336.0;
uniform float world_size = 672.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

#include "res://shaders/fall_look.gdshaderinc"

void fragment() {
	if (live_on > 0.5 && texture(live_mask, (wpos.xz + world_half) / world_size).r > 0.5) {
		discard;
	}
	vec2 fl = fall_look(wpos.x + wpos.z, UV.y, UV2.x, TIME);
	ALBEDO = mix(water_color * 0.6, foam_color * 0.93, fl.x);
	ROUGHNESS = mix(0.08, 0.6, fl.x);
	SPECULAR = 0.6;
	ALPHA = fl.y;
}
