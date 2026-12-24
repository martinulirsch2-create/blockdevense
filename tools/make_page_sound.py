"""Rascheln beim Umblättern (assets/sounds/page_turn.wav): gefiltertes Rauschen in zwei Wellen, selbst erzeugt.
python -I tools/make_page_sound.py assets/sounds/page_turn.wav"""
import sys, wave, numpy as np
sr = 44100; n = int(sr * .62); t = np.arange(n) / sr; r = np.random.default_rng(7)
f = np.fft.rfftfreq(n, 1 / sr)
def band(lo, hi): return np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * np.exp(-((np.log2(np.maximum(f, 1)) - np.log2((lo * hi) ** .5)) / (np.log2(hi / lo) / 2)) ** 2), n)
grain = 1 + 1.4 * np.maximum(0, np.interp(t, np.linspace(0, .62, 60), r.standard_normal(60)))   # Papier knistert ungleichmäßig
env = np.exp(-((t - .16) / .085) ** 2) + .75 * np.exp(-((t - .4) / .055) ** 2) + .5 * np.exp(-((t - .47) / .012) ** 2)
s = (band(1500, 5200) + .7 * band(5000, 12000) + .5 * band(350, 1100) * (t > .36)) * grain * env
s *= np.minimum(1, t / .01) * np.minimum(1, (.62 - t) / .05); s = s / np.abs(s).max() * .5
with wave.open(sys.argv[1], "wb") as w: w.setparams((1, 2, sr, n, "NONE", "")); w.writeframes((s * 32767).astype("<i2").tobytes())
