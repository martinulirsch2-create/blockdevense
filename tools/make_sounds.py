# Erzeugt alle Soundeffekte und die Hintergrundmusik von Blockdevense per Klangsynthese
# (keine fremden Dateien, keine Lizenzfragen). Braucht numpy, z. B. über Blenders Python:
#   blender -b --factory-startup --python tools/make_sounds.py
# Ausgabe: assets/sounds/*.wav (16 Bit, mono). Zufall mit festem Startwert -> immer gleich.
import numpy as np
import wave, os, math

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")
SR = 22050
rng = np.random.default_rng(7)


# ------------------------------------------------------------------ Bausteine
def t_axis(dur, sr=SR):
    return np.arange(int(dur * sr)) / sr


def noise(dur, sr=SR):
    return rng.standard_normal(int(dur * sr))


def shaped(x, lo=0.0, hi=None, sr=SR, tilt=0.0):
    """Rauschen/Signal im Frequenzbereich filtern: Band lo..hi (weiche Kanten), tilt dB/Oktave."""
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / sr)
    hi = hi or sr / 2
    g = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    if tilt:
        g *= (np.maximum(f, 20) / 1000) ** (tilt / 6.02)
    return np.fft.irfft(X * g, n)


def env(n, a=0.005, d=0.2, sr=SR, sustain=0.0):
    """Hüllkurve: linearer Anstieg in a s, dann exponentielles Abklingen (Zeitkonstante d)."""
    t = np.arange(n) / sr
    e = np.exp(-np.maximum(t - a, 0) / max(d, 1e-4)) * (1 - sustain) + sustain
    e *= np.clip(t / max(a, 1e-4), 0, 1)
    return e


def fade(x, fin=0.005, fout=0.02, sr=SR):
    x = x.copy()
    a, b = int(fin * sr), int(fout * sr)
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def sine(freq, dur, sr=SR, phase=0.0):
    """freq: Zahl oder Array (Glissando)."""
    n = int(dur * sr)
    f = np.full(n, freq, float) if np.isscalar(freq) else np.asarray(freq, float)[:n]
    return np.sin(2 * np.pi * np.cumsum(f) / sr + phase)


def saw(freq, dur, sr=SR):
    n = int(dur * sr)
    f = np.full(n, freq, float) if np.isscalar(freq) else np.asarray(freq, float)[:n]
    ph = np.cumsum(f) / sr
    return 2 * (ph % 1.0) - 1


def pluck(freq, dur, sr=SR, bright=0.5, decay=0.996):
    """Karplus-Strong (gezupfte Saite), blockweise vektorisiert."""
    n = int(dur * sr)
    p = max(2, int(round(sr / freq)))
    buf = rng.uniform(-1, 1, p)
    buf = shaped(np.tile(buf, 4), 0, 1200 + 5000 * bright, sr)[:p]
    out = np.empty(n + p)
    out[:p] = buf
    i = p
    while i < n + p:
        prev = out[i - p:i]
        blk = decay * 0.5 * (prev + np.roll(prev, 1))
        m = min(p, n + p - i)
        out[i:i + m] = blk[:m]
        i += m
    y = out[p:p + n]
    return y * env(n, 0.002, dur * 0.6, sr)


def reverb(x, sr=SR, time=1.6, mix=0.3, tail=None):
    """Faltung mit abklingendem Rauschen (Saal). tail: Länge des Nachhalls in s."""
    tail = tail or time
    m = int(tail * sr)
    ir = rng.standard_normal(m) * np.exp(-np.arange(m) / sr / (time / 6.9))
    ir = shaped(ir, 200, 6000, sr)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    L = len(x) + m
    nfft = 1 << (L - 1).bit_length()
    wet = np.fft.irfft(np.fft.rfft(x, nfft) * np.fft.rfft(ir, nfft), nfft)[:L]
    dry = np.concatenate([x, np.zeros(m)])
    return dry * (1 - mix) + wet * mix * 1.5


def norm(x, peak=0.7):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def mix(*parts):
    n = max(len(p) for p in parts)
    y = np.zeros(n)
    for p in parts:
        y[:len(p)] += p
    return y


def at(x, start, total_len, sr=SR):
    y = np.zeros(total_len)
    s = int(start * sr)
    e = min(total_len, s + len(x))
    if s < total_len:
        y[s:e] += x[:e - s]
    return y


def save(name, x, sr=SR, peak=0.7, rev=None):
    if rev:
        x = reverb(x, sr, *rev)
    x = fade(norm(x, peak), 0.002, 0.03, sr)
    os.makedirs(OUT, exist_ok=True)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())
    print("  ", name, round(len(x) / sr, 2), "s")


