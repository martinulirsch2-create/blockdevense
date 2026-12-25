shader_type spatial;
// Gelände: echte Bodentexturen (1024 px auf 2,5 m) in Weltkoordinaten, von oben und von den Seiten projiziert.
// Die Bodenart (Gras, Erde, Kies, Moos, Laub, Pfad, am Hang Erde und Fels) kommt aus Rauschen und der Bodenkarte
// "splat" (ground_tile.gdshaderinc); an den Grenzen gewinnt, was höher liegt. Großes Rauschen tönt die Flächen.
// Pflaster und andere gebaute Böden nutzen weiter die Kacheln aus dem Atlas.
render_mode cull_disabled, specular_schlick_ggx;

uniform float grass_k = 1.0;   // Gras-Weite je Grafikstufe (world.gd _grass_reach)
uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D pbr : filter_nearest, repeat_disable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float tiles = 26.0;
uniform float bump = 1.0;
// Bauraster (siehe world.gd set_build_grid)
uniform float grid_on = 0.0;
uniform vec2 grid_center = vec2(0.0);
uniform float grid_radius = 9.0;
uniform vec4 grid_fp = vec4(0.0);
uniform float grid_falloff = 0.0;
uniform float grid_ok = 1.0;
// Schlamm und nasser Boden, wo das lebendige Wasser stand (scripts/live_water.gd)
uniform sampler2D mud_map : filter_linear, repeat_disable, hint_default_black;
uniform float mud_on = 0.0;
// Biome (wie world.gd biome_edge): Norden (-Z) Schnee, Süden (+Z) Wüste
uniform sampler2D biome_map : filter_linear, repeat_disable, hint_default_black;
global uniform float winter;   // Jahreszeit (world.gd _season_tick): 0 Sommer ... 1 tiefer Winter
#include "res://shaders/season.gdshaderinc"
global uniform float autumn;   // 0 ... 1 Herbst (welkes Gras, bleibt unter dem Schnee)

#include "res://shaders/ground_tile.gdshaderinc"

varying vec3 wpos;
varying vec3 wnrm;
#include "res://shaders/cloud_shadow.gdshaderinc"
#include "res://shaders/rain_rings.gdshaderinc"
uniform float wet = 0.0;    // Nässe nach dem Regen (world.gd), trocknet langsam
uniform float rain = 0.0;   // es regnet gerade: Tropfenringe in den Pfützen

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}


float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}



// Unregelmäßige Flecken (Voronoi, ~2.6 m) statt Rasterzellen: in jedem Fleck ist die Kachel anders gedreht,
// gespiegelt und verschoben. Die Fleckgrenzen sind je Texel verrauscht, also nie gerade und nie auf dem Raster.
vec2 region(vec2 p) {
	vec2 pix = floor(p * texel);
	vec2 q = (pix + 0.5) / texel + (vec2(hash2(pix), hash2(pix + 7.3)) - 0.5) * 0.4;
	vec2 s = q / 2.6;
	vec2 i = floor(s);
	float best = 9.0;
	vec2 id = i;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 fp = c + 0.1 + 0.8 * vec2(hash2(c + 1.7), hash2(c + 9.1));
			float d = length(s - fp);
			if (d < best) {
				best = d;
				id = c;
			}
		}
	}
	return id;
}

// Draufsicht in Weltkoordinaten (nahtlos über Zellgrenzen), je Fleck gedreht/gespiegelt/verschoben.
vec2 top_uv(vec2 p, vec2 id) {
	vec2 lu = p;
	int k = int(hash2(id + vec2(3.7, 1.3)) * 8.0);
	if (k >= 4) {
		lu.x = -lu.x;
	}
	k = k % 4;
	if (k == 1) {
		lu = vec2(lu.y, -lu.x);
	} else if (k == 2) {
		lu = -lu;
	} else if (k == 3) {
		lu = vec2(-lu.y, lu.x);
	}
	vec2 sh = floor(vec2(hash2(id * 1.7 + 5.1), hash2(id * 2.3 + 1.9)) * texel) / texel;
	return fract(lu + sh);
}

vec2 to_atlas(vec2 lu, float tile) {
	vec2 c = clamp(lu, vec2(0.0005), vec2(0.9995));
	return vec2((tile + c.x) / tiles, c.y);
}

// Kachel-Koordinate einer Weltstelle in einer Projektion (0 = X, 1 = Y, 2 = Z)
vec2 plane_uv(int ax, vec3 p, vec2 rid) {
	if (ax == 1) {
		return top_uv(p.xz, rid);
	} else if (ax == 0) {
		return fract(vec2(p.z, -p.y));
	}
	return fract(vec2(p.x, -p.y));
}

