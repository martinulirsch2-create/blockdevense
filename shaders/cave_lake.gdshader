shader_type spatial;
// Stiller See der großen Höhle: klar am Ufer, zur Mitte dunkelblau; flache Dünung, einzelne Tropfenringe, um den Wasserfall Wellenkreise.
render_mode cull_disabled, shadows_disabled;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 fall = vec3(1e5, 0.0, 0.0);   // Ort, an dem der Wasserfall eintaucht
#include "res://shaders/rain_rings.gdshaderinc"
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 swell(vec2 p, float t) {
	vec2 g = vec2(0.0);
	g += vec2(0.8, 0.6) * cos(dot(p, vec2(0.8, 0.6)) * 1.7 + t * 0.8);
	g += vec2(-0.5, 0.86) * cos(dot(p, vec2(-0.5, 0.86)) * 2.9 - t * 1.1) * 0.7;
	g += vec2(0.2, -0.98) * cos(dot(p, vec2(0.2, -0.98)) * 5.3 + t * 1.7) * 0.45;
	return g;
}

void fragment() {
	vec2 g = swell(wp.xz, TIME) * 0.022 + rain_rings(wp.xz * 0.32, TIME * 0.45) * 0.045;
	vec2 to = wp.xz - fall.xz;
	float fd = length(to);
	g += to / max(fd, 0.1) * sin(fd * 6.0 - TIME * 6.5) * 0.16 * exp(-fd * 0.38);
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);

	vec2 suv = SCREEN_UV + g * 0.35 / max(-VERTEX.z * 0.35, 1.0);
	float raw = texture(depth_tex, suv).r;
	vec4 up = INV_PROJECTION_MATRIX * vec4(suv * 2.0 - 1.0, raw, 1.0);
	float deep = -up.z / up.w + VERTEX.z;
	if (deep < 0.0) {   // die Verschiebung griff etwas vor dem Wasser: gerade durchschauen
		suv = SCREEN_UV;
		raw = texture(depth_tex, suv).r;
		up = INV_PROJECTION_MATRIX * vec4(suv * 2.0 - 1.0, raw, 1.0);
		deep = max(-up.z / up.w + VERTEX.z, 0.0);
	}
	vec3 below = textureLod(screen, suv, 0.0).rgb;
	vec3 through = exp(-deep * vec3(0.85, 0.3, 0.22));   // Rot verschwindet zuerst
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 col = below * through + vec3(0.004, 0.045, 0.06) * (1.0 - through.g);
	float shore = 1.0 - smoothstep(0.0, 0.16, deep);
	float foam = smoothstep(2.6, 0.4, fd + sin(atan(to.x, to.y) * 7.0 + TIME) * 0.25) * (0.5 + 0.5 * sin(fd * 9.0 - TIME * 7.0));
	ALBEDO = vec3(0.35, 0.45, 0.5) * (shore * 0.22 + foam * 0.5);
	EMISSION = col * (1.0 - fres * 0.8) + vec3(0.01, 0.03, 0.045) * fres;
	ROUGHNESS = 0.07;
	SPECULAR = 0.6;
}