def save_loop(name, x, sr=SR, peak=0.6, xf=0.4):
    """Nahtlose Schleife: Ende in den Anfang überblenden."""
    k = int(xf * sr)
    y = x[:-k].copy()
    y[:k] = y[:k] * np.linspace(0, 1, k) + x[-k:] * np.linspace(1, 0, k)
    y = norm(y, peak)
    os.makedirs(OUT, exist_ok=True)
    data = (np.clip(y, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())
    print("  ", name, "(Schleife)", round(len(y) / sr, 2), "s")


def formant(x, freqs, bw=120, sr=SR):
    """Vokal-Färbung: Summe schmaler Bänder."""
    return sum(shaped(x, f - bw, f + bw, sr) for f in freqs)


# ------------------------------------------------------------------ Effekte
def whoosh(dur=0.28, f0=500, f1=2500, amp=1.0):
    n = int(dur * SR)
    x = noise(dur)
    out = np.zeros(n)
    steps = 12
    for i in range(steps):
        a, b = i * n // steps, (i + 1) * n // steps
        c = f0 + (f1 - f0) * math.sin(math.pi * (i + 0.5) / steps)
        out[a:b] = shaped(x, c * 0.6, c * 1.4)[a:b]
    w = np.sin(np.pi * np.linspace(0, 1, n)) ** 2
    return out * w * amp


def thump(f=90, dur=0.25, d=0.06):
    n = int(dur * SR)
    fr = f * (1 + 1.5 * np.exp(-np.arange(n) / SR / 0.02))
    return sine(fr, dur) * env(n, 0.001, d)


r2 = np.random.default_rng(11)   # eigener Zufall für Schritte/Hiebe (stört die anderen nicht)


def crackle(dur, rate, lo, hi, d):
    """Unregelmäßiges Knistern: viele winzige Impulse, gefiltert, mit Hüllkurve."""
    n = int(dur * SR)
    imp = (r2.random(n) < rate / SR) * r2.uniform(-1, 1, n)
    return shaped(imp, lo, hi) * env(n, 0.002, d) * 6


def click(dur=0.05, lo=1500, hi=8000, d=0.01):
    n = int(dur * SR)
    return shaped(noise(dur), lo, hi) * env(n, 0.0005, d)


def sfx():
    print("Effekte:")
    for i in range(3):
        save("swing_%d" % i, whoosh(0.24 + 0.04 * i, 400 + 100 * i, 2200 + 300 * i), peak=0.5)
    for i in range(3):   # Holzhieb: rauer, kurzer Splitter-Schlag ohne Ton (nicht hohl)
        reverb(shaped(noise(0.25), 400, 1800), SR, 0.4, 0.15)   # alte Zufallsfolge verbrauchen, damit die übrigen Sounds gleich bleiben
        n = int(0.22 * SR)
        body = shaped(r2.standard_normal(n), 180 + 40 * i, 2600, tilt=-2) * env(n, 0.0008, 0.022)
        thud = shaped(r2.standard_normal(n), 60, 260) * env(n, 0.001, 0.03) * 1.6
        save("chop_%d" % i, mix(body, thud, crackle(0.2, 120 + 30 * i, 700, 4500, 0.05) * 0.5), peak=0.45)
    for i in range(3):   # Spitzhacke auf Stein: helles Klirren
        k = 0.9 + 0.12 * i
        x = mix(click(0.08, 2000, 9000, 0.012), sum(sine(f * k, 0.4) * env(int(0.4 * SR), 0.0005, 0.06 + j * 0.02) * 0.25
                                                   for j, f in enumerate([1800, 2650, 3900])), thump(180, 0.15, 0.03) * 0.5)
        save("mine_%d" % i, x, rev=(0.5, 0.15))
    for i in range(3):   # Treffer: trockenes, kurzes Klatschen/Knacken (kein tiefer Sinus-"Pups")
        noise(0.15)   # alte Zufallsfolge verbrauchen, damit die übrigen Sounds gleich bleiben
        n = int(0.16 * SR)
        k = 1 + 0.12 * (i - 1)
        snap = shaped(r2.standard_normal(n), 900 * k, 6500) * env(n, 0.0003, 0.006)
        body = shaped(r2.standard_normal(n), 300 * k, 1600, tilt=-1) * env(n, 0.0006, 0.022) * 0.9
        low = shaped(r2.standard_normal(n), 120, 380) * env(n, 0.001, 0.018) * 0.6
        save("hit_%d" % i, mix(snap, body, low, crackle(0.12, 200, 1500, 5000, 0.015) * 0.4), peak=0.6)
    for i in range(2):   # Treffer auf Holzbau
        x = mix(thump(110 + 20 * i, 0.35, 0.07), shaped(noise(0.3), 300, 2500) * env(int(0.3 * SR), 0.001, 0.05) * 0.6)
        save("hit_wood_%d" % i, x, rev=(0.5, 0.2))
    # Bogen: Sehne schnalzt + Sirren
    x = mix(pluck(110, 0.4, bright=0.9, decay=0.985) * 0.8, click(0.03, 800, 5000, 0.006), whoosh(0.3, 1500, 4000, 0.3))
    save("bow", x)
    for i in range(2):
        x = mix(thump(160 + 40 * i, 0.2, 0.03), click(0.05, 600, 3000, 0.01) * 0.6)
        save("arrow_hit_%d" % i, x, peak=0.6)
    for i in range(4):   # Schritte je Untergrund (wie in Blockspielen: man hört nur das Material)
        rng.standard_normal(int(0.16 * SR))   # Zufallsfolge der übrigen Sounds unverändert lassen
        k = 1 + 0.06 * (i - 1.5)
        n = int(0.2 * SR)
        # Gras: weiches Rascheln
        x = shaped(r2.standard_normal(n), 1200 * k, 7000) * env(n, 0.012, 0.04) * 0.6 \
            + crackle(0.2, 90, 2500 * k, 8000, 0.05) * 0.5
        save("step_grass_%d" % i, x, peak=0.3)
        # Erde/Sand: körniges Knirschen
        x = shaped(r2.standard_normal(n), 250 * k, 2200) * env(n, 0.006, 0.035) \
            + crackle(0.2, 160, 900, 4000, 0.04) * 0.7
        save("step_dirt_%d" % i, x, peak=0.3)
        # Stein: kurzes, hartes Klacken
        n2 = int(0.12 * SR)
        x = shaped(r2.standard_normal(n2), 900 * k, 5000) * env(n2, 0.0005, 0.008) \
            + shaped(r2.standard_normal(n2), 300 * k, 1100) * env(n2, 0.0008, 0.018) * 0.8
        save("step_stone_%d" % i, x, peak=0.3)
        # Holz: dumpfes Klopfen auf Brettern
        x = shaped(r2.standard_normal(n), 180 * k, 900) * env(n, 0.001, 0.03) \
            + shaped(r2.standard_normal(n), 1500, 4000) * env(n, 0.0005, 0.005) * 0.3
        save("step_wood_%d" % i, x, peak=0.3)
        # flaches Wasser: Plätschern
        n3 = int(0.3 * SR)
        x = shaped(r2.standard_normal(n3), 600 * k, 4500) * env(n3, 0.02, 0.08) * 0.6 \
            + crackle(0.3, 200, 1500, 6000, 0.08) * 0.6
        save("step_water_%d" % i, x, peak=0.3)
    save("land", mix(thump(70, 0.3, 0.06), shaped(noise(0.2), 100, 900) * env(int(0.2 * SR), 0.002, 0.05) * 0.6), peak=0.5)
    for i in range(2):   # Spieler verletzt: kurzes, gepresstes "Uh"
        d = 0.32
        n = int(d * SR)
        f = 150 * (1.1 - 0.25 * np.linspace(0, 1, n)) * (1 + 0.1 * i)
        v = formant(saw(f, d), [600, 1100, 2400]) + shaped(noise(d), 500, 3000) * 0.15
        save("hurt_%d" % i, v * env(n, 0.02, 0.12), peak=0.55)
    for i in range(3):   # Ork-Grunzen: tiefe Sägezahn-Stimme mit Formanten
        d = 0.45 + 0.1 * i
        n = int(d * SR)
        f = (80 + 12 * i) * (1 + 0.15 * np.sin(np.linspace(0, 3, n))) * (1 + 0.02 * rng.standard_normal(n).cumsum() / 200)
        v = formant(saw(f, d), [450, 900, 2200], 150) + shaped(noise(d), 200, 1500) * 0.2
        save("grunt_%d" % i, v * env(n, 0.04, 0.2), peak=0.6)
    for i in range(2):   # Todesschrei / Röcheln
        d = 0.9
        n = int(d * SR)
        f = (120 - 20 * i) * np.linspace(1.2, 0.6, n)
        v = formant(saw(f, d), [500, 1000, 2500], 160) + shaped(noise(d), 300, 2500) * 0.3
        save("die_%d" % i, v * env(n, 0.03, 0.35), peak=0.6)
    # Wolf: Heulen (Glissando mit Vibrato) und Knurren
    d = 2.4
    n = int(d * SR)
    tt = np.linspace(0, 1, n)
    f = 380 + 260 * np.sin(np.pi * np.clip(tt * 1.3, 0, 1)) ** 0.7 - 120 * tt + 8 * np.sin(2 * np.pi * 5.5 * tt * d)
    howl = formant(sine(f, d) + 0.3 * sine(f * 2, d) + 0.05 * noise(d), [500, 900, 1500], 250)
    save("howl", howl * np.sin(np.pi * tt) ** 0.6, peak=0.55, rev=(1.8, 0.35))
    d = 0.8
    n = int(d * SR)
    g = saw(75 * (1 + 0.1 * np.sin(np.linspace(0, 40, n))), d) * (0.6 + 0.4 * np.sin(np.linspace(0, 60, n)) ** 2)
    save("growl", formant(g, [300, 700], 150) * env(n, 0.05, 0.4), peak=0.55)
    # Ratte: Quieken; Spinne: Zischen; Troll: Brüllen
    d = 0.25
    n = int(d * SR)
    save("squeak", sine(2600 + 900 * np.sin(np.linspace(0, 9, n)), d) * env(n, 0.005, 0.08), peak=0.35)
    save("hiss", shaped(noise(0.6), 3000, 9000) * env(int(0.6 * SR), 0.05, 0.25), peak=0.4)
    d = 1.3
    n = int(d * SR)
    f = 55 * (1 + 0.3 * np.sin(np.pi * np.linspace(0, 1, n))) * (1 + 0.03 * np.sin(np.linspace(0, 70, n)))
    roar = formant(saw(f, d) + 0.4 * noise(d), [350, 750, 1800], 200)
    save("roar", roar * env(n, 0.08, 0.6), peak=0.7, rev=(0.9, 0.25))
    # Geist: hohles Flüstern
    d = 1.4
    n = int(d * SR)
    wv = shaped(noise(d), 600, 3500) * (0.5 + 0.5 * np.sin(np.linspace(0, 14, n)) ** 2) + 0.3 * sine(330 * np.linspace(1.1, 0.8, n), d)
    save("whisper", wv * np.sin(np.pi * np.linspace(0, 1, n)), peak=0.4, rev=(2.0, 0.5))
    # Knochen klappern
    x = np.zeros(int(0.8 * SR))
    for k in range(9):
        x += at(click(0.05, 1200, 6000, 0.008) * rng.uniform(0.4, 1.0), rng.uniform(0, 0.6), len(x))
    save("bones", x, peak=0.6)
    # Zauber: Kultisten-Kugel (schimmerndes Aufsteigen), Einschlag
    d = 0.6
    n = int(d * SR)
    sh = sum(sine(f * np.linspace(1, 1.8, n), d) * 0.3 for f in [500, 750, 1130]) * (0.5 + 0.5 * np.sin(np.linspace(0, 70, n)))
    save("magic", (sh + shaped(noise(d), 2000, 7000) * 0.3) * env(n, 0.05, 0.25), peak=0.45, rev=(1.2, 0.3))
    save("magic_hit", mix(thump(200, 0.3, 0.05), shaped(noise(0.4), 1000, 6000) * env(int(0.4 * SR), 0.001, 0.08) * 0.6), peak=0.5, rev=(0.8, 0.3))
    # Feuer: Feuerball (Fauchen), Explosion, Prasseln (Schleife)
    d = 0.9
    n = int(d * SR)
    roarf = shaped(noise(d), 150, 2000, tilt=-3) * env(n, 0.08, 0.4)
    save("fire_whoosh", roarf + whoosh(0.9, 300, 1200, 0.6), peak=0.6)
    d = 1.6
    n = int(d * SR)
    boom = mix(thump(45, 1.6, 0.35) * 1.2, shaped(noise(d), 40, 1800, tilt=-4) * env(n, 0.003, 0.35))
    save("explosion", boom, peak=0.8, rev=(1.4, 0.3))
    crack = np.zeros(int(6 * SR))
    for k in range(260):
        crack += at(click(0.02, 1500, 8000, 0.003) * rng.uniform(0.1, 1.0) ** 2, rng.uniform(0, 5.9), len(crack))
    bed = shaped(noise(6), 80, 900, tilt=-3) * 0.25
    save_loop("fire_loop", crack + bed, peak=0.4)
    # Rammbock: dröhnender Stoß + Holzsplittern; Bauwerk zerbricht
    d = 1.4
    n = int(d * SR)
    ram = mix(thump(55, 1.0, 0.18) * 1.3, shaped(noise(d), 200, 4000) * env(n, 0.001, 0.25))
    for k in range(14):
        ram += at(click(0.04, 800, 5000, 0.01) * rng.uniform(0.3, 1.0), 0.05 + rng.uniform(0, 0.5), n)
    save("ram", ram, peak=0.85, rev=(1.0, 0.25))
    brk = np.zeros(int(1.0 * SR))
    brk += at(thump(90, 0.5, 0.1), 0, len(brk))
    for k in range(18):
        brk += at(click(0.05, 500, 4500, 0.015) * rng.uniform(0.3, 1.0), rng.uniform(0, 0.6), len(brk))
    save("break", brk, peak=0.7, rev=(0.7, 0.2))
    # Bauen / Abreißen
    save("place", mix(thump(130, 0.25, 0.04), click(0.04, 600, 3000, 0.008) * 0.7), peak=0.55)
    save("demolish", mix(thump(100, 0.4, 0.08), shaped(noise(0.4), 300, 3000) * env(int(0.4 * SR), 0.002, 0.08) * 0.7), peak=0.55)
    # Einsammeln, Münzen, Stufe auf, Meldung
    d = 0.18
    n = int(d * SR)
    save("pickup", sine(np.linspace(600, 900, n), d) * env(n, 0.003, 0.05), peak=0.3)
    coin = np.zeros(int(0.6 * SR))
    for k, f in enumerate([2093, 2637, 3136]):
        coin += at(sum(sine(f * h, 0.5) * env(int(0.5 * SR), 0.001, 0.12) / h for h in (1, 2.76, 5.4)), k * 0.06, len(coin))
    save("coin", coin, peak=0.35)
    lv = np.zeros(int(1.6 * SR))
    for k, f in enumerate([293.7, 370.0, 440.0, 587.3]):   # D-Dur-Arpeggio auf der Laute
        lv += at(pluck(f, 1.2, bright=0.6), k * 0.11, len(lv))
    save("levelup", lv, peak=0.45, rev=(1.2, 0.25))
    ch = mix(at(pluck(587.3, 0.8, 0.5), 0, int(0.9 * SR)), at(pluck(880.0, 0.8, 0.5), 0.09, int(0.9 * SR)))
    save("notify", ch, peak=0.3, rev=(0.8, 0.2))
    save("ui_click", click(0.04, 1500, 6000, 0.006) + sine(1200, 0.04) * env(int(0.04 * SR), 0.0005, 0.01) * 0.3, peak=0.3)
    save("ui_open", mix(whoosh(0.18, 800, 2500, 0.5), thump(220, 0.12, 0.02) * 0.3), peak=0.3)
    save("ui_close", mix(whoosh(0.15, 2000, 700, 0.5), thump(180, 0.1, 0.02) * 0.3), peak=0.3)
    # Essen, Trinken
    cr = np.zeros(int(0.5 * SR))
    for k in range(3):
        cr += at(shaped(noise(0.08), 800, 6000) * env(int(0.08 * SR), 0.002, 0.02), k * 0.13 + rng.uniform(0, 0.03), len(cr))
    save("eat", cr, peak=0.45)
    gl = np.zeros(int(0.7 * SR))
    for k in range(2):
        d = 0.15
        n = int(d * SR)
        gl += at(sine(np.linspace(300, 700, n), d) * env(n, 0.01, 0.05), k * 0.25, len(gl))
    save("drink", gl, peak=0.4)
    # Glocke (Wachturm): unharmonische Teiltöne, langes Ausklingen
    d = 4.0
    n = int(d * SR)
    bell = sum(sine(392 * r, d) * env(n, 0.002, 2.5 / r ** 0.5) * a for r, a in
               [(0.5, 0.6), (1, 1), (1.19, 0.5), (1.5, 0.35), (2.0, 0.4), (2.67, 0.2), (3.01, 0.15)])
    save("bell", bell, peak=0.55, rev=(2.5, 0.3))
    # Kriegshorn (Welle beginnt): tiefer Ton mit Anschwellen
    d = 3.0
    n = int(d * SR)
    f = 98 * (1 + 0.01 * np.sin(np.linspace(0, 30, n)))
    f[:int(0.3 * SR)] *= np.linspace(0.92, 1, int(0.3 * SR))
    horn = formant(saw(f, d) + 0.5 * saw(f * 1.5, d), [400, 800, 1300], 200)
    hn = np.minimum(1, np.arange(n) / SR / 0.6) * np.minimum(1, (n - np.arange(n)) / SR / 0.8)
    save("horn", horn * hn, peak=0.6, rev=(2.0, 0.35))
    # Sieg: kurze Laute-Fanfare
    vic = np.zeros(int(2.4 * SR))
    for k, (f, tt) in enumerate([(293.7, 0), (370.0, 0.15), (440.0, 0.3), (587.3, 0.5), (440.0, 0.5), (293.7, 0.5)]):
        vic += at(pluck(f, 1.8, bright=0.55), tt, len(vic))
    save("victory", vic, peak=0.5, rev=(1.5, 0.3))
    # Geschütze
    save("cannon", mix(thump(50, 1.2, 0.25) * 1.3, shaped(noise(1.0), 60, 3000, tilt=-3) * env(int(1.0 * SR), 0.001, 0.15)), peak=0.85, rev=(1.6, 0.3))
    save("catapult", mix(thump(90, 0.5, 0.08), click(0.08, 300, 2000, 0.02), whoosh(0.5, 300, 900, 0.5)), peak=0.65)
    save("ballista", mix(pluck(70, 0.6, bright=0.8, decay=0.98), thump(120, 0.3, 0.05), whoosh(0.35, 1200, 3500, 0.4)), peak=0.6)
    # Wasser: Platschen, Fisch beißt
    d = 0.5
    n = int(d * SR)
    save("splash", shaped(noise(d), 400, 6000) * env(n, 0.003, 0.1) + sine(np.linspace(900, 300, n), d) * env(n, 0.003, 0.06) * 0.3, peak=0.45)
    d = 0.15
    n = int(d * SR)
    save("plop", sine(np.linspace(300, 900, n), d) * env(n, 0.002, 0.04), peak=0.4)
    # Pech: Blubbern (Schleife), Ausgießen mit Zischen, Brennen
    bub = np.zeros(int(5 * SR))
    for k in range(45):
        d = rng.uniform(0.04, 0.09)
        n = int(d * SR)
        f0 = rng.uniform(120, 260)
        b = sine(np.linspace(f0, f0 * 2.2, n), d) * env(n, 0.002, d / 3)
        bub += at(b * rng.uniform(0.3, 1.0), rng.uniform(0, 4.9), len(bub))
    save_loop("pitch_loop", bub + shaped(noise(5), 60, 300) * 0.1, peak=0.4)
    d = 1.5
    n = int(d * SR)
    pour = shaped(noise(d), 200, 1500) * np.sin(np.pi * np.linspace(0, 1, n)) * 0.6 + shaped(noise(d), 3000, 9000) * env(n, 0.3, 0.6) * 0.8
    save("pitch_pour", pour, peak=0.6)
    d = 0.7
    n = int(d * SR)
    save("ignite", mix(whoosh(0.5, 200, 1500, 0.8), shaped(noise(d), 100, 1500, tilt=-3) * env(n, 0.05, 0.25)), peak=0.55)
    # Umgebung: Tag (Vögel, Wind), Nacht (Grillen)
    dd = 16
    day = shaped(noise(dd), 100, 900, tilt=-3) * (0.6 + 0.4 * np.sin(np.linspace(0, 6, int(dd * SR)))) * 0.25
    for k in range(26):
        f0 = rng.uniform(2500, 4500)
        d = rng.uniform(0.06, 0.14)
        n = int(d * SR)
        chirp = sine(f0 * (1 + 0.25 * np.sin(np.linspace(0, rng.uniform(3, 9), n))), d) * env(n, 0.005, d / 3)
        st = rng.uniform(0, dd - 1)
        for r in range(rng.integers(1, 4)):
            day += at(chirp * rng.uniform(0.15, 0.4), st + r * d * 1.4, len(day))
    save_loop("amb_day", day, peak=0.35, xf=1.0)
    night = shaped(noise(dd), 80, 600, tilt=-3) * 0.12
    for k in range(70):
        d = 0.35
        n = int(d * SR)
        f0 = rng.uniform(4200, 5200)
        cr = sine(f0, d) * (np.sin(np.linspace(0, 2 * np.pi * 9, n)) > 0.3) * env(n, 0.01, 0.15)
        night += at(cr * rng.uniform(0.05, 0.2), rng.uniform(0, dd - 0.5), len(night))
    save_loop("amb_night", night, peak=0.3, xf=1.0)


# ------------------------------------------------------------------ Musik
MSR = 24000
D3 = 146.83


def note(semi, base=D3):
    return base * 2 ** (semi / 12)


DORIAN = [0, 2, 3, 5, 7, 9, 10]


def deg(d, base=D3):
    """Stufe im dorischen D (d kann > 6 oder < 0 sein)."""
    o, i = divmod(d, 7)
    return note(DORIAN[i] + 12 * o, base)


def recorder(freq, dur, sr=MSR):
    n = int(dur * sr)
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.2 * np.arange(n) / sr) * np.clip(np.arange(n) / sr / 0.4, 0, 1)
    tone = sine(freq * vib, dur, sr) + 0.18 * sine(2 * freq * vib, dur, sr) + 0.06 * sine(3 * freq * vib, dur, sr)
    breath = shaped(rng.standard_normal(n), freq * 0.8, freq * 3, sr) * 0.05
    e = np.minimum(1, np.arange(n) / sr / 0.08) * np.minimum(1, (n - np.arange(n)) / sr / 0.15)
    return (tone + breath) * e


