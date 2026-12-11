#!/usr/bin/env python3
"""Готовит внешние CC0-текстуры (wwwriks/wrad-textures) для PSX-стиля: уменьшение до 128 px,
приглушение цвета, постеризация. Исходники берутся из локального клона репозитория.
Запуск: python3 tools/prep_external_textures.py <путь к клону wrad-textures>
"""
import os, sys
import numpy as np
from PIL import Image, ImageEnhance

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "external", "textures", "wrad")
os.makedirs(OUT, exist_ok=True)

# имя в игре -> (файл, размер, обрезка (x0,y0,x1,y1) в долях или None, насыщенность, яркость)
JOBS = {
    "ext_wall_plaster": ("seamless/public_sector_wall2.png", 128, None, 0.5, 0.85),
    "ext_wall_plaster2": ("seamless/public_sector_wall1.png", 128, None, 0.5, 0.85),
    "ext_concrete": ("seamless/concrete1.png", 128, None, 0.5, 0.8),
    "ext_concrete_form": ("seamless/concrete3.png", 128, None, 0.5, 0.75),
    "ext_ceiling": ("seamless/concrete5.png", 128, None, 0.4, 0.7),
    "ext_floor_lino": ("seamless/public_sector_floor1.png", 128, None, 0.7, 0.8),
    "ext_floor_terrazzo": ("seamless/public_sector_floor2.png", 128, None, 0.5, 0.65),
    "ext_metal_plate": ("seamless/metal1.png", 128, None, 0.4, 0.75),
    "ext_metal": ("seamless/metal2.png", 128, None, 0.4, 0.8),
    "ext_rust": ("seamless/rust1.png", 128, None, 0.7, 0.8),
    "ext_rust_orange": ("seamless/rust2.png", 128, None, 0.6, 0.7),
    "ext_planks": ("seamless/planks2.png", 128, None, 0.5, 0.75),
    "ext_vent": ("seamless/vent.png", 128, None, 0.5, 0.8),
    "ext_door": ("photo/door3.png", 128, (0.0, 0.0, 1.0, 0.5), 0.5, 0.8),
    "ext_tech_meter": ("photo/tech17.png", 128, (0.0, 0.0, 1.0, 1.0), 0.6, 0.85),
    "ext_tech_scope": ("photo/tech18.png", 128, (0.0, 0.0, 1.0, 1.0), 0.6, 0.85),
    "ext_switch": ("photo/switch.png", 64, None, 0.5, 0.8),
}

for name, (f, size, crop, sat, bri) in JOBS.items():
    im = Image.open(os.path.join(SRC, f)).convert("RGB")
    if crop:
        w, h = im.size
        im = im.crop((int(crop[0] * w), int(crop[1] * h), int(crop[2] * w), int(crop[3] * h)))
    im = im.resize((size, size), Image.LANCZOS)
    im = ImageEnhance.Color(im).enhance(sat)
    im = ImageEnhance.Brightness(im).enhance(bri)
    a = np.asarray(im).astype(float)
    a = (a // 8) * 8  # 5-bit цвет в духе PS1
    Image.fromarray(a.astype("uint8"), "RGB").save(os.path.join(OUT, name + ".png"), optimize=True)
    print(name)
