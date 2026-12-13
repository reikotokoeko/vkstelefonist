#!/usr/bin/env python3
"""Генератор текстур персонажей (лица, форма, погоны) — процедурный, без внешних лицензий.

Стиль — Fears to Fathom: «фотографичные» смазанные лица на низкополигональных головах.
Лица рисуются с нуля (numpy + PIL), не копируют реальных людей.

Раскладка головы (цилиндрическая): u = 0.5 + азимут (перед = 0.5). Лицо (азимут ±70°) занимает
u 0.25..0.75, остальное — затылок и бока. v = 0.5 - φ/π (φ: широта головы, 0 — линия глаз).
Размер 256x160.
"""
import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "chars")
os.makedirs(OUT, exist_ok=True)

W, H = 256, 160
K = 3  # суперсэмплинг

# id: параметры внешности
SPECS = {
    "selezn": dict(age=45, skin=(214, 176, 150), hair=(52, 38, 28), hair_style="short", eyes=(92, 66, 40),
                   stubble=0.35, bags=0.8, brow=0.8, mustache=0, glasses=False, jaw=0.9, pale=0.0,
                   uniform="field", ucol=(88, 98, 72), stripes=1, stars=4, wrinkles=0.7),
    "holodenov": dict(age=28, skin=(226, 190, 166), hair=(112, 88, 54), hair_style="short", eyes=(96, 128, 150),
                      stubble=0.0, bags=0.25, brow=0.5, mustache=0, glasses=False, jaw=0.6, pale=0.05,
                      uniform="field", ucol=(82, 96, 80), stripes=1, stars=3, wrinkles=0.1),
    "kolenchenko": dict(age=53, skin=(205, 160, 136), hair=(110, 108, 106), hair_style="short", eyes=(72, 84, 92),
                        stubble=0.2, bags=0.7, brow=1.0, mustache=0.7, glasses=False, jaw=1.0, pale=0.0,
                        uniform="shirt", ucol=(112, 116, 90), stripes=2, stars=1, wrinkles=0.9),
    "pogodin": dict(age=47, skin=(222, 184, 160), hair=(30, 28, 28), hair_style="slick", eyes=(70, 76, 80),
                    stubble=0.15, bags=0.5, brow=0.7, mustache=0.9, glasses=True, jaw=0.7, pale=0.05,
                    uniform="shirt", ucol=(104, 110, 88), stripes=2, stars=1, wrinkles=0.5),
    "shalaev": dict(age=60, skin=(208, 176, 156), hair=(176, 174, 170), hair_style="thin", eyes=(96, 104, 108),
                    stubble=0.0, bags=1.0, brow=0.6, mustache=0, glasses=False, jaw=0.5, pale=0.12,
                    uniform="coat", ucol=(58, 72, 60), stripes=2, stars=2, wrinkles=1.0),
    "ponomarev": dict(age=63, skin=(200, 156, 132), hair=(206, 204, 200), hair_style="short", eyes=(88, 108, 120),
                      stubble=0.0, bags=0.8, brow=0.9, mustache=0, glasses=False, jaw=1.0, pale=0.0,
                      uniform="coat", ucol=(50, 66, 54), stripes=2, stars=3, wrinkles=1.0),
    "malyuk": dict(age=20, skin=(228, 214, 204), hair=(120, 100, 72), hair_style="crop", eyes=(70, 70, 70),
                   stubble=0.0, bags=1.0, brow=0.4, mustache=0, glasses=False, jaw=0.4, pale=0.35,
                   uniform="private", ucol=(98, 104, 84), stripes=0, stars=0, wrinkles=0.0),
    "sergeev": dict(age=31, skin=(214, 178, 152), hair=(82, 60, 40), hair_style="short", eyes=(100, 80, 50),
                    stubble=0.25, bags=0.5, brow=0.7, mustache=0, glasses=False, jaw=0.8, pale=0.0,
                    uniform="field", ucol=(92, 104, 78), stripes=1, stars=2, wrinkles=0.3),
    "polyakov": dict(age=35, skin=(222, 180, 156), hair=(150, 124, 80), hair_style="short", eyes=(110, 130, 120),
                     stubble=0.55, bags=1.0, brow=0.5, mustache=0, glasses=False, jaw=0.4, pale=0.0,
                     uniform="field", ucol=(86, 96, 74), stripes=1, stars=2, wrinkles=0.4),
    "vlasov": dict(age=38, skin=(206, 166, 140), hair=(20, 20, 20), hair_style="crop", eyes=(60, 52, 44),
                   stubble=0.7, bags=0.6, brow=1.0, mustache=0, glasses=False, jaw=1.0, pale=0.0,
                   uniform="field", ucol=(76, 86, 64), stripes=1, stars=4, wrinkles=0.5, scar=True),
}


