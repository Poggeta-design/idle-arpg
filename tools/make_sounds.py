"""Synthesizes the game's sound effects into assets/sfx as .wav files.
Everything is generated from sine waves and noise, so there are no licences
to worry about. Tweak the recipes below and re-run: python tools/make_sounds.py
"""
import os, wave
import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")
rng = np.random.default_rng(7)


def t(sec):
    return np.arange(int(RATE * sec)) / RATE


def env(n, attack=0.005, decay=0.2):
    x = np.arange(n) / RATE
    a = np.clip(x / max(attack, 1e-4), 0, 1)
    return a * np.exp(-x / decay)


def tone(freq, sec, decay=0.3, attack=0.004, partials=((1, 1.0),)):
    x = t(sec)
    s = sum(amp * np.sin(2 * np.pi * freq * mult * x + rng.random() * 6) for mult, amp in partials)
    return s * env(len(x), attack, decay)


def noise(sec, decay=0.05, lowpass=0.2):
    n = rng.standard_normal(int(RATE * sec))
    out = np.zeros_like(n)
    acc = 0.0
    for i, v in enumerate(n):
        acc += lowpass * (v - acc)
        out[i] = acc
    return out * env(len(n), 0.001, decay)


def mix(*parts, at=None):
    at = at or [0.0] * len(parts)
    length = max(int(a * RATE) + len(p) for p, a in zip(parts, at))
    out = np.zeros(length)
    for p, a in zip(parts, at):
        s = int(a * RATE)
        out[s:s + len(p)] += p
    return out


def save(name, s, gain=0.8):
    s = s / (np.max(np.abs(s)) + 1e-9) * gain
    fade = min(len(s), int(0.01 * RATE))
    s[-fade:] *= np.linspace(1, 0, fade)
    data = (s * 32767).astype(np.int16)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())


BELL = ((1, 1.0), (2.76, 0.4), (5.4, 0.2), (8.9, 0.08))
GONG = ((1, 1.0), (1.48, 0.6), (2.03, 0.45), (2.74, 0.3), (3.5, 0.2), (4.6, 0.1))

# UI click: a short dry tick.
save("click", mix(noise(0.04, 0.008, 0.5), tone(1800, 0.04, 0.01)), 0.5)
# Equip: a heavy metal clunk.
save("equip", mix(noise(0.25, 0.04, 0.08), tone(110, 0.3, 0.08, partials=((1, 1), (2.3, 0.5), (3.9, 0.3))), tone(620, 0.3, 0.06, partials=((1, 0.5), (1.7, 0.3)))), 0.8)
# Unequip / discard: a lighter scrape.
save("discard", mix(noise(0.18, 0.06, 0.25), tone(300, 0.15, 0.04)), 0.5)
# Loot chimes by rarity.
save("loot_magic", mix(tone(880, 0.6, 0.25, partials=BELL)), 0.45)
save("loot_rare", mix(tone(784, 0.9, 0.35, partials=BELL), tone(1175, 0.9, 0.35, partials=BELL), at=[0.0, 0.09]), 0.6)
save("loot_gem", mix(*[tone(f, 1.0, 0.4, partials=BELL) for f in (1318, 1568, 1976, 2637)], at=[0, 0.06, 0.12, 0.18]), 0.55)
# Upgrade: a rising three-note figure.
save("upgrade", mix(*[tone(f, 0.7, 0.3, partials=BELL) for f in (659, 880, 1319)], at=[0, 0.1, 0.2]), 0.7)
# Level up: a deep gong with a bright bell on top.
save("levelup", mix(tone(98, 3.0, 1.2, 0.01, GONG), tone(392, 2.0, 0.8, partials=BELL), tone(784, 1.5, 0.6, partials=BELL), at=[0, 0.05, 0.25]), 0.9)
# Passive allocated: a soft magical pluck. Refund: the same, lower.
save("passive", mix(tone(523, 0.6, 0.18, partials=BELL), tone(1046, 0.5, 0.12)), 0.5)
save("refund", mix(tone(330, 0.5, 0.15, partials=BELL)), 0.4)
# Boss awakens: a low drum hit with a drone.
save("boss", mix(noise(0.6, 0.15, 0.03), tone(55, 2.0, 0.9, 0.02, GONG)), 0.9)
# Zone cleared: a warm major chord.
save("clear", mix(*[tone(f, 1.8, 0.8, partials=BELL) for f in (262, 330, 392, 523)], at=[0, 0.08, 0.16, 0.24]), 0.7)
# Death: a falling low tone.
x = t(1.6)
fall = np.sin(2 * np.pi * np.cumsum(np.linspace(140, 50, len(x))) / RATE) * env(len(x), 0.01, 0.7)
save("death", mix(fall, noise(1.0, 0.3, 0.02)), 0.8)
print("done")
