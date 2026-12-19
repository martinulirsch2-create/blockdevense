"""Grasbild für die Ferne: dieselben Halme wie shaders/grass_cards.gdshader, einmal fertig gemalt (assets/textures/grass_far.png).
Grau = Helligkeit / 1.2, Alpha = Halm. Läuft ohne Zusatzpakete."""
import math, os, struct, zlib
W, H, SS, WIDTH = 512, 128, 3, 2.0   # Bild deckt zwei Rasenkarten nebeneinander ab
fr = lambda v: v - math.floor(v)
h1 = lambda n: fr(math.sin(n * 127.1) * 43758.5453)
mix = lambda a, b, t: a + (b - a) * t
blades = []
for l, n in enumerate((11, 17, 25)):
    n2 = int(n * WIDTH)
    for c in range(n2):
        s = c * 1.37 + l * 91.7 + 4.2
        blades.append((l, n2, c, mix(0.45, 1.0, h1(s)), h1(s + 3.1), h1(s + 7.7), mix(0.2, 0.36, h1(s + 5.3)), mix(0.78, 1.12, h1(s + 9.9)) * (0.66 + 0.17 * l)))
def sample(u, v):
    for l, n, c, bh, a, b, w, val in blades:
        if v > bh: continue
        tt = v / bh
        d = u * n - (c + 0.5 + (a - 0.5) * 0.5 + (b - 0.5) * 1.8 * tt * tt)
        d -= round(d / n) * n   # nahtlos
        if abs(d) < w * (1 - tt) + 0.06: return val
    return None
rows = bytearray()
for y in range(H):
    rows.append(0)
    for x in range(W):
        tot = 0.0; hit = 0
        for j in range(SS):
            for i in range(SS):
                r = sample((x + (i + .5) / SS) / W, 1 - (y + (j + .5) / SS) / H)
                if r is not None: tot += r; hit += 1
        rows += bytes((min(255, int((tot / hit if hit else 0.8) / 1.2 * 255)), int(255 * hit / SS / SS)))
chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
out = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "grass_far.png")
open(out, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 4, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b""))