float height_at(int ax, vec3 p, float tile, vec2 rid) {
	return texture(pbr, to_atlas(plane_uv(ax, p, rid), tile)).r;
}


// Echte Bodentexturen (tools/make_ground_tex.py): eine Ebene je Bodenart, 1 Bild = 2,5 m. Farbe + Höhe, Normale + Rauheit.
uniform sampler2DArray ground_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float layer[26];   // Atlas-Kachel -> Ebene, -1 = weiter die Kachel aus dem Atlas

// Zwei verschobene Abgriffe, nach Rauschen gemischt: das Bild wiederholt sich nirgends sichtbar.
void ground_tap(vec2 p, float lay, out vec4 c, out vec4 nr) {
	vec2 uv = p / 2.5;
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	float k = vnoise(p * 0.42 + 13.0) * 7.0;
	float i = floor(k);
	vec2 oa = sin(vec2(3.0, 7.0) * (i + lay));
	vec2 ob = sin(vec2(3.0, 7.0) * (i + 1.0 + lay));
	vec4 ca = textureGrad(ground_c, vec3(uv + oa, lay), gx, gy);
	vec4 cb = textureGrad(ground_c, vec3(uv + ob, lay), gx, gy);
	float f = smoothstep(0.25, 0.75, fract(k) + (cb.a - ca.a) * 0.25);
	c = mix(ca, cb, f);
	nr = mix(textureGrad(ground_n, vec3(uv + oa, lay), gx, gy), textureGrad(ground_n, vec3(uv + ob, lay), gx, gy), f);
}

// Tiefe: der Blickstrahl läuft in kleinen Schritten durchs Höhenbild, Steine und Erdbrocken verdecken, was dahinter liegt.
uniform float relief = 1.0;   // 0 = aus (niedrige Grafik), world.gd apply_quality
const float RELIEF_DEPTH = 0.075;   // Meter vom höchsten zum tiefsten Punkt
vec3 relief_pos(vec3 p, vec3 v, float lay, float k) {
	vec2 gx = dFdx(p.xz / 2.5);
	vec2 gy = dFdy(p.xz / 2.5);
	vec2 slide = -v.xz / max(v.y, 0.3) * RELIEF_DEPTH * k;
	// nur der stärkere der zwei Abgriffe aus ground_tap: auf den paar Zentimetern ändert sich die Mischung nicht
	float bk = vnoise(p.xz * 0.42 + 13.0) * 7.0;
	vec2 uv0 = p.xz / 2.5 + sin(vec2(3.0, 7.0) * (floor(bk) + step(0.5, fract(bk)) + lay));
	vec2 uvs = slide / 2.5;
	float d = 0.0;
	float gap0 = 1.0 - textureGrad(ground_c, vec3(uv0, lay), gx, gy).a;
	for (int s = 1; s <= 6; s++) {
		float d1 = float(s) / 6.0;
		float gap = 1.0 - textureGrad(ground_c, vec3(uv0 + uvs * d1, lay), gx, gy).a - d1;
		if (gap <= 0.0) {
			float lo = d1 - 1.0 / 6.0;   // genauer zwischen den beiden Schritten, sonst bekommen Laub und Steine Treppenkanten
			float hi = d1;
			for (int r = 0; r < 3; r++) {
				d = mix(lo, hi, clamp(gap0 / max(gap0 - gap, 0.001), 0.15, 0.85));
				float g = 1.0 - textureGrad(ground_c, vec3(uv0 + uvs * d, lay), gx, gy).a - d;
				if (g > 0.0) { lo = d; gap0 = g; } else { hi = d; gap = g; }
			}
			break;
		}
		gap0 = gap;
		d = d1;
	}
	return p + vec3(slide.x, 0.0, slide.y) * d;
}

// Von oben und von den Seiten, weich überblendet. off = Neigung der Normale in Weltrichtung.
void ground_tri(vec3 p, vec3 bw, float lay, out vec4 c, out vec3 off, out float rough) {
	c = vec4(0.0);
	off = vec3(0.0);
	rough = 0.0;
	vec4 a;
	vec4 nr;
	if (bw.y > 0.04) {
		ground_tap(p.xz, lay, a, nr);
		c += a * bw.y;
		off += vec3(nr.r - 0.5, 0.0, nr.g - 0.5) * bw.y;
		rough += nr.b * bw.y;
	}
	if (bw.x > 0.04) {
		ground_tap(vec2(p.z, -p.y), lay, a, nr);
		c += a * bw.x;
		off += vec3(0.0, 0.5 - nr.g, nr.r - 0.5) * bw.x;
		rough += nr.b * bw.x;
	}
	if (bw.z > 0.04) {
		ground_tap(vec2(p.x, -p.y), lay, a, nr);
		c += a * bw.z;
		off += vec3(nr.r - 0.5, 0.5 - nr.g, 0.0) * bw.z;
		rough += nr.b * bw.z;
	}
}

