shader_type spatial;
// Eissee, auf dem man laufen kann (Eis: lake_ice.gdshaderinc), dazu Glitzerkörnchen.
#include "res://shaders/lake_ice.gdshaderinc"
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = wpos.xz;
	vec3 look = normalize(wpos - CAMERA_POSITION_WORLD);
	vec2 bump;
	vec4 ice = lake_ice(q, look, length(VERTEX), bump);
	ALBEDO = ice.rgb;
	ROUGHNESS = ice.a;
	SPECULAR = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(-bump.x, 1.0, -bump.y, 0.0)).xyz);
	vec2 g = floor(q * 9.0);
	float h = li_h2(g).x;
	float tw = fract(h * 13.7 - dot(look.xz, vec2(3.1, 2.3)) * 2.0);
	float glint = step(0.985, h) * smoothstep(0.8, 1.0, tw) * smoothstep(0.5, 0.9, ice.a);   // Schnee glitzert je nach Blickwinkel
	EMISSION = vec3(0.9, 0.95, 1.0) * glint * 1.2;
}
