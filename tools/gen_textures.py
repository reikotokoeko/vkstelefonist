#!/usr/bin/env python3
"""Генератор PSX-текстур для «Последней линии».
Запуск: python3 tools/gen_textures.py  (пишет PNG в assets/textures)
Все текстуры маленькие (64-128 px), с шумом и грязью, как на PS1.
"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(1313)


def noise(h, w, scale=1.0):
    return rng.normal(0.0, scale, (h, w))


def blur(a, k=1):
    out = a.copy()
    for _ in range(k):
        out = (out + np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) / 5.0
    return out


def blotches(h, w, strength=1.0, passes=3):
    return blur(noise(h, w, strength), passes) * 3.0


def to_img(rgb, name, levels=24):
    a = np.clip(rgb, 0, 255)
    step = 256 // levels
    a = (a // step) * step  # постеризация, как 15-bit цвет
    Image.fromarray(a.astype(np.uint8), "RGB").save(os.path.join(OUT, name + ".png"))


def base(h, w, color):
    return np.ones((h, w, 3)) * np.array(color, dtype=float)


def tex_concrete():
    h = w = 128
    a = base(h, w, (92, 94, 90))
    a += noise(h, w, 7)[..., None]
    a += blotches(h, w, 6)[..., None]
    # стыки плит
    a[0:2, :, :] -= 28
    a[:, 0:2, :] -= 28
    a[h // 2:h // 2 + 1, :, :] -= 18
    # подтёки
    for _ in range(5):
        x = rng.integers(0, w)
        l = rng.integers(20, 90)
        a[0:l, x:x + 2, :] -= rng.integers(10, 25)
    to_img(a, "concrete")


def tex_wall_paint():
    h = w = 128
    a = base(h, w, (88, 108, 92))  # казённая серо-зелёная краска
    a += noise(h, w, 5)[..., None]
    a += blotches(h, w, 5)[..., None]
    # линия бордюра
    a[h // 3:h // 3 + 3, :, :] = (205, 200, 180)
    # верх выбелен
    a[:h // 3, :, :] = a[:h // 3, :, :] * 0.35 + np.array((190, 185, 165)) * 0.65
    # облупившаяся краска
    for _ in range(40):
        x, y = rng.integers(0, w), rng.integers(h // 3 + 4, h)
        a[y:y + rng.integers(1, 4), x:x + rng.integers(2, 7), :] = (120, 118, 108)
    to_img(a, "wall_paint")


def tex_floor():
    h = w = 64
    a = base(h, w, (56, 48, 40))
    for y in range(h):
        for x in range(w):
            if ((x // 16) + (y // 16)) % 2 == 0:
                a[y, x] += (14, 12, 10)
    a += noise(h, w, 6)[..., None]
    a += blotches(h, w, 6)[..., None]
    a[:, ::16, :] -= 18
    a[::16, :, :] -= 18
    to_img(a, "floor")


def tex_ceiling():
    h = w = 64
    a = base(h, w, (150, 146, 130))
    a += noise(h, w, 6)[..., None]
    a += blotches(h, w, 7)[..., None] * 1.5
    a[:, ::32, :] -= 30
    a[::32, :, :] -= 30
    to_img(a, "ceiling")


def tex_door():
    h = w = 64
    a = base(h, w, (70, 78, 66))
    a += noise(h, w, 5)[..., None]
    a += blotches(h, w, 6)[..., None]
    # заклёпки
    for y in range(4, h, 14):
        for x in (4, w - 5):
            a[y:y + 2, x:x + 2, :] = (30, 34, 30)
    # ржавчина снизу
    for y in range(h - 18, h):
        k = (y - (h - 18)) / 18.0
        a[y, :, :] += np.array((50, 14, -10)) * k * (0.5 + rng.random((w, 1)))
    a[h // 2:h // 2 + 2, :, :] -= 25
    to_img(a, "door")


def tex_wood():
    h = w = 64
    a = base(h, w, (96, 66, 40))
    grain = np.sin(np.arange(h)[:, None] * 0.9 + blur(noise(h, w, 1.0), 2) * 6)
    a += (grain * 9)[..., None]
    a += noise(h, w, 5)[..., None]
    a += blotches(h, w, 5)[..., None]
    to_img(a, "wood")


def tex_metal():
    h = w = 64
    a = base(h, w, (96, 100, 98))
    a += noise(h, w, 6)[..., None]
    a += blotches(h, w, 4)[..., None]
    a[::8, :, :] -= 12
    to_img(a, "metal")


def tex_board_panel():
    h = w = 128
    a = base(h, w, (30, 34, 30))
    a += noise(h, w, 4)[..., None]
    a += blotches(h, w, 3)[..., None]
    a[:3, :, :] += 25
    a[:, :3, :] += 25
    to_img(a, "board_panel")


def tex_bakelite():
    h = w = 32
    a = base(h, w, (34, 32, 28))
    a += noise(h, w, 5)[..., None]
    a += blotches(h, w, 3)[..., None]
    to_img(a, "bakelite")


def tex_olive():
    h = w = 32
    a = base(h, w, (72, 80, 56))
    a += noise(h, w, 5)[..., None]
    a += blotches(h, w, 4)[..., None]
    to_img(a, "olive")


def tex_lamp():
    h = w = 16
    a = base(h, w, (255, 250, 220))
    a += noise(h, w, 4)[..., None]
    to_img(a, "lamp")


def tex_paper():
    h = w = 128
    a = base(h, w, (214, 204, 170))
    a += noise(h, w, 4)[..., None]
    a += blotches(h, w, 5)[..., None]
    for y in range(14, h, 12):
        a[y:y + 1, :, :] = (150, 160, 190)
    a[:, 10:11, :] = (190, 110, 110)
    to_img(a, "paper")


def tex_cable():
    h = w = 16
    a = base(h, w, (18, 18, 16))
    a += noise(h, w, 3)[..., None]
    to_img(a, "cable")


def tex_brass():
    h = w = 16
    a = base(h, w, (170, 140, 60))
    a += noise(h, w, 8)[..., None]
    to_img(a, "brass")


def tex_blood_rust():
    h = w = 64
    a = base(h, w, (96, 40, 28))
    a += noise(h, w, 8)[..., None]
    a += blotches(h, w, 8)[..., None]
    to_img(a, "rust")


def tex_map():
    # старая карта на стене
    h = w = 64
    a = base(h, w, (176, 168, 130))
    a += noise(h, w, 5)[..., None]
    for _ in range(14):
        x, y = rng.integers(2, w - 2), rng.integers(2, h - 2)
        l = rng.integers(8, 30)
        if rng.random() < 0.5:
            a[y, x:x + l, :] = (90, 80, 60)
        else:
            a[y:y + l, x, :] = (90, 80, 60)
    a[:2, :, :] = a[-2:, :, :] = a[:, :2, :] = a[:, -2:, :] = (60, 50, 40)
    to_img(a, "map")


if __name__ == "__main__":
    for f in [tex_concrete, tex_wall_paint, tex_floor, tex_ceiling, tex_door, tex_wood, tex_metal,
              tex_board_panel, tex_bakelite, tex_olive, tex_lamp, tex_paper, tex_cable, tex_brass,
              tex_blood_rust, tex_map]:
        f()
    print("textures ->", os.path.abspath(OUT))