// Weicher Boden: statt eines harten Texels werden die vier umliegenden (je mit eigener Bodenart)
// bilinear gemischt. Wirkt wie gefilterte Texturen, bleibt aber nahtlos über gedrehte Flecken.
vec3 smooth_col(int ax, vec3 p, vec2 rid, float tile0, bool grassy, vec3 n, vec3 d1, vec3 d2, out vec3 pbr_out) {
	float a = dot(p, d1) * texel - 0.5;
	float b = dot(p, d2) * texel - 0.5;
	float fa = fract(a);
	float fb = fract(b);
	vec3 p0 = p - d1 * (fa / texel) - d2 * (fb / texel);
	vec3 col = vec3(0.0);
	pbr_out = vec3(0.0);
	for (int j = 0; j < 4; j++) {
		vec3 q = p0 + d1 * (float(j % 2) / texel) + d2 * (float(j / 2) / texel);
		float w = (j % 2 == 1 ? fa : 1.0 - fa) * (j / 2 == 1 ? fb : 1.0 - fb);
		float t = tile0;
		if (grassy) {
			float wt = 0.0;
			t = ground_tile(n, q.xz, wt);
		}
		vec2 uv = to_atlas(plane_uv(ax, q, rid), t);
		col += texture(atlas, uv).rgb * w;
		pbr_out += texture(pbr, uv).rgb * w;
	}
	return col;
}


// Steigung eines weichen Rauschens (Gradientenrauschen, fünften Grades): zeigt keine Zellkanten.
vec2 slope_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	vec2 g[4];
	float v[4];
	for (int k = 0; k < 4; k++) {
		vec2 o = vec2(float(k % 2), float(k / 2));
		float a = hash2(i + o) * 6.2832;
		g[k] = vec2(cos(a), sin(a));
		v[k] = dot(g[k], f - o);
	}
	return g[0] + u.x * (g[1] - g[0]) + u.y * (g[2] - g[0]) + u.x * u.y * (g[0] - g[1] - g[2] + g[3])
		+ du * (u.yx * (v[0] - v[1] - v[2] + v[3]) + vec2(v[1], v[2]) - v[0]);
}


// Schnee/Wüste aus der Biomkarte, die Grenze in Zungen und Buchten verwirbelt (sonst zeichnen Kartenpixel und Rauschzellen Ecken)
vec2 biome_at(vec2 xz) {
	vec2 w = (vec2(fbm(xz * 0.33 + 2.0), fbm(xz * 0.33 + 51.0)) - 0.5) * 7.0 + (vec2(vnoise(xz * 1.7 + 8.0), vnoise(xz * 1.7 + 60.0)) - 0.5) * 1.6;
	return texture(biome_map, (xz + w + world_half) / world_size).rg;
}

// Wie gut Schnee am Hang liegen bleibt: deckend oder gar nicht, mit zackiger Kante. Halb durchsichtiger Schnee zeigte die Dreiecke des Geländes.
float snow_hold(float ny, vec3 p) {
	return smoothstep(0.27, 0.34, ny + (vnoise(p.xz * 1.9 + p.y * 0.9) - 0.5) * 0.16 + (vnoise(p.xz * 6.7 - p.y * 2.0) - 0.5) * 0.08);
}