def rng_for(name):
    return np.random.default_rng(abs(hash(name)) % (2 ** 32) if False else sum(ord(c) * (i + 3) for i, c in enumerate(name)))


def clamp(a):
    return np.clip(a, 0, 255)


def blur(img, r):
    return img.filter(ImageFilter.GaussianBlur(r))


def paint(base, mask, color, alpha=1.0, soft=0.0):
    """Нанести цвет через маску (L), с размытием."""
    if soft > 0:
        mask = blur(mask, soft)
    m = np.asarray(mask, dtype=np.float32)[..., None] / 255.0 * alpha
    col = np.array(color, dtype=np.float32)[None, None, :]
    return base * (1 - m) + col * m


def layer():
    return Image.new("L", (W * K, H * K), 0)


def s(v):
    return int(v * K)


def make_face(name, sp):
    rg = rng_for(name)
    age = sp["age"] / 60.0
    skin = np.array(sp["skin"], dtype=np.float32)
    # цвет пятнами: лицо, румянец
    base = np.zeros((H * K, W * K, 3), dtype=np.float32)
    base[:] = skin
    yy, xx = np.mgrid[0:H * K, 0:W * K].astype(np.float32)
    xs = xx / K
    ys = yy / K
    fx = (xs - 128) / 64.0  # -1..1 в зоне лица
    # затенение к бокам и под подбородком
    side = np.clip(np.abs(fx), 0, 1.4) ** 2.0
    shade = 1.0 - 0.42 * side
    shade *= 1.0 - 0.22 * np.clip((ys - 70) / 70.0, 0, 1)
    base *= shade[..., None]
    # верхний свет на лбу, тень под бровями и под нижней губой
    base *= (1.0 + 0.08 * np.exp(-((ys - 52) / 14.0) ** 2))[..., None]
    pale = sp["pale"]
    base = base * (1 - pale * 0.3) + np.array([225, 225, 232], dtype=np.float32) * pale * 0.3
    img = base

    def L(draw_fn):
        im = layer()
        d = ImageDraw.Draw(im)
        draw_fn(d)
        return im

    ex = 20  # половина расстояния между центрами глаз (пикс. текстуры)
    ey = 73
    # --- глазницы (тени) ---
    for sx in (-1, 1):
        cx = 128 + sx * ex
        m = L(lambda d, cx=cx: d.ellipse([s(cx - 14), s(ey - 8), s(cx + 14), s(ey + 8)], fill=170))
        img = paint(img, m, (96, 60, 56), 0.34 + 0.2 * sp["bags"] * 0.3, soft=s(5))
    # мешки/круги под глазами
    for sx in (-1, 1):
        cx = 128 + sx * ex
        m = L(lambda d, cx=cx: d.ellipse([s(cx - 11), s(ey + 3), s(cx + 11), s(ey + 11)], fill=255))
        img = paint(img, m, (110, 82, 98), 0.22 * sp["bags"] + 0.25 * sp["pale"] * 2, soft=s(3))
    # --- склеры, радужка, зрачок ---
    for sx in (-1, 1):
        cx = 128 + sx * ex
        m = L(lambda d, cx=cx: d.ellipse([s(cx - 8.5), s(ey - 3.2), s(cx + 8.5), s(ey + 3.6)], fill=255))
        img = paint(img, m, (196, 188, 178), 1.0, soft=s(0.5))
        m = L(lambda d, cx=cx: d.ellipse([s(cx - 3.6), s(ey - 3.4), s(cx + 3.6), s(ey + 3.8)], fill=255))
        img = paint(img, m, sp["eyes"], 1.0, soft=s(0.5))
        m = L(lambda d, cx=cx: d.ellipse([s(cx - 1.6), s(ey - 1.6), s(cx + 1.6), s(ey + 1.8)], fill=255))
        img = paint(img, m, (14, 12, 12), 1.0, soft=s(0.3))
        m = L(lambda d, cx=cx: d.ellipse([s(cx - 0.4), s(ey - 2.3), s(cx + 1.2), s(ey - 1.0)], fill=255))
        img = paint(img, m, (240, 240, 235), 0.85, soft=s(0.2))
        # верхнее веко — тёмная линия + складка
        m = L(lambda d, cx=cx: d.arc([s(cx - 9), s(ey - 5.5), s(cx + 9), s(ey + 4.5)], 200, 340, fill=255, width=s(1.5)))
        img = paint(img, m, (46, 28, 26), 0.9, soft=s(0.4))
        m = L(lambda d, cx=cx: d.arc([s(cx - 10), s(ey - 9), s(cx + 10), s(ey + 2)], 205, 335, fill=255, width=s(1.2)))
        img = paint(img, m, (120, 80, 70), 0.45, soft=s(1.2))
        # нижнее веко
        m = L(lambda d, cx=cx: d.arc([s(cx - 8.5), s(ey - 3), s(cx + 8.5), s(ey + 4.2)], 30, 150, fill=255, width=s(1.0)))
        img = paint(img, m, (120, 80, 76), 0.55, soft=s(0.6))
    # --- брови ---
    hair = np.array(sp["hair"], dtype=np.float32)
    bro_col = np.clip(hair * 0.85 + 10, 0, 255)
    bt = 2.2 + 3.0 * sp["brow"]
    for sx in (-1, 1):
        cx = 128 + sx * ex
        def brow(d, cx=cx, sx=sx):
            pts = []
            for i in range(11):
                t = i / 10.0
                px = cx - sx * 11 + sx * 22 * t
                py = ey - 11.5 - 3.0 * np.sin(t * np.pi) + (2.0 * t if sx == 1 else 2.0 * (1 - t)) * 0.5 + 1.0
                pts.append((s(px), s(py)))
            d.line(pts, fill=255, width=s(bt))
        m = L(brow)
        img = paint(img, m, bro_col, 0.92, soft=s(0.8))
    # --- нос ---
    m = L(lambda d: d.polygon([(s(125), s(ey - 2)), (s(131), s(ey - 2)), (s(135), s(94)), (s(121), s(94))], fill=255))
    img = paint(img, m, (255, 232, 214), 0.10, soft=s(3))
    for sx in (-1, 1):
        m = L(lambda d, sx=sx: d.polygon([(s(128 + sx * 3), s(ey)), (s(128 + sx * 5.5), s(ey)), (s(128 + sx * 8.5), s(94)), (s(128 + sx * 5), s(95))], fill=255))
        img = paint(img, m, (96, 60, 52), 0.28, soft=s(2.4))
    m = L(lambda d: d.ellipse([s(120), s(91), s(136), s(100)], fill=255))
    img = paint(img, m, (92, 56, 50), 0.36, soft=s(2.0))
    for sx in (-1, 1):
        m = L(lambda d, sx=sx: d.ellipse([s(128 + sx * 3.6 - 1.7), s(92), s(128 + sx * 3.6 + 1.7), s(95.2)], fill=255))
        img = paint(img, m, (42, 22, 20), 0.85, soft=s(0.5))
    # --- щёки, тени ---
    for sx in (-1, 1):
        m = L(lambda d, sx=sx: d.ellipse([s(128 + sx * 36 - 13), s(88), s(128 + sx * 36 + 13), s(112)], fill=255))
        img = paint(img, m, (190, 96, 90), 0.12 + 0.08 * (1 - sp["pale"]), soft=s(6))
    # носогубные складки
    for sx in (-1, 1):
        m = L(lambda d, sx=sx: d.line([(s(128 + sx * 12), s(94)), (s(128 + sx * 17), s(104)), (s(128 + sx * 18), s(112))], fill=255, width=s(1.6)))
        img = paint(img, m, (110, 70, 62), 0.30 + 0.32 * sp["wrinkles"], soft=s(1.8))
    # --- рот ---
    my = 108
    mw = 12
    m = L(lambda d: d.polygon([(s(128 - mw), s(my)), (s(128), s(my - 1.4)), (s(128 + mw), s(my)), (s(128), s(my + 1.2))], fill=255))
    img = paint(img, m, (60, 30, 30), 0.85, soft=s(0.5))
    m = L(lambda d: d.ellipse([s(128 - mw + 1), s(my - 4), s(128 + mw - 1), s(my + 0.2)], fill=255))
    img = paint(img, m, (176, 100, 96), 0.55, soft=s(1.4))
    m = L(lambda d: d.ellipse([s(128 - mw + 3), s(my + 0.2), s(128 + mw - 3), s(my + 4.8)], fill=255))
    img = paint(img, m, (170, 98, 96), 0.48, soft=s(1.6))
    m = L(lambda d: d.ellipse([s(128 - 9), s(my + 5.5), s(128 + 9), s(my + 9.5)], fill=255))
    img = paint(img, m, (110, 70, 64), 0.20, soft=s(2.5))
    # подбородок: затемнение под нижней границей
    m = L(lambda d: d.rectangle([0, s(130), s(W), s(H)], fill=255))
    img = paint(img, m, (60, 44, 40), 0.55, soft=s(6))
    # скулы / виски
    m = L(lambda d: d.rectangle([s(0), s(60), s(128 - 62), s(110)], fill=255))
    img = paint(img, m, (80, 60, 50), 0.28, soft=s(5))
    m = L(lambda d: d.rectangle([s(128 + 62), s(60), s(W), s(110)], fill=255))
    img = paint(img, m, (80, 60, 50), 0.28, soft=s(5))
    # --- морщины ---
    wr = sp["wrinkles"]
    if wr > 0.05:
        for k in range(3):
            yv = 49 + k * 4.2
            m = L(lambda d, yv=yv: d.arc([s(128 - 34), s(yv - 3), s(128 + 34), s(yv + 3)], 200, 340, fill=255, width=s(1.1)))
            img = paint(img, m, (110, 76, 66), 0.35 * wr, soft=s(1.0))
        for sx in (-1, 1):
            for k in range(2):
                m = L(lambda d, sx=sx, k=k: d.line([(s(128 + sx * 30), s(ey - 1 + k * 3)), (s(128 + sx * 36), s(ey + 2 + k * 4))], fill=255, width=s(1.0)))
                img = paint(img, m, (110, 76, 66), 0.35 * wr, soft=s(0.8))
        m = L(lambda d: d.line([(s(124), s(55)), (s(127), s(60)), (s(129), s(60)), (s(132), s(55))], fill=255, width=s(1.1)))
        img = paint(img, m, (100, 70, 60), 0.3 * wr, soft=s(1.0))
    # --- усы, щетина ---
    if sp["mustache"] > 0:
        mm = sp["mustache"]
        mcol = np.clip(hair * 0.9 + 14, 0, 255)
        def must(d):
            d.polygon([(s(128 - 16), s(my - 2.5)), (s(128 - 8), s(my - 7.5)), (s(128), s(my - 5)), (s(128 + 8), s(my - 7.5)), (s(128 + 16), s(my - 2.5)),
                       (s(128 + 12), s(my + 1.2)), (s(128), s(my - 2.4)), (s(128 - 12), s(my + 1.2))], fill=255)
        m = L(must)
        img = paint(img, m, mcol, 0.85 * mm, soft=s(0.9))
    if sp["stubble"] > 0:
        stub = np.zeros((H * K, W * K), dtype=np.float32)
        mask = np.zeros((H * K, W * K), dtype=np.float32)
        # зона щетины: нижняя часть лица
        jaw = (ys > 94) & (ys < 134) & (np.abs(fx) < 0.78 + 0.0 * ys)
        jaw &= ~((ys < 100) & (np.abs(xs - 128) < 14))
        mask[jaw] = 1.0
        noise = rg.random((H * K, W * K)).astype(np.float32)
        stub = (noise > 0.55).astype(np.float32) * mask
        stub_im = Image.fromarray((stub * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))
        img = paint(img, stub_im, (46, 38, 36), 0.55 * sp["stubble"] + 0.2 * sp["stubble"], soft=0)
        halo = Image.fromarray((mask * 255).astype(np.uint8))
        img = paint(img, halo, (88, 76, 80), 0.22 * sp["stubble"], soft=s(4))
    # шрам
    if sp.get("scar"):
        m = L(lambda d: d.line([(s(128 + 26), s(80)), (s(128 + 30), s(92)), (s(128 + 28), s(104))], fill=255, width=s(1.4)))
        img = paint(img, m, (170, 110, 104), 0.7, soft=s(0.5))
    # --- волосы ---
    hstyle = sp["hair_style"]
    dxs = np.abs(xs - 128)
    base_hl = {"short": 46, "slick": 42, "thin": 34, "crop": 49}[hstyle]
    side_y = {"short": 84, "slick": 86, "thin": 70, "crop": 74}[hstyle]
    t = np.clip(dxs / 66.0, 0, 1)
    hl = base_hl + (t ** 2.4) * (side_y - base_hl)
    if hstyle == "thin":
        hl = base_hl + (t ** 4.0) * (side_y - base_hl) + 20 * (1 - t) ** 2   # залысины
    hair_mask = (ys < hl) & (dxs < 66)
    nape = 96 + np.clip(dxs - 66, 0, 70) * 0.55
    hair_mask |= (dxs >= 66) & (ys < nape)
    hair_img = Image.fromarray((hair_mask * 255).astype(np.uint8))
    hair_img = blur(hair_img, s(0.9))
    # текстура волос — штрихи
    hn = rg.random((H * K, W * K)).astype(np.float32)
    streak = np.asarray(Image.fromarray((hn * 255).astype(np.uint8)).resize((W * K // 6, H * K)).resize((W * K, H * K), Image.BILINEAR), dtype=np.float32) / 255.0
    hcol = np.stack([hair[0] * (0.7 + 0.6 * streak), hair[1] * (0.7 + 0.6 * streak), hair[2] * (0.7 + 0.6 * streak)], axis=-1)
    hm = np.asarray(hair_img, dtype=np.float32)[..., None] / 255.0
    if hstyle == "thin":
        thin = (np.asarray(Image.fromarray((hn * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)), dtype=np.float32) / 255.0)
        # центральная область — просвечивает кожа
        centre = np.clip(1.6 * (1 - (fx / 0.9) ** 2 - ((ys - 20) / 50.0) ** 2), 0, 1).astype(np.float32)
        hm = hm * (1 - 0.6 * centre[..., None] * (0.6 + 0.4 * thin[..., None] * 2))
    img = img * (1 - hm) + hcol * hm
    # тень от волос на лбу
    shadow = blur(hair_img, s(3))
    shadow_a = np.asarray(shadow, dtype=np.float32)[..., None] / 255.0
    img = img * (1 - 0.18 * shadow_a * (1 - hm))
    # очки
    if sp["glasses"]:
        def frames(d):
            for sx in (-1, 1):
                cx = 128 + sx * ex
                d.rounded_rectangle([s(cx - 13), s(ey - 8), s(cx + 13), s(ey + 8)], radius=s(3), outline=255, width=s(1.3))
            d.line([(s(128 - ex + 13), s(ey - 3)), (s(128 + ex - 13), s(ey - 3))], fill=255, width=s(1.3))
            d.line([(s(128 - ex - 13), s(ey - 3)), (s(128 - 62), s(ey - 5))], fill=255, width=s(1.2))
            d.line([(s(128 + ex + 13), s(ey - 3)), (s(128 + 62), s(ey - 5))], fill=255, width=s(1.2))
        m = L(frames)
        img = paint(img, m, (34, 30, 28), 0.9, soft=s(0.4))
        def glare(d):
            for sx in (-1, 1):
                cx = 128 + sx * ex
                d.rounded_rectangle([s(cx - 12), s(ey - 7), s(cx + 12), s(ey + 7)], radius=s(3), fill=255)
        m = L(glare)
        img = paint(img, m, (200, 210, 220), 0.12, soft=s(0.8))
    # шея внизу
    neck = layer()
    ImageDraw.Draw(neck).rectangle([0, s(140), s(W), s(H)], fill=255)
    img = paint(img, neck, tuple(int(c * 0.55) for c in sp["skin"]), 0.9, soft=s(3))

    # шум кожи
    noise = rg.normal(0, 7, (H * K, W * K, 1)).astype(np.float32)
    img = img + noise
    img = img * 0.9 + 6
    out = Image.fromarray(clamp(img).astype(np.uint8)).resize((W, H), Image.LANCZOS)
    # лёгкая «плёночная» грязь
    out = out.filter(ImageFilter.GaussianBlur(0.35))
    out.save(os.path.join(OUT, f"face_{name}.png"))


def stripe_noise(w, h, base, rg, amt=8):
    a = np.zeros((h, w, 3), dtype=np.float32)
    a[:] = base
    a += rg.normal(0, amt, (h, w, 1))
    # переплетение ткани
    yy, xx = np.mgrid[0:h, 0:w]
    a *= (1.0 + 0.035 * (((xx + yy) % 2) * 2 - 1))[..., None]
    return a


def make_body(name, sp):
    rg = rng_for(name + "b")
    col = np.array(sp["ucol"], dtype=np.float32)
    S = 128
    a = stripe_noise(S, S, col, rg, 6)
    img = Image.fromarray(clamp(a).astype(np.uint8))
    d = ImageDraw.Draw(img)
    dark = tuple(int(c * 0.6) for c in col)
    light = tuple(min(255, int(c * 1.25)) for c in col)
    cx = 64
    kind = sp["uniform"]
    # боковые затемнения (объём)
    sh = Image.new("L", (S, S), 0)
    sd = ImageDraw.Draw(sh)
    sd.rectangle([0, 0, 24, S], fill=90)
    sd.rectangle([S - 24, 0, S, S], fill=90)
    sd.rectangle([40, 0, 88, S], fill=0)
    sh = sh.filter(ImageFilter.GaussianBlur(8))
    arr = np.asarray(img, dtype=np.float32) * (1 - np.asarray(sh, dtype=np.float32)[..., None] / 255.0 * 0.5)
    img = Image.fromarray(clamp(arr).astype(np.uint8))
    d = ImageDraw.Draw(img)
    # складки
    for i in range(7):
        x0 = cx - 30 + rg.integers(0, 60)
        d.line([(x0, 36 + rg.integers(0, 10)), (x0 + rg.integers(-4, 5), 80 + rg.integers(0, 14))], fill=dark, width=1)
    # планка/борт
    if kind == "shirt":
        shirt_col = tuple(int(c * 1.05) for c in col)
        # воротник и галстук
        d.polygon([(cx - 7, 0), (cx + 7, 0), (cx + 2, 12), (cx - 2, 12)], fill=(190, 186, 170))
        d.polygon([(cx - 2, 10), (cx + 2, 10), (cx + 3, 56), (cx, 60), (cx - 3, 56)], fill=(24, 40, 34))
        d.polygon([(cx - 12, 0), (cx - 4, 0), (cx - 1, 9), (cx - 6, 12)], fill=light)
        d.polygon([(cx + 12, 0), (cx + 4, 0), (cx + 1, 9), (cx + 6, 12)], fill=light)
        d.line([(cx - 5, 18), (cx - 5, S)], fill=dark, width=1)
        d.line([(cx + 5, 18), (cx + 5, S)], fill=dark, width=1)
    elif kind == "coat":
        d.rectangle([cx - 11, 0, cx + 11, S], fill=tuple(int(c * 0.8) for c in col))
        for y in range(10, 110, 14):
            d.ellipse([cx - 11, y, cx - 6, y + 5], fill=(200, 170, 70))
            d.ellipse([cx + 6, y, cx + 11, y + 5], fill=(200, 170, 70))
        d.polygon([(cx - 14, 0), (cx - 3, 0), (cx - 3, 22), (cx - 12, 24)], fill=(32, 46, 38))
        d.polygon([(cx + 14, 0), (cx + 3, 0), (cx + 3, 22), (cx + 12, 24)], fill=(32, 46, 38))
        d.polygon([(cx - 3, 0), (cx + 3, 0), (cx + 3, 6), (cx - 3, 6)], fill=(214, 206, 190))
        # колодки наград
        cols = [(200, 40, 30), (230, 190, 40), (40, 90, 160), (30, 120, 60), (200, 40, 30), (230, 190, 40)]
        for i, c in enumerate(cols):
            d.rectangle([cx + 14 + (i % 3) * 5, 24 + (i // 3) * 4, cx + 18 + (i % 3) * 5, 27 + (i // 3) * 4], fill=c)
    else:
        d.polygon([(cx - 8, 0), (cx + 8, 0), (cx + 3, 14), (cx - 3, 14)], fill=(120, 124, 104) if kind == "field" else (150, 150, 130))
        d.line([(cx, 14), (cx, S)], fill=dark, width=2)
        for y in range(20, 100, 15):
            d.ellipse([cx - 2, y, cx + 2, y + 4], fill=(150, 140, 90) if kind == "private" else (190, 170, 90))
        if kind == "field":
            for sx in (-1, 1):
                d.polygon([(cx + sx * 24 - 9, 26), (cx + sx * 24 + 9, 26), (cx + sx * 24 + 9, 52), (cx + sx * 24, 56), (cx + sx * 24 - 9, 52)], outline=dark, fill=tuple(int(c * 0.92) for c in col))
                d.line([(cx + sx * 24 - 9, 32), (cx + sx * 24 + 9, 32)], fill=dark, width=1)
        if kind == "private":
            d.rectangle([cx - 30, 92, cx - 14, 110], outline=dark)
    # воротник сзади и пояс
    d.rectangle([0, S - 20, S, S - 8], fill=(36, 30, 26))
    d.rectangle([cx - 5, S - 20, cx + 5, S - 8], fill=(190, 170, 90))
    d.rectangle([cx - 3, S - 18, cx + 3, S - 10], fill=(60, 54, 40))
    d.rectangle([0, S - 8, S, S], fill=tuple(int(c * 0.7) for c in col))
    img.save(os.path.join(OUT, f"body_{name}.png"))
    # рукав
    a = stripe_noise(64, 64, col, rg, 5)
    im2 = Image.fromarray(clamp(a).astype(np.uint8))
    d2 = ImageDraw.Draw(im2)
    for i in range(5):
        x0 = rg.integers(4, 60)
        d2.line([(x0, 20), (x0 + rg.integers(-3, 4), 50)], fill=dark, width=1)
    d2.rectangle([0, 52, 64, 64], fill=tuple(int(c * 0.78) for c in col))
    d2.line([(0, 52), (64, 52)], fill=dark, width=1)
    im2.save(os.path.join(OUT, f"sleeve_{name}.png"))
    # брюки
    pc = np.array([c * 0.78 for c in sp["ucol"]], dtype=np.float32)
    if kind == "coat":
        pc = pc * 0.8
    a = stripe_noise(64, 64, pc, rg, 5)
    im3 = Image.fromarray(clamp(a).astype(np.uint8))
    d3 = ImageDraw.Draw(im3)
    d3.line([(32, 0), (32, 64)], fill=tuple(int(c * 0.6) for c in pc), width=1)
    for i in range(6):
        y0 = rg.integers(6, 58)
        d3.line([(0, y0), (64, y0 + rg.integers(-3, 4))], fill=tuple(int(c * 0.8) for c in pc), width=1)
    im3.save(os.path.join(OUT, f"pants_{name}.png"))
    # погон
    pg = Image.new("RGB", (16, 32), tuple(int(c * 0.85) for c in col) if sp["stripes"] == 0 else (62, 72, 56))
    dp = ImageDraw.Draw(pg)
    dp.rectangle([0, 0, 15, 31], outline=(30, 34, 28))
    for i in range(sp["stripes"]):
        dp.rectangle([6 + i * 4 - (sp["stripes"] - 1) * 2, 0, 8 + i * 4 - (sp["stripes"] - 1) * 2, 31], fill=(190, 40, 34))
    st = sp["stars"]
    for i in range(st):
        y = 7 + i * 5 if st <= 4 else 5 + i * 4
        dp.rectangle([7, y, 8, y + 1], fill=(235, 210, 90))
        dp.point([(6, y), (9, y + 1)], fill=(235, 210, 90))
    pg.save(os.path.join(OUT, f"pogon_{name}.png"))


def make_generic():
    rg = np.random.default_rng(5)
    # ткань (нейтральная, тонируется)
    a = stripe_noise(32, 32, np.array([200, 200, 200], dtype=np.float32), rg, 8)
    Image.fromarray(clamp(a).astype(np.uint8)).save(os.path.join(OUT, "cloth.png"))
    a = np.zeros((16, 16, 3), dtype=np.float32)
    a[:] = (40, 36, 34)
    a += rg.normal(0, 5, (16, 16, 1))
    a[2:4, :, :] += 30
    Image.fromarray(clamp(a).astype(np.uint8)).save(os.path.join(OUT, "leather.png"))
    a = np.zeros((16, 16, 3), dtype=np.float32)
    a[:] = (250, 250, 250)
    a += rg.normal(0, 4, (16, 16, 1))
    Image.fromarray(clamp(a).astype(np.uint8)).save(os.path.join(OUT, "hand.png"))


if __name__ == "__main__":
    only = sys.argv[1:]
    make_generic()
    for k, v in SPECS.items():
        if only and k not in only:
            continue
        make_face(k, v)
        make_body(k, v)
    print("ok", len(SPECS))
