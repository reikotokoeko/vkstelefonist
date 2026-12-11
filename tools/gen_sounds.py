#!/usr/bin/env python3
"""Генератор звуков для «Последней линии» (всё синтезируется, внешних файлов нет).
Запуск: python3 tools/gen_sounds.py  (пишет WAV в assets/audio)
"""
import os
import wave
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
os.makedirs(OUT, exist_ok=True)
SR = 22050
rng = np.random.default_rng(1313)


def save(name, data, gain=0.9):
    d = np.asarray(data, dtype=float)
    peak = np.max(np.abs(d)) or 1.0
    d = d / peak * gain
    pcm = (d * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def t_axis(sec):
    return np.arange(int(SR * sec)) / SR


def lowpass(x, k):
    out = np.copy(x)
    for _ in range(k):
        out = (out + np.roll(out, 1)) * 0.5
    return out


def env(n, a=0.01, r=0.1):
    e = np.ones(n)
    na, nr = int(SR * a), int(SR * r)
    if na > 0:
        e[:na] = np.linspace(0, 1, na)
    if nr > 0:
        e[-nr:] = np.linspace(1, 0, nr)
    return e


def loopable(x, fade=0.25):
    n = int(SR * fade)
    head, tail = x[:n].copy(), x[-n:].copy()
    w = np.linspace(0, 1, n)
    x = x[:-n].copy()
    x[:n] = head * w + tail * (1 - w)
    return x


def hum_vent():
    t = t_axis(6.0)
    n = lowpass(rng.normal(0, 1, len(t)), 40) * 6
    tone = 0.5 * np.sin(2 * np.pi * 50 * t) + 0.25 * np.sin(2 * np.pi * 100 * t) + 0.12 * np.sin(2 * np.pi * 150 * t)
    sw = 0.7 + 0.3 * np.sin(2 * np.pi * (1 / 6.0) * t)
    return loopable((n * 0.9 + tone) * sw)


def buzz():
    t = t_axis(2.0)
    x = sum(np.sin(2 * np.pi * 100 * k * t) / k for k in range(1, 9))
    x += rng.normal(0, 0.15, len(t))
    return x * (0.85 + 0.15 * np.sin(2 * np.pi * 7 * t))


def relay_click():
    t = t_axis(0.06)
    x = rng.normal(0, 1, len(t)) * np.exp(-t * 90)
    x += np.sin(2 * np.pi * 1800 * t) * np.exp(-t * 140) * 0.6
    return x


def plug_in():
    t = t_axis(0.22)
    x = np.sin(2 * np.pi * 120 * t) * np.exp(-t * 28)
    x += rng.normal(0, 1, len(t)) * np.exp(-t * 60) * 0.5
    x += np.sin(2 * np.pi * 2300 * t) * np.exp(-t * 55) * 0.25
    return x


def plug_out():
    t = t_axis(0.16)
    x = rng.normal(0, 1, len(t)) * np.exp(-t * 40) * 0.6
    x += np.sin(2 * np.pi * 900 * t) * np.exp(-t * 70) * 0.3
    return x


def lamp_call():
    # зуммер входящего вызова на коммутаторе
    t = t_axis(0.9)
    gate = ((t % 0.3) < 0.14).astype(float)
    x = (np.sin(2 * np.pi * 440 * t) + 0.4 * np.sin(2 * np.pi * 880 * t)) * gate
    return lowpass(x, 1)


def phone_ring():
    t = t_axis(2.0)
    gate = (((t % 1.0) < 0.4) & ((t % 0.08) < 0.04)).astype(float)
    x = np.sin(2 * np.pi * 1200 * t) * gate + 0.4 * np.sin(2 * np.pi * 800 * t) * gate
    return x


def static():
    t = t_axis(1.6)
    n = rng.normal(0, 1, len(t))
    crack = (rng.random(len(t)) < 0.002) * rng.normal(0, 6, len(t))
    x = n * (0.4 + 0.6 * np.abs(np.sin(2 * np.pi * 3.1 * t))) + crack
    return lowpass(x, 1)


def whisper():
    t = t_axis(2.4)
    n = rng.normal(0, 1, len(t))
    bp = n - lowpass(n, 6)
    mod = np.abs(np.sin(2 * np.pi * 2.2 * t) * np.sin(2 * np.pi * 0.7 * t + 1))
    return bp * mod


def knock():
    out = np.zeros(int(SR * 1.6))
    for start in (0.1, 0.55, 1.0):
        t = t_axis(0.18)
        k = np.sin(2 * np.pi * 95 * t) * np.exp(-t * 26) + rng.normal(0, 1, len(t)) * np.exp(-t * 70) * 0.5
        i = int(SR * start)
        out[i:i + len(k)] += k
    return out


def thud_far():
    t = t_axis(1.4)
    x = np.sin(2 * np.pi * 55 * t) * np.exp(-t * 4) + lowpass(rng.normal(0, 1, len(t)), 12) * np.exp(-t * 6)
    return x


def door_creak():
    t = t_axis(1.8)
    f = 180 + 120 * np.sin(2 * np.pi * 0.9 * t) + 60 * np.sin(2 * np.pi * 3.7 * t)
    phase = 2 * np.pi * np.cumsum(f) / SR
    x = np.sign(np.sin(phase)) * 0.4 + np.sin(phase * 2) * 0.2
    x += rng.normal(0, 0.15, len(t))
    return lowpass(x, 2) * env(len(t), 0.1, 0.4)


def ui_click():
    t = t_axis(0.05)
    return np.sin(2 * np.pi * 1200 * t) * np.exp(-t * 90)


def page():
    t = t_axis(0.35)
    n = rng.normal(0, 1, len(t))
    return (n - lowpass(n, 3)) * np.exp(-((t - 0.12) ** 2) / 0.003)


def error_buzz():
    t = t_axis(0.35)
    return np.sign(np.sin(2 * np.pi * 120 * t)) * 0.5 * env(len(t), 0.01, 0.1)


def blip(name, f0, wob, dur=0.07, bright=1.0):
    t = t_axis(dur)
    f = f0 * (1 + wob * np.sin(2 * np.pi * 18 * t))
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(ph) + 0.5 * np.sin(2 * ph) * bright + 0.25 * np.sin(3 * ph) * bright
    x = lowpass(x, 1) * env(len(t), 0.006, 0.03)
    save(name, x, 0.55)


def jingle_title():
    t = t_axis(5.0)
    x = np.sin(2 * np.pi * 55 * t) * 0.7 + np.sin(2 * np.pi * 82.4 * t) * 0.4
    x += np.sin(2 * np.pi * 58 * t) * 0.5
    x *= 0.6 + 0.4 * np.sin(2 * np.pi * 0.2 * t)
    return loopable(x + lowpass(rng.normal(0, 1, len(t)), 30) * 2.0, 0.5)



# ---------- дополнительные звуки исследовательской части (python3 tools/gen_sounds.py --extra) ----------

def step():
    t = t_axis(0.16)
    n = lowpass(rng.normal(0, 1, len(t)), 4)
    return (np.sin(2 * np.pi * 70 * t) * 0.8 + n * 0.6) * np.exp(-t * 28)


def door_open():
    t = t_axis(0.7)
    latch = np.sin(2 * np.pi * 900 * t) * np.exp(-t * 60) * 0.5
    f = 150 + 60 * np.sin(2 * np.pi * 1.3 * t)
    ph = 2 * np.pi * np.cumsum(f) / SR
    creak = (np.sign(np.sin(ph)) * 0.25 + rng.normal(0, 0.08, len(t))) * env(len(t), 0.1, 0.3)
    return lowpass(latch + creak, 2)


def door_locked():
    out = np.zeros(int(SR * 0.5))
    for st in (0.0, 0.15, 0.3):
        t = t_axis(0.09)
        k = (np.sin(2 * np.pi * 420 * t) + rng.normal(0, 0.6, len(t))) * np.exp(-t * 45)
        i = int(SR * st)
        out[i:i + len(k)] += k
    return out


def pipe_tick():
    t = t_axis(0.5)
    x = np.sin(2 * np.pi * 640 * t) * np.exp(-t * 14) + 0.5 * np.sin(2 * np.pi * 1210 * t) * np.exp(-t * 20)
    return x


def steps_far():
    out = np.zeros(int(SR * 3.0))
    for st in (0.1, 0.65, 1.2, 1.75, 2.3):
        t = t_axis(0.2)
        k = lowpass(rng.normal(0, 1, len(t)), 12) * np.exp(-t * 20) + np.sin(2 * np.pi * 60 * t) * np.exp(-t * 18)
        i = int(SR * st)
        out[i:i + len(k)] += k
    return out


def repair_ok():
    t = t_axis(0.5)
    a = np.sin(2 * np.pi * 660 * t) * (t < 0.2)
    b = np.sin(2 * np.pi * 880 * t) * (t >= 0.2)
    return (a + b) * env(len(t), 0.01, 0.2)


def rustle():
    t = t_axis(0.8)
    n = rng.normal(0, 1, len(t))
    return (n - lowpass(n, 5)) * np.sin(np.pi * t / 0.8) ** 2


def key_jingle():
    out = np.zeros(int(SR * 0.6))
    for st, f in ((0.0, 2100), (0.08, 2600), (0.17, 1900)):
        t = t_axis(0.25)
        k = np.sin(2 * np.pi * f * t) * np.exp(-t * 22)
        i = int(SR * st)
        out[i:i + len(k)] += k
    return out


def radio_burst():
    t = t_axis(1.2)
    n = rng.normal(0, 1, len(t))
    x = (n - lowpass(n, 2)) * (0.4 + 0.6 * (np.sin(2 * np.pi * 7 * t) > 0))
    return x * np.exp(-t * 1.5)


def vent_stop():
    t = t_axis(2.0)
    n = lowpass(rng.normal(0, 1, len(t)), 30) * 4
    return n * np.exp(-t * 1.2) + np.sin(2 * np.pi * 50 * t * (1 - 0.3 * t / 2)) * 0.2 * np.exp(-t * 1.2)


def gen_extra():
    save("step", step(), 0.5)
    save("door_open", door_open(), 0.6)
    save("door_locked", door_locked(), 0.6)
    save("pipe_tick", pipe_tick(), 0.4)
    save("steps_far", steps_far(), 0.5)
    save("repair_ok", repair_ok(), 0.4)
    save("rustle", rustle(), 0.4)
    save("key_jingle", key_jingle(), 0.4)
    save("radio_burst", radio_burst(), 0.4)
    save("vent_stop", vent_stop(), 0.5)


if __name__ == "__main__":
    import sys
    if "--extra" in sys.argv:
        gen_extra()
        print("extra audio ->", os.path.abspath(OUT))
        sys.exit(0)
    save("hum_vent", hum_vent(), 0.5)
    save("buzz", buzz(), 0.25)
    save("relay_click", relay_click(), 0.7)
    save("plug_in", plug_in(), 0.8)
    save("plug_out", plug_out(), 0.6)
    save("lamp_call", lamp_call(), 0.5)
    save("phone_ring", phone_ring(), 0.5)
    save("static", static(), 0.5)
    save("whisper", whisper(), 0.5)
    save("knock", knock(), 0.9)
    save("thud_far", thud_far(), 0.8)
    save("door_creak", door_creak(), 0.6)
    save("ui_click", ui_click(), 0.4)
    save("page", page(), 0.5)
    save("error_buzz", error_buzz(), 0.4)
    save("drone_title", jingle_title(), 0.6)
    blip("voice_selezn", 110, 0.05, 0.08, 0.7)
    blip("voice_pogodin", 140, 0.02, 0.07, 1.0)
    blip("voice_unknown", 95, 0.18, 0.09, 1.4)
    blip("voice_player", 175, 0.04, 0.07, 0.9)
    blip("voice_caller", 150, 0.06, 0.07, 0.8)
    blip("voice_soldier", 128, 0.08, 0.07, 0.8)
    print("audio ->", os.path.abspath(OUT))
