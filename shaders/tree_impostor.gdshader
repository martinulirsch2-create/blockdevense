shader_type spatial;
// Ferner Baum als Bild (Impostor): dreht sich um die Hochachse zur Kamera; nÃ¤her als near_d verschwindet er (dort steht das echte Modell).
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float near_d = 60.0;
uniform float light = 1.0;
varying float fade;
global uniform float winter;
#include "res://shaders/season.gdshaderinc"
#include "res://shaders/autumn.gdshaderinc"
global uniform float autumn;
varying vec3 hue;
varying float scov;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - origin;
	vec3 right = normalize(vec3(to_cam.z, 0.0, -to_cam.x) + vec3(1e-4, 0.0, 0.0));
	vec3 wp = origin + right * VERTEX.x * s + vec3(0.0, VERTEX.y * s, 0.0);
	hue = autumn_hue(origin.xz) / autumn_hue(vec2(0.0));
	scov = season_cover(origin.xz).x;
	fade = length(to_cam) < near_d ? 0.0 : 1.0;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5 || fade < 0.5) {
		discard;
	}
	vec3 cc = mix(vec3(dot(c.rgb, vec3(0.3, 0.59, 0.11))), c.rgb, 1.3) * mix(0.72, 1.12, 1.0 - UV.y);   // kräftiger, Krone oben heller als unten
	cc *= mix(vec3(1.0), hue, autumn * smoothstep(0.0, 0.08, c.r - c.g));   // jeder Baum färbt sich anders, die Fichte (grün) nicht
	//   // Herbstlaub steckt schon im Bild (world.gd _imp_season nimmt es neu auf)
	ALBEDO = mix(cc, vec3(0.9, 0.93, 0.98) * max(max(c.r, c.g), c.b) * 1.4, max(COLOR.a, scov) * 0.5) * light;   // Schneegebiet/Winter: weißlich
}
