shader_type spatial;
render_mode cull_disabled;
// Verwitterter Stein: eigene Textur des Modells, Moos auf allem, was nach oben zeigt, und in dunklen Fugen (world.gd mossy).
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rm : hint_default_white, filter_linear_mipmap;
uniform sampler2D moss_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float moss = 0.5;
uniform vec3 tint : source_color = vec3(1.0);
uniform float blocks = 0.0;    // > 0: Mauerwerk aufmalen (für Modelle mit glatten Wänden); Wert = Modellmaß je Meter, macht aus p Meter
uniform float courses = 0.0;   // Ruinen: scharfes Mauerwerk aus der Wandtextur auf allen steilen Flächen, das Modell gibt nur noch Hell und Dunkel
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float sand = 0.0;      // Wüstengrab: Sand am Fuß angeweht (m hoch), Regenrinnen und Schichten
uniform float runes = 0.0;     // Steinkreis: Leuchtkraft des eingemeißelten Runenbands auf den Innenseiten
uniform vec3 rune_at = vec3(0.0);   // Mitte des Kreises, Höhe des Bands (Welt)
uniform vec3 moss_tint = vec3(1.15, 1.2, 0.85);
uniform float holes = 1000.0;   // ab dieser Höhe fehlen einzelne Bretter
uniform float ruin = 0.0;   // Totem: 1 = verfallen (Risse, abgeplatzte Stellen, Schmutz, Flechten)
uniform float stand = 1000.0;  // Signalfeuer: so hoch steht die Mauer, darüber fehlen die Steine (beacon_look.gd _edge)
varying vec3 p;
varying vec3 n;
varying vec3 wp;
varying vec3 wn;