void fragment() {
	float mtile = floor(UV.x * tiles);
	vec3 n = normalize(wnrm);
	vec3 col;
	vec3 px;
	vec3 nw = n;
	float shore = 0.0;
	bool cave = abs(mtile - t_cave) < 0.5 && layer[int(t_cave + 0.5)] >= 0.0;
	if (abs(n.y) > 0.01 || cave) {
		// Oberfläche: Bodenart wählen, dann triplanar
		float tile = mtile;
		float wetg = 0.0;   // Bodenfeuchte aus der Karte (Ufer, Wald)
		if (abs(mtile - t_grass) < 0.5) {
			tile = ground_tile(n, wpos.xz, wetg);
			shore = smoothstep(0.75, 1.0, wetg);
		}
		// geglättete Normalen zeigen an Kanten schräg zur echten Fläche: Ebenen, auf denen die Textur dort verschmieren würde, fallen weg
		vec3 ng = abs(normalize(cross(dFdx(wpos), dFdy(wpos)) + vec3(1e-9)));
		vec3 bw = pow(abs(n), vec3(cave ? 4.0 : 6.0)) * (smoothstep(vec3(0.2), vec3(0.6), ng) + 0.0001);
		bw /= (bw.x + bw.y + bw.z);
		bw = max(bw - 0.04, vec3(0.0));
		bw /= (bw.x + bw.y + bw.z);
		vec4 c4;
		vec3 off;
		float ro;
		vec3 sp = wpos;   // Stelle, die man wirklich sieht (Tiefe)
		float rk = relief * smoothstep(0.7, 0.9, n.y) * (1.0 - smoothstep(9.0, 17.0, length(VERTEX)));
		if (rk > 0.01 && layer[int(tile + 0.5)] >= 0.0) {
			sp = relief_pos(wpos, normalize(CAMERA_POSITION_WORLD - wpos), layer[int(tile + 0.5)], rk);
		}
		if (abs(mtile - t_grass) < 0.5) {
			// Bodenarten weich überblenden: Art an vier Punkten eines 0,35-m-Rasters; dazwischen gewinnt, was höher liegt
			// (Kiesel und Halme ragen über die Grenze)
			const float G = 0.35;
			vec2 ga = wpos.xz / G - 0.5 + (vec2(vnoise(wpos.xz * 7.0), vnoise(wpos.xz * 7.0 + 31.0)) - 0.5) * 0.9;
			vec2 gf = smoothstep(0.0, 1.0, fract(ga));
			vec2 g0 = (floor(ga) + 0.5) * G;
			float tt[4];
			float ww[4];
			float wt;
			for (int j = 0; j < 4; j++) {
				tt[j] = ground_tile(n, g0 + vec2(float(j % 2), float(j / 2)) * G, wt);
				ww[j] = (j % 2 == 1 ? gf.x : 1.0 - gf.x) * (j / 2 == 1 ? gf.y : 1.0 - gf.y);
			}
			vec4 sum = vec4(0.0);
			vec3 osum = vec3(0.0);
			float rsum = 0.0;
			float wsum = 0.0;
			float best = -1.0;
			for (int j = 0; j < 4; j++) {
				float w = 0.0;
				bool first = true;
				for (int k = 0; k < 4; k++) {   // gleiche Art nur einmal abtasten
					if (abs(tt[k] - tt[j]) < 0.5) {
						if (k < j) { first = false; }
						w += ww[k];
					}
				}
				if (!first || w < 0.004) { continue; }
				ground_tri(sp, bw, layer[int(tt[j] + 0.5)], c4, off, ro);
				if (abs(tt[j] - t_leaf) < 0.5) {   // Laubboden: nur im Herbst frisch und rot, sonst vermoderte Blätter mit grünem Schimmer
					float ll = dot(c4.rgb, vec3(0.3, 0.59, 0.11));
					float green = smoothstep(0.45, 0.75, vnoise(wpos.xz * 1.3 + 40.0));
					vec3 old = ll * mix(vec3(1.5, 1.22, 0.78), vec3(1.05, 1.35, 0.55), green * 0.7);
					c4.rgb = mix(old * 1.15, c4.rgb, 0.15 + 0.85 * autumn);
				}
				w = w * w * exp2(c4.a * 5.0);
				sum += c4 * w;
				osum += off * w;
				rsum += ro * w;
				wsum += w;
				if (w > best) { best = w; tile = tt[j]; }
			}
			c4 = sum / wsum;
			off = osum / wsum;
			ro = rsum / wsum;
		} else if (layer[int(tile + 0.5)] >= 0.0) {
			ground_tri(sp, bw, layer[int(tile + 0.5)], c4, off, ro);
		} else {   // Pflaster und Ähnliches: Kachel aus dem Atlas
			int ax = bw.y > 0.5 ? 1 : (bw.x > bw.z ? 0 : 2);
			vec3 d1 = ax == 0 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
			vec3 d2 = ax == 1 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
			vec2 rid = region(wpos.xz);
			vec3 pj;
			c4 = vec4(smooth_col(ax, wpos, rid, tile, false, n, d1, d2, pj), 0.5);
			float e = 1.0 / texel;
			off = -(d1 * (height_at(ax, wpos + d1 * e, tile, rid) - height_at(ax, wpos - d1 * e, tile, rid))
				+ d2 * (height_at(ax, wpos + d2 * e, tile, rid) - height_at(ax, wpos - d2 * e, tile, rid))) * 0.3 * bump;
			ro = pj.g;
		}
		if (cave) {
			// Höhle: Fels mit Kies- und Erdflecken, räumlich verrauscht (läuft über Boden, Wand und Decke weiter) und weich überblendet
			vec2 cq = wpos.xz + vec2(wpos.y * 0.83, wpos.y * -0.61);
			float cm = fbm(cq * 0.35 + 71.0) + (vnoise(cq * 3.1) - 0.5) * 0.12;
			float kd = smoothstep(0.38, 0.28, cm);
			float kg = smoothstep(0.6, 0.7, cm) * smoothstep(0.1, 0.6, n.y);   // Kies bleibt nur liegen
			float k2 = max(kd, kg);
			if (k2 > 0.01) {
				vec4 c2;
				vec3 of2;
				float r2;
				ground_tri(sp, bw, layer[int((kd > kg ? t_dirt : t_gravel) + 0.5)], c2, of2, r2);
				c2.rgb *= kd > kg ? vec3(0.95, 1.05, 1.15) : vec3(1.0);   // Erde hier unten grauer als draußen
				float f = smoothstep(0.35, 0.65, k2 + (c2.a - c4.a) * 0.5 * (1.0 - abs(2.0 * k2 - 1.0)));
				c4 = mix(c4, c2, f);
				off = mix(off, of2, f);
				ro = mix(ro, r2, f);
			}
			float band = fbm(vec2(wpos.x + wpos.z * 0.7, wpos.y * 2.2) * 0.3 + 5.0);   // Gesteinsbänder
			c4.rgb *= 0.78 + 0.44 * band;
		}
		// Fugen und Mulden dunkel, Kuppen hell; nah kommt feines Korn dazu
		float nearg = 1.0 - smoothstep(6.0, 26.0, length(VERTEX));
		float grit = vnoise(sp.xz * 38.0) * 0.6 + vnoise(sp.xz * 90.0 + 4.0) * 0.4 - 0.5;
		c4.rgb *= mix(0.62, 1.16, smoothstep(0.18, 0.75, c4.a)) * (1.0 + grit * 0.26 * nearg);
		// kleine Buckel und Trittmulden (20-90 cm), damit die Fläche nicht wie ein Brett im Licht liegt
		const mat2 R1 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));   // gedreht und mit weichen Hängen: sonst zeichnet flaches Licht die Rauschzellen als Vierecke
		const mat2 R2 = mat2(vec2(0.28, 0.96), vec2(-0.96, 0.28));
		vec2 bs = (slope_noise(R1 * wpos.xz * 2.0 + 3.0) * R1 * 0.12 + slope_noise(R2 * wpos.xz * 5.1 + 8.0) * R2 * 0.13) * 1.3;
		off -= vec3(bs.x, 0.0, bs.y) * 0.75 * smoothstep(0.5, 0.9, n.y) * nearg;
		ro = clamp(ro + 0.12 + grit * 0.15, 0.0, 1.0);
		col = c4.rgb;
		px = vec3(c4.a, ro, 0.0);
		nw = normalize(n + off * 2.6 * (1.0 - 0.6 * smoothstep(20.0, 60.0, length(VERTEX))));
		// Farbvariation in drei Größen: weite Flächen trockener/satter, mittlere Flecken heller/dunkler
		if (tile == t_grass || tile == t_moss || tile == t_leaf) {
			float mid2 = fbm(wpos.xz * 0.11 + 11.0);
			vec3 dry = vec3(1.3, 1.08, 0.72);
			vec3 lush = vec3(0.9, 1.0, 0.92);
			float dryk = dry_patch(wpos.xz) * (1.0 - wetg) * (tile == t_moss ? 0.0 : 1.0);
			if (tile == t_grass) { col = mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 0.78) * 0.82; }   // Boden zwischen den Halmen: erdiger als sie
			col *= mix(lush, dry, dryk) * (0.92 + 0.16 * mid2);
			col *= 1.0 - 0.22 * wetg - 0.22 * smoothstep(0.65, 1.0, wetg);   // feuchter Boden am Wasser: dunkler und satter
			// Biome aus der Biomkarte (world.gd _build_biomes), je Texel verrauscht: ausgefranste Ränder
			vec2 bm = max(biome_at(wpos.xz), season_cover(wpos.xz));   // Biome wandern mit der Jahreszeit
			float jit = (fbm(wpos.xz * 0.21 + 17.0) - 0.5) * 0.5 + (vnoise(wpos.xz * 5.3) - 0.5) * 0.16 + (px.r - 0.5) * 0.18;
			float lum = dot(col, vec3(0.3, 0.59, 0.11));
			col = mix(col, col * vec3(1.22, 0.98, 0.62), autumn * 0.55 * (1.0 - smoothstep(0.2, 0.6, bm.r)));   // Herbst: welk
			float snowr = bm.r;
			float frost = smoothstep(0.05, 0.45, snowr);   // vor dem Schnee: blasses, reifiges Gras
			col = mix(col, vec3(lum) * vec3(0.95, 1.0, 1.05) + 0.06, frost * 0.6);
			float snow_k = smoothstep(0.45, 0.6, snowr + jit) * snow_hold(n.y, wpos);
			float slope_k = smoothstep(0.85, 0.65, n.y);   // am Steilhang verdeckt der Schnee den Boden darunter ganz
			nw = normalize(mix(nw, n, snow_k * slope_k));
			col = mix(col, vec3(0.74, 0.78, 0.85) * (0.9 + 0.8 * mix(lum - 0.3, -0.1, slope_k)), snow_k);   // nicht ganz weiß: sonst reißt er in der Sonne aus
			float dryb = smoothstep(0.05, 0.45, bm.g);   // vor der Wüste: trockenes, gelbes Gras
			col = mix(col, col * vec3(1.25, 1.05, 0.6), dryb * 0.7);
			float sand_k = smoothstep(0.45, 0.6, bm.g + jit);
			col = mix(col, vec3(0.66, 0.5, 0.3) * (0.9 + 0.7 * (lum - 0.3)) * (0.94 + 0.12 * fbm(wpos.xz * 0.05 + 7.0)), sand_k);
			col = mix(col, col * vec3(0.9, 0.95, 1.04) + 0.04, winter * sand_k * 0.5);   // Winter: kühler, blasser Sand
			// Ferne: dort ist das Gras (Karten) schon in den Boden gesunken; der Boden malt es als Bild weiter,
			// mit Halm-Streifen und Farbe der Gras-Karten (world.gd GRASS_FADE 34-52 m)
			if (tile == t_grass) {
				float far = smoothstep(26.0 * grass_k, 48.0 * grass_k, length(VERTEX)) * (1.0 - smoothstep(0.05, 0.4, max(bm.r, bm.g)));
				float streak = vnoise(vec2(wpos.x * 7.0, wpos.z * 7.0)) * 0.6 + vnoise(wpos.xz * 2.3 + 5.0) * 0.4;
				vec3 gcol = vec3(0.1, 0.17, 0.045) * (0.72 + 0.5 * streak) * mix(vec3(1.0), vec3(1.55, 1.06, 0.62), dryk);
				col = mix(col, gcol, far * 0.85);
			}
		} else {
			col *= 0.95 + 0.1 * fbm(wpos.xz * 0.11 + 11.0);
			if (tile == t_gravel && abs(mtile - t_grass) < 0.5) {
				col *= vec3(0.8, 0.79, 0.74);   // Kiesflecken in der Wiese: gedeckter als das Bachbett
				if (texture(soil, (wpos.xz + world_half) / world_size).b > 0.3) {
					col *= vec3(1.3, 1.02, 0.72);   // Karawanenstraße: ockerfarbener Kies (Hauswege sind braune Erde)
				}
			}
			if (abs(mtile - t_grass) < 0.5) {
				// Karawanenstraße: Sand und Schnee wehen vom Rand her darüber und sammeln sich zwischen den Steinen
				float road = texture(soil, (wpos.xz + world_half) / world_size).b;
				float drift = road <= 0.3 ? 1.0 : smoothstep(0.35, 0.75, 1.15 - smoothstep(0.38, 0.85, road) + (fbm(wpos.xz * 0.45 + 3.0) - 0.5) * 1.3 - (px.r - 0.45) * 0.9);
				drift *= 1.0 - smoothstep(0.62, 0.95, texture(splat, (wpos.xz + world_half) / world_size).a + (vnoise(wpos.xz * 1.7) - 0.5) * 0.25);   // Pechboden: warm und klebrig, da bleibt nichts liegen
				// Erd-/Kiesflecken in Wüste und Schnee: wie der Boden dort einfärben, sonst stehen braune Inseln im Sand
				vec2 bm = max(biome_at(wpos.xz), season_cover(wpos.xz));
				float jit = (fbm(wpos.xz * 0.21 + 17.0) - 0.5) * 0.5 + (vnoise(wpos.xz * 5.3) - 0.5) * 0.16 + (px.r - 0.5) * 0.18;
				float lum = dot(col, vec3(0.3, 0.59, 0.11));
				float snow_k = drift * smoothstep(0.45, 0.6, bm.r + jit) * snow_hold(n.y, wpos);
				float slope_k = smoothstep(0.85, 0.65, n.y);
				nw = normalize(mix(nw, n, snow_k * slope_k));
				col = mix(col, vec3(0.74, 0.78, 0.85) * (0.9 + 0.8 * mix(lum - 0.3, -0.1, slope_k)), snow_k);
				col = mix(col, vec3(0.66, 0.5, 0.3) * (0.9 + 0.7 * (lum - 0.3)) * (0.94 + 0.12 * fbm(wpos.xz * 0.05 + 7.0)), drift * smoothstep(0.45, 0.6, bm.g + jit));
			}
		}
		// Strand und Meeresgrund am Weltrand: unten nass und dunkel, oben trocken mit Rippeln
		float beach = smoothstep(2.2, 1.3, wpos.y) * step(world_half - 40.0, max(abs(wpos.x), abs(wpos.z)));
		if (beach > 0.0) {
			vec2 bw = max(biome_at(wpos.xz), season_cover(wpos.xz));   // im Schneeland liegt auch am Strand Schnee, nur der Spülsaum bleibt frei
			beach *= 1.0 - smoothstep(0.45, 0.6, bw.r + (fbm(wpos.xz * 0.21 + 17.0) - 0.5) * 0.5) * smoothstep(0.95, 1.25, wpos.y);
			float grains = vnoise(wpos.xz * 23.0) * 0.6 + vnoise(wpos.xz * 9.0) * 0.4;
			vec3 sandc = vec3(0.56, 0.45, 0.28) * (0.8 + 0.18 * grains + 0.2 * fbm(wpos.xz * 0.3 + 3.0));
			sandc *= mix(0.55, 1.0, smoothstep(0.92, 1.2, wpos.y + (fbm(wpos.xz * 0.35) - 0.5) * 0.25));
			col = mix(col, sandc, beach);
		}
	} else {
		// Seitenwand (Höhle, Gewölbe, Klippe): Mesh-UV wie bei den Blöcken
		vec2 luv = vec2(UV.x * tiles - mtile, UV.y);
		vec2 auv = to_atlas(luv, mtile);
		if (layer[int(mtile + 0.5)] >= 0.0) {   // Erd- und Felswände: gleiche Texturen wie der Boden
			vec4 c4;
			vec3 off;
			float ro;
			vec3 bw = pow(abs(n), vec3(6.0));
			ground_tri(wpos, bw / (bw.x + bw.y + bw.z), layer[int(mtile + 0.5)], c4, off, ro);
			col = c4.rgb * (0.8 + 0.35 * fbm(vec2((wpos.x + wpos.z) * 0.5, wpos.y * 2.0) + 5.0));
			px = vec3(c4.a, ro, 0.0);
			nw = normalize(n + off * 1.7);
		} else {
			col = texture(atlas, auv).rgb;
			px = texture(pbr, auv).rgb;
		}
		if (abs(mtile - t_cave) < 0.5) {
			// Höhlenwand: großflächig hellere/dunklere Gesteinsbänder statt gleicher Blöcke
			float b = fbm(vec2(wpos.x + wpos.z * 0.7, wpos.y * 2.2) * 0.3 + 5.0);
			col *= 0.78 + 0.44 * b;
		}
	}
	ALBEDO = albedo_color.rgb * COLOR.rgb * col;
	ALBEDO *= 1.0 - cloud_shade(wpos.xz) * 0.4 * smoothstep(0.2, 0.6, wnrm.y);   // Wolkenschatten wandern übers Land
	ROUGHNESS = px.g;
	METALLIC = px.b;
	SPECULAR = 0.22;
	if (mud_on > 0.5) {
		vec2 mt = texture(mud_map, (wpos.xz + world_half) / world_size).rg;
		float md = smoothstep(0.35, 1.0, mt.r);   // Ufer gleich neben dem Wasser bleibt Wiese
		if (mt.r > 0.01 || mt.g > 0.01) {
			float lm = dot(ALBEDO, vec3(0.3, 0.59, 0.11));
			float bed = smoothstep(0.5, 0.85, mt.g + (fbm(wpos.xz * 1.3 + 2.0) - 0.5) * 0.3) * smoothstep(0.3, 0.7, wnrm.y);
			vec3 mudc = vec3(0.105, 0.072, 0.043) * (0.6 + lm * 2.0) * (0.65 + 0.7 * fbm(wpos.xz * 1.7 + 9.0));
			// ganz ausgetrocknet: heller, mit Trockenrissen
			float dryness = 1.0 - smoothstep(0.05, 0.6, md);
			vec2 cp = wpos.xz * 1.6 + vec2(fbm(wpos.xz * 1.1), fbm(wpos.xz * 1.1 + 5.0)) * 0.7;
			vec2 ci = floor(cp);
			float d1c = 9.0;
			float d2c = 9.0;
			for (int y = -1; y <= 1; y++) {
				for (int x = -1; x <= 1; x++) {
					vec2 cc = ci + vec2(float(x), float(y));
					float dc = length(cp - cc - 0.15 - 0.7 * vec2(hash2(cc + 2.1), hash2(cc + 8.4)));
					if (dc < d1c) { d2c = d1c; d1c = dc; } else if (dc < d2c) { d2c = dc; }
				}
			}
			float crackm = 1.0 - smoothstep(0.02, 0.09, d2c - d1c);
			mudc = mix(mudc, mudc * vec3(2.0, 1.95, 1.8) * (1.0 - 0.65 * crackm), dryness);
			ALBEDO = mix(ALBEDO * mix(1.0, 0.6, md), mudc, bed);
			ROUGHNESS = mix(ROUGHNESS, 0.32, md * 0.8);   // nass glänzt
		}
	}
	ROUGHNESS = mix(ROUGHNESS, 0.42, shore * 0.8);   // nasser Saum am Ufer
	if (wet > 0.01 && abs(mtile - t_grass) < 0.5 && n.y > 0.3) {
		// Regen: Boden dunkel und glänzend; in flachen Senken (unregelmäßig, nach Rauschen und Relief) steht Wasser
		vec2 dryc = max(biome_at(wpos.xz), season_cover(wpos.xz));
		float w = wet * (1.0 - smoothstep(0.15, 0.5, max(dryc.x, dryc.y)));
		ALBEDO *= 1.0 - 0.38 * w;
		ROUGHNESS = mix(ROUGHNESS, ROUGHNESS * 0.55, w);
		float basin = fbm(wpos.xz * 0.42 + 23.0) + (px.r - 0.5) * 0.22 + (vnoise(wpos.xz * 2.6) - 0.5) * 0.06;
		float pud = smoothstep(0.43, 0.37, basin + (1.0 - wet) * 0.18) * smoothstep(0.975, 0.995, n.y) * smoothstep(0.1, 0.5, w);
		if (pud > 0.0) {
			ALBEDO *= 1.0 - 0.55 * pud;
			ROUGHNESS = mix(ROUGHNESS, 0.05, pud);
			SPECULAR = mix(0.35, 0.75, pud);
			vec2 rg = rain > 0.05 && length(VERTEX) < 22.0 ? rain_rings(wpos.xz * 1.6, TIME) * rain * 0.3 : vec2(0.0);
			nw = normalize(mix(nw, vec3(rg.x, 1.0, rg.y), pud));
		}
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	if (grid_on > 0.5) {
		float rr = length(wpos.xz - grid_center);
		float a = 1.0 - smoothstep(grid_radius * 0.6, grid_radius, rr);
		vec2 g = abs(fract(wpos.xz) - 0.5);
		vec2 w = fwidth(wpos.xz) * 1.2;
		float line = max(smoothstep(0.5 - w.x, 0.5, g.x), smoothstep(0.5 - w.y, 0.5, g.y));
		vec3 ok_col = grid_ok > 0.5 ? vec3(0.35, 0.95, 0.45) : vec3(1.0, 0.3, 0.25);
		vec2 dd = max(max(grid_fp.xy - wpos.xz, wpos.xz - grid_fp.zw), vec2(0.0));
		float dfp = max(dd.x, dd.y);
		float in_fp = 1.0 - step(0.001, dfp);
		float in_fall = (1.0 - in_fp) * (1.0 - step(grid_falloff, dfp)) * step(0.01, grid_falloff);
		ALBEDO = mix(ALBEDO, ok_col, in_fp * 0.35 + in_fall * 0.12);
		ALBEDO = mix(ALBEDO, mix(vec3(1.0), ok_col, in_fp), line * a * mix(0.35, 0.8, in_fp));
		EMISSION = ok_col * line * a * in_fp * 0.25;
	}
}