def drone(freq, dur, sr=MSR):
    n = int(dur * sr)
    x = saw(freq, dur, sr) + saw(freq * 1.003, dur, sr) + 0.6 * saw(freq * 1.5, dur, sr)
    x = shaped(x, 40, 700, sr)
    return x * (0.85 + 0.15 * np.sin(np.linspace(0, 2 * np.pi * dur / 9, n)))


def frame_drum(dur=0.6, sr=MSR, accent=1.0):
    n = int(dur * sr)
    fr = 75 * (1 + 0.6 * np.exp(-np.arange(n) / sr / 0.03))
    body = sine(fr, dur, sr) * env(n, 0.002, 0.18, sr)
    skin = shaped(rng.standard_normal(n), 150, 1500, sr) * env(n, 0.001, 0.03, sr) * 0.3
    return (body + skin) * accent


def place(track, x, t, sr=MSR, vol=1.0):
    s = int(t * sr)
    e = min(len(track), s + len(x))
    if s < len(track):
        track[s:e] += x[:e - s] * vol


def compose(name, bpm, bars, chords, melody_rate, lute_vol, rec_vol, drone_vol, drum=None, seed=1, base_oct=0, swing=0.0):
    r = np.random.default_rng(seed)
    beat = 60.0 / bpm
    total = bars * 4 * beat
    tail = 3.0
    tr = np.zeros(int((total + tail) * MSR))
    # Bordun über das ganze Stück
    place(tr, drone(D3 / 2, total + tail, MSR), 0, vol=drone_vol)
    mel_deg = 4
    for b in range(bars):
        ch = chords[b % len(chords)]   # Grundstufe des Akkords
        t0 = b * 4 * beat
        # Laute: Zerlegter Akkord in Achteln (Grundton, Quinte, Terz, Oktave ...)
        pattern = [0, 4, 2, 7, 4, 2, 4, 7] if b % 2 == 0 else [0, 2, 4, 7, 9, 7, 4, 2]
        for k, p in enumerate(pattern):
            if r.random() < 0.12 and k % 2:
                continue   # gelegentlich Pause, wirkt menschlicher
            f = deg(ch + p, D3 * 2 ** base_oct)
            tt = t0 + k * beat / 2 + (swing * beat / 2 if k % 2 else 0) + r.normal(0, 0.008)
            place(tr, pluck(f, 1.6, MSR, bright=0.35 + 0.1 * r.random(), decay=0.997), max(0, tt), vol=lute_vol * (1.0 if k % 4 == 0 else 0.7))
        # Bass auf 1 und 3
        for k in (0, 2):
            place(tr, pluck(deg(ch - 7, D3 * 2 ** base_oct), 2.2, MSR, bright=0.2, decay=0.998), t0 + k * beat, vol=lute_vol * 0.8)
        # Flöte: sparsame Melodie, schrittweise im Modus, Ruhepausen
        if rec_vol > 0 and b % 8 not in (6, 7):
            k = 0
            while k < 4:
                ln = r.choice([1, 1, 2, 2, 3]) * melody_rate
                if r.random() < 0.25:
                    k += ln
                    continue
                mel_deg += int(r.choice([-2, -1, -1, 0, 1, 1, 2]))
                mel_deg = int(np.clip(mel_deg, 0, 9))
                if k == 0 and r.random() < 0.6:   # Taktbeginn: Akkordton
                    mel_deg = ch + int(r.choice([0, 2, 4])) + 7 if ch + 7 <= 11 else ch + 2
                dur = min(ln, 4 - k) * beat
                place(tr, recorder(deg(mel_deg, D3 * 2), dur * 0.95, MSR), t0 + k * beat, vol=rec_vol)
                k += ln
        if drum:
            for k, acc in drum:
                place(tr, frame_drum(0.6, MSR, acc), t0 + k * beat, vol=1.0)
    tr = reverb(tr, MSR, 2.2, 0.32)
    # Schleife: Nachhall vom Ende an den Anfang legen
    n = int(total * MSR)
    loop = tr[:n].copy()
    rest = tr[n:]
    loop[:len(rest)] += rest
    loop = norm(loop, 0.6)
    k = int(0.05 * MSR)
    loop[:k] *= np.linspace(0.6, 1, k)
    data = (np.clip(loop, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(MSR)
        w.writeframes(data.tobytes())
    print("  ", name, round(total, 1), "s")


def music():
    print("Musik:")
    # Tag: ruhig, Laute + Flöte, Dm C Dm Am / F C G Dm (in Stufen des dorischen D)
    compose("music_day", 72, 32, [0, -1, 0, 4, 2, -1, 3, 0], 1, 0.35, 0.22, 0.10, seed=3, swing=0.1)
    # Nacht: langsamer, ohne Flöte am Anfang, dunkler
    compose("music_night", 56, 20, [0, 2, -1, 0, 3, 2, 4, 0], 2, 0.30, 0.12, 0.14, seed=11)
    # Welle: Rahmentrommel, etwas schneller, aber gedämpft
    compose("music_battle", 92, 24, [0, 0, -1, -2, 0, 0, 3, 4], 1, 0.30, 0.15, 0.16,
            drum=[(0, 1.0), (1.5, 0.5), (2, 0.8), (3, 0.5), (3.5, 0.4)], seed=21)
    # Boss: schneller, harte Trommel, dunkle Akkorde
    compose("music_boss", 112, 24, [0, -2, -1, -2, 0, 3, -1, -2], 1, 0.34, 0.10, 0.24,
            drum=[(0, 1.0), (0.5, 0.6), (1, 0.9), (1.5, 0.5), (2, 1.0), (2.5, 0.6), (3, 0.9), (3.25, 0.5), (3.5, 0.7)], seed=33, base_oct=-1)


def lage():
    """Musik je Lage (Dorf, Wald, Boss), Mühlrad und rollende Stämme."""
    compose("music_village", 80, 32, [0, 3, 2, -1, 0, 4, 3, 0], 1, 0.32, 0.16, 0.05, drum=[(0, 0.22), (2, 0.14), (3, 0.1)], seed=57, swing=0.16)
    compose("music_forest", 50, 20, [0, 4, 2, 0, -1, 2, 3, 0], 2, 0.2, 0.15, 0.13, seed=71)
    compose("music_boss", 108, 24, [0, -2, -1, -2, 0, 3, -1, -2], 1, 0.34, 0.10, 0.24,
            drum=[(0, 1.0), (0.5, 0.6), (1, 0.9), (1.5, 0.5), (2, 1.0), (2.5, 0.6), (3, 0.9), (3.25, 0.5), (3.5, 0.7)], seed=33, base_oct=-1)
    d = 9.0   # Mühlrad: Wasser rauscht, alle 0,75 s platscht eine Schaufel, das Holz ächzt tief
    n = int(d * SR)
    x = shaped(noise(d), 150, 1800, tilt=-3) * 0.35
    for k in range(12):
        s = shaped(noise(0.6), 200, 2200, tilt=-3) * env(int(0.6 * SR), 0.05, 0.16)
        x += at(s * rng.uniform(0.7, 1.0), k * 0.75, n)
        if k % 4 == 1:
            f = 92 + 9 * np.sin(np.linspace(0, 3, int(0.7 * SR)))
            x += at(shaped(saw(f, 0.7), 80, 500) * np.sin(np.pi * np.linspace(0, 1, int(0.7 * SR))) * 0.12, k * 0.75, n)
    save_loop("mill_loop", x, peak=0.4, xf=0.75)
    d = 3.4   # Stämme: tiefes Rollen mit dumpfen Schlägen
    n = int(d * SR)
    x = shaped(noise(d), 35, 220, tilt=-3) * np.interp(np.arange(n) / SR, [0, 0.5, 2.0, d], [0.2, 1, 0.8, 0]) * 1.2
    for k in range(20):
        tt = 0.05 + 3.1 * (k / 20) + rng.uniform(0, 0.08)
        x += at(mix(thump(rng.uniform(65, 120), 0.3, 0.08), shaped(noise(0.3), 200, 1200) * env(int(0.3 * SR), 0.002, 0.03) * 0.5) * rng.uniform(0.4, 1.0), tt, n)
    save("logs", x, peak=0.8)


def totem():
    """Stimme des Totems: tiefes, warmes Summen wie ein alter Baum, dazu Holzklänge. Freundlich, kein Gebrüll."""
    def summ(noten, d):   # noten: [(Zeit 0..1, Hz)]
        n = int(d * SR); k = np.linspace(0, 1, n); f = np.exp(np.interp(k, [a for a, _ in noten], [np.log(b) for _, b in noten]))
        f = np.convolve(np.pad(f, 1500, mode="edge"), np.ones(3001) / 3001, "valid")[:n] * (1 + .006 * np.sin(2 * np.pi * 4.6 * k * d) * np.clip(k * 4, 0, 1))
        y = sum(a * sine(f * h, d) for h, a in ((1, 1.0), (2, .42), (3, .2), (4, .07), (5, .04))) + .35 * sine(f * 1.4983, d) + .22 * sine(f * 1.003, d) + .22 * sine(f * .5, d)
        hauch = shaped(noise(d), 250, 1100) * .06
        return (y + hauch) * np.sin(np.pi * np.clip(k * 1.0, 0, 1)) ** .7
    holz = lambda f, d=.9: (sine(f, d) + .35 * sine(f * 3.93, d) * env(int(d * SR), .001, .05)) * env(int(d * SR), .003, .22)   # Klangstab
    save("totem_hum", summ([(0, 98), (.35, 110), (.7, 98), (1, 92.5)], 2.4), peak=0.5, rev=(1.8, 0.35))
    g = summ([(0, 98), (.4, 123.5), (1, 146.8)], 2.8); L = len(g) / SR
    g = g * .8 + sum(at(holz(f) * .5, .25 + .26 * i, len(g)) for i, f in enumerate((293.7, 370, 440, 587.3)))
    save("totem_gift", g, peak=0.55, rev=(2.0, 0.35))
    save("totem_sad", summ([(0, 123.5), (.3, 110), (.65, 92.5), (1, 61.7)], 3.4), peak=0.6, rev=(2.2, 0.4))


if __name__ == "__main__" or True:
    import sys
    if "totem" in sys.argv:   # nur die Totemstimme
        totem()
    elif "lage" in sys.argv:   # nur Musik je Lage, Mühlrad, Stämme (danach zu OGG wandeln)
        lage()
    else:   # Achtung: Schritte, Hacken, Graben, amb_day und viele Stimmen sind inzwischen Aufnahmen und würden überschrieben
        sfx()
        music()
        totem()
    print("FERTIG")
