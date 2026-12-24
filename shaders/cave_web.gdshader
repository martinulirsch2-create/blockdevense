shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Spinnennetz (cave_deco.gd _webs): zwölf Speichen bis zum Fels, dazwischen durchhängende Fäden. UV von der Mitte (0,0) aus, 1 = am Fels.

void fragment() {
	float id = COLOR.g;
	float r = length(UV);
	float s = fract(atan(UV.y, UV.x) / 6.28318 + 1.0) * 12.0;
	float f = 0.5 - abs(fract(s) - 0.5);                // 0 = auf der Speiche
	float sec = floor(s);
	float px = max(fwidth(UV.x), fwidth(UV.y)) * 0.7 + 0.0012;
	float spoke = f / 12.0 * 6.28318 * r;
	float sag = r + f * (1.0 - f) * 0.22 * r;            // Fäden hängen zur Mitte durch
	float ring = sag * 15.0 + 0.25 * sin(sec * 7.0 + id * 40.0);
	float rl = abs(fract(ring) - 0.5) / 15.0;
	float torn = step(0.2, fract(sin(floor(ring) * 12.7 + sec * 4.1 + id * 40.0) * 91.7));
	float line = 1.0 - smoothstep(px * 0.5, px * 1.5, spoke);
	line = max(line, (1.0 - smoothstep(px * 0.4, px * 1.3, rl)) * 0.75 * torn * step(sag, 0.93) * step(0.07, r));
	float dust = 0.03 * (1.0 - smoothstep(0.2, 0.95, r));
	ALBEDO = vec3(0.72, 0.74, 0.75);
	ALPHA = clamp(line * 0.6 + dust, 0.0, 1.0) * clamp(0.004 / px + 0.35, 0.0, 1.0);
	ROUGHNESS = 0.45;
	BACKLIGHT = vec3(0.3);
}
