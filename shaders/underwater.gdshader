shader_type spatial;
// Unter Wasser: liegt vor dem ganzen Bild (water_fx.gd). Was fern ist, geht im Blaugrün unter; oben ist es heller; Lichtnetze am Grund.
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never, fog_disabled, cull_disabled, shadows_disabled;

#include "res://shaders/water_mirror.gdshaderinc"
#include "res://shaders/water_look.gdshaderinc"
uniform float top = 0.0;
uniform float night = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float z = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(z, 0.00001), 1.0);
	vec3 far = (INV_VIEW_MATRIX * vec4(q.xyz / q.w, 1.0)).xyz;
	vec3 ray = far - CAMERA_POSITION_WORLD;
	float path = length(ray);
	ray /= path;
	bool open = false;
	if (ray.y > 0.001 && (top - CAMERA_POSITION_WORLD.y) / ray.y < path) {   // bis zur Wasserfläche
		path = (top - CAMERA_POSITION_WORLD.y) / ray.y;
		open = true;
	}
	float hide = 1.0 - exp(-path * 0.16);
	float lit = mix(1.0, 0.12, night);
	vec3 murk = mix(vec3(0.012, 0.085, 0.11), vec3(0.05, 0.24, 0.27), smoothstep(-0.7, 0.8, ray.y)) * lit;
	vec3 add = vec3(0.0);
	if (!open) {
		float deep = max(0.0, top - far.y);
		add = textureLod(screen_tex, SCREEN_UV, 0.0).rgb * wl_caustic(far.xz, TIME) * exp(-deep * 0.25) * 0.8 * (1.0 - night) * (1.0 - hide);
	}
	float tint = 1.0 - (1.0 - hide) * 0.78;   // auch nahes ist leicht getönt
	ALBEDO = murk * tint + add;
	ALPHA = tint;
}