float h2(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float cloud(vec3 q) {
	return (noise(q.xy + q.z * 0.7) + noise(q.zy * 1.1 + 7.3) + noise(q.xz * 0.9 + 3.1)) / 3.0;
}

float seg(vec2 q, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(q - a - d * clamp(dot(q - a, d) / dot(d, d), 0.0, 1.0));
}

// Abstand zum nächsten Runenstrich (wie rune_band.gdshader), g = Zeichenfeld -1..1, id = welches Zeichen
float rune(vec2 g, float id) {
	float d = seg(g, vec2(-0.1, -0.8), vec2(-0.1, 0.8));
	for (int i = 0; i < 3; i++) {
		float r = h2(vec2(id * 3.7, float(i) * 1.9 + 1.0));
		float side = h2(vec2(id, float(i) * 5.3 + 2.0)) > 0.4 ? 0.62 : -0.68;
		float y0 = mix(-0.75, 0.6, floor(r * 4.0) / 3.0);
		d = min(d, seg(g, vec2(-0.1, y0), vec2(side, y0 + (h2(vec2(r * 91.0, 4.0)) > 0.5 ? 0.45 : -0.4))));
	}
	return d;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	p = VERTEX;
	n = NORMAL;
	if (ruin > 0.0) {   // herausgebrochene Stücke: dort liegt der Stein tiefer
		VERTEX -= normalize(vec3(NORMAL.x, NORMAL.y * 0.3, NORMAL.z)) * smoothstep(0.56, 0.62, cloud(p * 1.25 + 4.7)) * 0.13 * ruin;
	}
}

void fragment() {
	if (stand < 100.0) {   // Lage für Lage, Stein für Stein
		float row = floor(p.y / 0.2);
		float a = atan(p.z, p.x);
		float col = (floor(a * 5.0 + row * 0.5) - row * 0.5 + 0.5) / 5.0;
		float edge = stand + 0.55 * sin(col + 1.0) + 0.24 * sin(3.0 * col + 2.0) + 0.1 * sin(7.0 * col);
		if ((row + 0.5) * 0.2 > edge) discard;
	}
	if (p.y > holes) {   // ganze Bretter (quer zum First 13 cm breit) mit ausgefranstem Ende
		float b = floor(p.x / 0.13), side = step(0.0, p.z);
		float from = holes + (h2(vec2(b, side)) - 0.62) * 1.6 + noise(vec2(p.x * 60.0, side)) * 0.05;
		if (h2(vec2(b * 3.0 + 1.0, side + 5.0)) > 0.7 && p.y < from + 0.55 && p.y > from) discard;
	}
	vec3 c = texture(tex, UV).rgb * tint;
	float rough_add = 0.0;
	vec3 nn = normalize(n);
	vec3 pm = blocks > 0.0 ? p * blocks : p;
	if (blocks > 0.0 && abs(nn.y) < 0.7) {   // Lagen verschieden hoch, Steine verschieden lang und hell, Fugen ausgewaschen
		float along = abs(nn.x) > abs(nn.z) ? pm.z : pm.x;
		float wob = (noise(vec2(along, pm.y) * 1.7) - 0.5) * 0.14;
		float yy = pm.y / 0.46 + wob;
		float row = floor(yy);
		float xx = along / (0.62 + 0.4 * h2(vec2(row, 3.0))) + h2(vec2(row, 7.0)) * 5.0 + wob;
		vec2 id = vec2(floor(xx), row);
		vec2 e = min(fract(vec2(xx, yy)), 1.0 - fract(vec2(xx, yy))) * vec2(0.8, 0.46);
		float gap = 0.004 + 0.022 * noise(vec2(along, pm.y) * 5.0);
		float joint = 1.0 - smoothstep(gap, gap + 0.035, min(e.x, e.y));
		float gone = smoothstep(0.62, 0.74, noise(vec2(along, pm.y) * 0.8 + 11.0));   // stellenweise noch alter Putz
		c *= mix(mix(1.0, 0.72 + 0.5 * h2(id), 0.8), 1.0, gone) * (0.85 + 0.3 * noise(vec2(along, pm.y) * 14.0));
		c = mix(c, c * 0.42, joint * (1.0 - gone));
	}
	float wall = 0.0;
	vec3 wall_n = vec3(0.0);
	if (courses > 0.0) {
		vec3 wd = normalize(wn);
		vec3 flat_n = abs(cross(dFdx(wp), dFdy(wp)));   // wahre Flächenrichtung: die weichen Normalen des Modells zögen das Muster in Laibungen lang
		bool side = flat_n.x > flat_n.z;
		vec2 us = vec2((side ? wp.z : wp.x) + 0.12 * (noise(wp.xz + wp.y) - 0.5), -wp.y) * vec2(0.25, 0.5) * courses;
		wall = 1.0 - smoothstep(0.45, 0.7, abs(wd.y) + (noise(vec2(wp.x + wp.z, wp.y) * 3.0) - 0.5) * 0.3);
		vec4 s = texture(stone, us);
		vec3 broad = textureLod(tex, UV, 4.5).rgb * tint;   // nur die groben Flecken des Modells, seine verwaschenen Fugen nicht
		vec3 grey = mix(vec3(dot(s.rgb, vec3(0.33))), s.rgb, 0.45);
		c = mix(c, grey * broad / max(dot(broad, vec3(0.33)), 0.02) * clamp(dot(broad, vec3(0.33)) * 4.2, 0.55, 1.35) * mix(0.6, 1.0, s.a), wall);
		vec2 d = texture(stone_n, us).xy * 2.0 - 1.0;
		wall_n = (side ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)) * d.x + vec3(0.0, 1.0, 0.0) * d.y;
	}
	if (sand > 0.0) {
		c = mix(c, dot(c, vec3(0.35, 0.5, 0.15)) * vec3(1.22, 1.0, 0.74), 0.72);   // ausgeblichen statt orange
		float along = abs(nn.x) > abs(nn.z) ? p.z : p.x;
		float lay = noise(vec2(p.y * 5.0, along * 0.15)) * 0.6 + noise(vec2(p.y * 17.0, along * 0.4)) * 0.4;
		c *= 0.78 + 0.4 * lay;
		float run = smoothstep(0.55, 0.85, noise(vec2(along * 3.2, p.y * 0.25))) * (1.0 - abs(nn.y));
		c *= 1.0 - 0.35 * run;
		c = mix(c, c * vec3(1.12, 0.92, 0.72), smoothstep(0.4, 0.7, noise(vec2(along, p.y) * 0.7 + 4.0)) * 0.6);
		float drift = sand * (0.25 + 0.9 * noise(vec2(along * 0.6, 2.0)) + 0.25 * noise(vec2(along * 3.0, 9.0)));
		float s = max(smoothstep(drift + 0.12, drift - 0.12, p.y), smoothstep(0.75, 0.9, nn.y) * smoothstep(0.35, 0.6, noise(p.xz * 1.1)));
		c = mix(c, vec3(0.8, 0.63, 0.4) * (0.85 + 0.25 * noise(p.xz * 19.0 + p.y * 23.0)), s);
		rough_add = s;
	}
	vec3 cut_n = vec3(0.0);
	if (ruin > 0.0) {
		vec3 wq = p + (vec3(noise(p.yz * 4.0), noise(p.zx * 4.0 + 3.0), noise(p.xy * 4.0 + 6.0)) - 0.5) * 0.3;
		float grit = noise(p.xy * 26.0 + p.z * 19.0) * 0.6 + noise(p.zy * 60.0 + p.x * 41.0) * 0.4;
		float hole = smoothstep(0.56, 0.6, cloud(p * 1.25 + 4.7) + (grit - 0.5) * 0.03);
		float rim = hole * (1.0 - hole) * 4.0;
		float cr = abs(cloud(wq * 1.05 + 1.7) - 0.5);
		float cr2 = abs(cloud(wq * 2.6 + 8.1) - 0.5);
		float crack = max(1.0 - smoothstep(0.004, 0.016, cr), (1.0 - smoothstep(0.003, 0.012, cr2)) * smoothstep(0.45, 0.6, cloud(p * 0.8 + 2.0)));
		float run = smoothstep(0.45, 0.8, noise(vec2(atan(p.x, p.z) * 7.0, p.y * 0.35)));
		float g = dot(c, vec3(0.33));
		vec3 old = mix(c, vec3(g) * vec3(0.95, 0.92, 0.86), 0.6) * (1.0 - 0.4 * run);
		old = mix(old, vec3(0.12, 0.105, 0.09) * (0.45 + 0.9 * grit), hole * 0.85);       // rohe Bruchfläche
		old = mix(old, vec3(0.36, 0.38, 0.3) * (0.7 + 0.5 * grit), smoothstep(0.62, 0.68, cloud(p * 3.4 + 12.0) + (grit - 0.5) * 0.1) * 0.7 * (1.0 - hole));   // Flechten
		old *= 1.0 - 0.45 * rim;
		old *= 1.0 - 0.88 * crack;
		c = mix(c, old, ruin);
		rough_add = ruin * 0.9;
		cut_n = vec3(grit - 0.5, noise(p.xy * 31.0 + 5.0) - 0.5, 0.0) * hole * ruin * 0.45;
	}
	vec3 w = pow(abs(nn), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec2 a = p.zy * 0.9, b2 = p.xz * 0.9, c2 = p.xy * 0.9;
	vec3 mc = texture(moss_c, a).rgb * w.x + texture(moss_c, b2).rgb * w.y + texture(moss_c, c2).rgb * w.z;
	vec3 mn = texture(moss_n, a).rgb * w.x + texture(moss_n, b2).rgb * w.y + texture(moss_n, c2).rgb * w.z;
	float cl = cloud(p * 2.3) * 0.6 + cloud(p * 9.0) * 0.4;
	float dark = 1.0 - smoothstep(0.05, 0.3, dot(c, vec3(0.33)));
	float k = smoothstep(0.62, 0.78, cl + (moss - 0.5) * 0.5 + n.y * 0.28 + dark * 0.1);
	ALBEDO = mix(c, mc * moss_tint, k);
	if (stand < 100.0 && !FRONT_FACING) ALBEDO *= 0.3;
	NORMAL_MAP = mix(texture(nor, UV).rgb + cut_n, mn, k);
	if (wall > 0.0) {
		float bare = wall * (1.0 - k);
		NORMAL_MAP = mix(NORMAL_MAP, vec3(0.5, 0.5, 1.0), bare);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(wall_n, 0.0)).xyz * bare);
	}
	ROUGHNESS = max(mix(texture(rm, UV).g, 1.0, k), rough_add);
	SPECULAR = mix(0.4, 0.2, k);
	vec2 to = wp.xz - rune_at.xz;
	if (runes > 0.0 && abs(wp.y - rune_at.y) < 0.24 && dot(normalize(wn), normalize(vec3(-to.x, 0.0, -to.y))) > 0.45) {
		float cell = atan(to.y, to.x) / 6.28318 * 84.0;
		float d = rune(vec2(fract(cell) * 2.0 - 1.0, (wp.y - rune_at.y) / 0.2) * vec2(1.25, 1.1), floor(cell));
		float cut = 1.0 - smoothstep(0.08, 0.17, d);
		ALBEDO *= 1.0 - 0.75 * cut;
		EMISSION = vec3(0.12, 0.42, 1.0) * (cut * 2.0 + exp(-d * 6.0) * 0.3) * runes * (0.6 + 0.4 * sin(TIME * 0.8 + cell * 0.35));
	}
}
