#!/usr/bin/env python3
"""Генератор слоистых фонов (пиксель-арт) для Construct.

Для каждой темы создаёт в assets/backgrounds/layers/<theme>/:
  base.png        — бесшовный вертикальный градиент (тайлится/растягивается);
  far_layer.png   — дальний силуэт с бесшовным повтором по горизонтали (альфа);
  props_sheet.png — 6 крупных пропов на прозрачном фоне (сетка 6x1);
  preview.png     — картинка-превью для окна выбора фона.

Запуск: python3 tools/generate_layer_backgrounds.py
"""
from __future__ import annotations

import math
import os
import random
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "backgrounds", "layers")
UP = 4  # масштаб пикселей для far/props
BASE_UP = 8


# ---------------------------------------------------------------------------
# Утилиты
# ---------------------------------------------------------------------------

def hexc(value: str, alpha: int = 255):
    value = value.lstrip("#")
    return (int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16), alpha)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def build_palette(stops, steps=14):
    """Строит палитру из градиентных остановок [(0.0, color), ..., (1.0, color)]."""
    colors = []
    for i in range(steps):
        t = i / (steps - 1)
        for s in range(len(stops) - 1):
            p0, c0 = stops[s]
            p1, c1 = stops[s + 1]
            if p0 <= t <= p1:
                local = 0.0 if p1 == p0 else (t - p0) / (p1 - p0)
                colors.append(lerp(hexc(c0), hexc(c1), local))
                break
    return colors


def make_base(stops, width=32, height=112):
    """Вертикальный градиент с лёгким упорядоченным дизерингом, однородный по X."""
    palette = build_palette(stops, 16)
    small = Image.new("RGBA", (width, height))
    px = small.load()
    bayer = ((0, 2), (3, 1))
    max_index = len(palette) - 1
    for y in range(height):
        t = y / max(height - 1, 1)
        f = t * max_index
        lo = int(math.floor(f))
        frac = f - lo
        for x in range(width):
            threshold = (bayer[y % 2][x % 2] + 0.5) / 4.0
            idx = min(max_index, lo + (1 if frac > threshold else 0))
            px[x, y] = palette[idx]
    return small.resize((width * BASE_UP, height * BASE_UP), Image.NEAREST)


def finish_outline(img: Image.Image, outline_color, thickness: int = 2) -> Image.Image:
    """Добавляет чёткий пиксельный контур вокруг непрозрачных пикселей."""
    alpha = img.getchannel("A")
    solid = alpha.point(lambda a: 255 if a >= 160 else 0)
    size = thickness * 2 + 1
    dilated = solid.filter(ImageFilter.MaxFilter(size))
    outline_mask = Image.composite(dilated, Image.new("L", img.size, 0), Image.eval(solid, lambda a: 255 - a))
    # сглаживаем только ступеньки контура без изменения пиксельной сетки
    step = max(1, img.width // 24)
    if step > 1:
        outline_mask = outline_mask.filter(ImageFilter.MaxFilter(step if step % 2 == 1 else step + 1))
    outline = Image.new("RGBA", img.size, outline_color)
    outline.putalpha(outline_mask.point(lambda a: int(a * 0.96)))
    return Image.alpha_composite(outline, img)


def new_cell(size=96):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def wrap_draw(draw, width, fn):
    """Рисует фигуру трижды, чтобы она бесшовно замыкалась по краям."""
    for offset in (-width, 0, width):
        fn(offset)


def ell(d, cx, cy, rx, ry, fill, draw_obj=None):
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=fill)


def poly(d, pts, fill):
    d.polygon(pts, fill=fill)


def rect(d, x0, y0, x1, y1, fill):
    d.rectangle([x0, y0, x1, y1], fill=fill)


def star_points(cx, cy, outer, inner, points=4, rotation=-math.pi / 2):
    pts = []
    for i in range(points * 2):
        radius = outer if i % 2 == 0 else inner
        angle = rotation + i * math.pi / points
        pts.append((cx + math.cos(angle) * radius, cy + math.sin(angle) * radius))
    return pts


# ---------------------------------------------------------------------------
# База
# ---------------------------------------------------------------------------

BASES = {
    "forest": ("#1f6e56", "#124a3c", "#072a23"),
    "snow": ("#9ad4ee", "#4f90bc", "#163a5c"),
    "castle": ("#4a3a70", "#2b2148", "#120c26"),
    "night": ("#273a82", "#141d55", "#070a24"),
    "meadow": ("#a4e4ea", "#4fb3c8", "#236b8e"),
    "desert": ("#f0c682", "#cf9149", "#6e3f1d"),
}


# ---------------------------------------------------------------------------
# Дальние слои (логическое полотно 320×112), бесшовный повтор по X
# ---------------------------------------------------------------------------

FAR_W, FAR_H = 320, 112


def far_canvas():
    img = Image.new("RGBA", (FAR_W, FAR_H), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def far_forest():
    back, db = far_canvas()
    front, df = far_canvas()
    rnd = random.Random(11)
    # Задний ярус: светлые стволы и кроны.
    back_color = hexc("#25705b")
    back_dark = hexc("#1b5a4a")
    for i in range(8):
        cx = int((i + 0.5) * FAR_W / 8 + rnd.randint(-8, 8))
        trunk_w = rnd.randint(5, 8)
        top = rnd.randint(26, 46)
        def draw_trunk(off, cx=cx, trunk_w=trunk_w, top=top):
            rect(db, cx + off - trunk_w // 2, top, cx + off + trunk_w // 2, FAR_H, back_dark)
        wrap_draw(db, FAR_W, draw_trunk)
        for k in range(3):
            ex = cx + rnd.randint(-18, 18)
            ey = top - k * 7 + rnd.randint(-4, 4)
            rx = rnd.randint(18, 26)
            ry = rnd.randint(10, 14)
            def draw_crown(off, ex=ex, ey=ey, rx=rx, ry=ry):
                ell(db, ex + off, ey, rx, ry, back_color)
            wrap_draw(db, FAR_W, draw_crown)
    # Передний ярус: тёмные стволы и густые кроны, уходящие за верх.
    front_color = hexc("#0e3f33")
    front_dark = hexc("#06251e")
    for i in range(6):
        cx = int((i + 0.15) * FAR_W / 6 + rnd.randint(-10, 10))
        trunk_w = rnd.randint(10, 16)
        top = rnd.randint(44, 62)
        def draw_trunk(off, cx=cx, trunk_w=trunk_w, top=top):
            rect(df, cx + off - trunk_w // 2, top, cx + off + trunk_w // 2, FAR_H, front_dark)
            rect(df, cx + off - trunk_w // 2, top, cx + off - trunk_w // 2 + 2, FAR_H, front_color)
            # корни
            poly(df, [(cx + off - trunk_w // 2 - 5, FAR_H), (cx + off - trunk_w // 2, FAR_H - 10),
                      (cx + off - trunk_w // 2, FAR_H)], front_dark)
            poly(df, [(cx + off + trunk_w // 2 + 5, FAR_H), (cx + off + trunk_w // 2, FAR_H - 9),
                      (cx + off + trunk_w // 2, FAR_H)], front_dark)
        wrap_draw(df, FAR_W, draw_trunk)
        for k in range(5):
            ex = cx + rnd.randint(-26, 26)
            ey = max(0, top - 14 + k * 5 + rnd.randint(-4, 4))
            rx = rnd.randint(20, 30)
            ry = rnd.randint(10, 15)
            def draw_crown(off, ex=ex, ey=ey, rx=rx, ry=ry):
                ell(df, ex + off, ey, rx, ry, front_color)
                ell(df, ex + off - 4, ey - 4, rx - 7, max(2, ry - 6), hexc("#155245"))
            wrap_draw(df, FAR_W, draw_crown)
    # Трава и светлячки у земли.
    for i in range(26):
        gx = rnd.randrange(FAR_W)
        gh = rnd.randint(4, 9)
        def draw_grass(off, gx=gx, gh=gh):
            poly(df, [(gx + off, FAR_H), (gx + off + 2, FAR_H - gh), (gx + off + 4, FAR_H)], front_color)
        wrap_draw(df, FAR_W, draw_grass)
    return Image.alpha_composite(back, front)


def far_snow():
    back, db = far_canvas()
    front, df = far_canvas()
    rnd = random.Random(23)
    # Задние заснеженные хребты.
    peak_pts = [(0, FAR_H)]
    x = 0
    while x < FAR_W:
        x += rnd.randint(26, 44)
        peak_pts.append((x, rnd.randint(22, 52)))
    peak_pts += [(FAR_W, FAR_H)]
    def draw_back(off):
        pts = [(px + off, py) for px, py in peak_pts]
        poly(db, pts, hexc("#3d7ba3"))
        # снежные шапки
        for i in range(1, len(peak_pts) - 2):
            px, py = peak_pts[i]
            poly(db, [(px + off - 16, py + 22), (px + off, py), (px + off + 16, py + 22),
                      (px + off + 6, py + 17), (px + off, py + 23), (px + off - 6, py + 16)], hexc("#9fd4ee"))
    wrap_draw(db, FAR_W, draw_back)
    # Передние ели.
    for i in range(14):
        cx = int((i + 0.5) * FAR_W / 14 + rnd.randint(-5, 5))
        h = rnd.randint(30, 48)
        w = rnd.randint(11, 16)
        base_y = FAR_H
        def draw_fir(off, cx=cx, h=h, w=w):
            for k in range(4):
                yy = base_y - h + k * (h // 5)
                ww = w - k * (w // 6) if k < 3 else w // 2
                top_y = yy
                bot_y = yy + h // 3
                poly(df, [(cx + off, top_y), (cx + off - ww, bot_y), (cx + off + ww, bot_y)], hexc("#153e58"))
                poly(df, [(cx + off, top_y), (cx + off - ww // 2, bot_y - 1), (cx + off, bot_y - 2)], hexc("#1e5273"))
                # снег на лапах
                poly(df, [(cx + off, top_y), (cx + off - ww // 2, top_y + h // 8 + 2), (cx + off, top_y + 3),
                          (cx + off + ww // 2, top_y + h // 8 + 2)], hexc("#d6f1fb"))
            rect(df, cx + off - 2, FAR_H - 8, cx + off + 2, FAR_H, hexc("#0d2c42"))
        wrap_draw(df, FAR_W, draw_fir)
    # Снежный наст.
    rect(df, 0, FAR_H - 6, FAR_W, FAR_H, hexc("#a8d9ee"))
    rect(df, 0, FAR_H - 6, FAR_W, FAR_H - 4, hexc("#d8f3fc"))
    out = Image.alpha_composite(back, front)
    return out


def far_castle():
    back, db = far_canvas()
    front, df = far_canvas()
    rnd = random.Random(37)
    # Дальняя стена с башнями (дымчато-фиолетовая).
    back_col = hexc("#342a5c")
    back_light = hexc("#43386f")
    def tower(d, off, cx, top, w, col, light, roof=False):
        rect(d, cx + off - w // 2, top, cx + off + w // 2, FAR_H, col)
        rect(d, cx + off - w // 2, top, cx + off - w // 2 + 3, FAR_H, light)
        # зубцы
        for k in range(0, w, 8):
            rect(d, cx + off - w // 2 + k, top - 5, cx + off - w // 2 + k + 5, top, col)
        if roof:
            poly(d, [(cx + off - w // 2 - 3, top - 5), (cx + off, top - 26), (cx + off + w // 2 + 3, top - 5)], col)
            rect(d, cx + off - 1, top - 30, cx + off + 1, top - 26, light)
    for cx, top, w in [(36, 38, 26), (118, 28, 30), (212, 44, 24), (288, 34, 28)]:
        wrap_draw(db, FAR_W, lambda off, cx=cx, top=top, w=w: tower(db, off, cx, top, w, back_col, back_light, True))
    for i in range(0, FAR_W, 22):
        def wall(off, i=i):
            rect(db, i + off, 64, i + off + 20, FAR_H, back_col)
            rect(db, i + off, 58, i + off + 4, 64, back_col)
            rect(db, i + off + 8, 58, i + off + 12, 64, back_col)
        wrap_draw(db, FAR_W, wall)
    # Передние башни и арки.
    front_col = hexc("#1a1435")
    front_light = hexc("#29204d")
    for cx, top, w, roof in [(76, 30, 28, True), (160, 46, 34, False), (240, 24, 26, True)]:
        wrap_draw(df, FAR_W, lambda off, cx=cx, top=top, w=w, roof=roof: tower(df, off, cx, top, w, front_col, front_light, roof))
        # окна-щели со свечением
        for k in range(2):
            wy = top + 12 + k * 16
            def window(off, cx=cx, wy=wy):
                rect(df, cx + off - 2, wy, cx + off + 2, wy + 8, hexc("#f7c96b"))
                rect(df, cx + off - 2, wy, cx + off + 2, wy + 2, hexc("#6c5a9a"))
            wrap_draw(df, FAR_W, window)
    # Стена с арками.
    def front_wall(off):
        rect(df, off, 76, off + FAR_W, FAR_H, front_col)
        for ax in range(20, FAR_W, 64):
            ell(df, ax + off, FAR_H, 12, 16, hexc("#0d0a20"))
            rect(df, ax + off - 12, FAR_H - 16, ax + off + 12, FAR_H, hexc("#0d0a20"))
    wrap_draw(df, FAR_W, front_wall)
    # Туман у основания.
    mist = Image.new("RGBA", (FAR_W, FAR_H), (0, 0, 0, 0))
    md = ImageDraw.Draw(mist)
    rect(md, 0, FAR_H - 14, FAR_W, FAR_H, hexc("#6a5f9e", 70))
    rect(md, 0, FAR_H - 7, FAR_W, FAR_H, hexc("#8d82bd", 55))
    return Image.alpha_composite(Image.alpha_composite(back, front), mist)


def far_night():
    back, db = far_canvas()
    front, df = far_canvas()
    rnd = random.Random(53)
    # Звёзды и тонкая дымка в верхней части (прозрачный фон).
    stars = Image.new("RGBA", (FAR_W, FAR_H), (0, 0, 0, 0))
    ds = ImageDraw.Draw(stars)
    for i in range(46):
        sx = rnd.randrange(FAR_W)
        sy = rnd.randint(2, 58)
        bright = rnd.random() < 0.3
        col = hexc("#fff3b0" if bright else "#c7d4ff", 230 if bright else 150)
        if bright:
            ds.rectangle([sx - 1, sy, sx + 1, sy], fill=col)
            ds.rectangle([sx, sy - 1, sx, sy + 1], fill=col)
        else:
            ds.point((sx, sy), fill=col)
            ds.point((sx + 1, sy), fill=col)
    # Тонкие облачные полосы.
    for cy, rx in [(34, 70), (46, 54)]:
        for i in range(5):
            cx = int((i + 0.3) * FAR_W / 5 + rnd.randint(-20, 20))
            ell(ds, cx, cy, rx // 2, 4, hexc("#31427f", 70))
            ell(ds, cx + 18, cy + 3, rx // 3, 3, hexc("#3c4f94", 55))
    # Дальние холмы.
    def hills(d, base_y, amp, color):
        pts = [(0, FAR_H)]
        for x in range(0, FAR_W + 1, 8):
            y = base_y + math.sin(x / FAR_W * math.pi * 2 * 2) * amp + math.sin(x / FAR_W * math.pi * 2 * 5 + 1.3) * amp * 0.4
            pts.append((x, y))
        pts.append((FAR_W, FAR_H))
        d.polygon(pts, fill=color)
    hills(db, 76, 12, hexc("#1a2258"))
    hills(db, 90, 9, hexc("#11173f"))
    rect(db, 0, 98, FAR_W, FAR_H, hexc("#11173f"))
    # Передний горизонт с маленьким лесом.
    for i in range(18):
        cx = rnd.randrange(FAR_W)
        h = rnd.randint(8, 15)
        def tree(off, cx=cx, h=h):
            poly(df, [(cx + off, 96 - h), (cx + off - 5, 104), (cx + off + 5, 104)], hexc("#080c29"))
        wrap_draw(df, FAR_W, tree)
    hills(df, 98, 6, hexc("#080c29"))
    rect(df, 0, 108, FAR_W, FAR_H, hexc("#080c29"))
    return Image.alpha_composite(Image.alpha_composite(stars, back), front)


def far_meadow():
    back, db = far_canvas()
    front, df = far_canvas()
    rnd = random.Random(71)
    # Дальние горы.
    peaks = []
    x = 0
    while x < FAR_W:
        x += rnd.randint(34, 54)
        peaks.append((x, rnd.randint(26, 54)))
    pts = [(0, FAR_H)] + peaks + [(FAR_W, FAR_H)]
    back_col = hexc("#3f8fae")
    def draw_peaks(off):
        poly(db, [(px + off, py) for px, py in pts], back_col)
        for i, (px, py) in enumerate(peaks):
            spread = 20
            poly(db, [(px + off - spread, py + 20), (px + off, py), (px + off + spread, py + 20),
                      (px + off + 7, py + 13), (px + off, py + 19), (px + off - 7, py + 12)], hexc("#c9eef2"))
    wrap_draw(db, FAR_W, draw_peaks)
    # Мягкие зелёные холмы.
    def hills(d, base_y, amp, color, phase=0.0):
        p = [(0, FAR_H)]
        for xx in range(0, FAR_W + 1, 8):
            y = base_y + math.sin(xx / FAR_W * math.pi * 2 * 2 + phase) * amp + math.sin(xx / FAR_W * math.pi * 2 * 5 + phase * 2) * amp * 0.35
            p.append((xx, y))
        p.append((FAR_W, FAR_H))
        d.polygon(p, fill=color)
    hills(db, 78, 9, hexc("#3a8878"), 0.5)
    hills(db, 90, 11, hexc("#2a6f69"), 1.7)
    hills(df, 100, 7, hexc("#1d5558"), 2.6)
    # Куппы деревьев на холмах.
    for i in range(9):
        cx = int((i + 0.4) * FAR_W / 9 + rnd.randint(-12, 12))
        r = rnd.randint(8, 13)
        base_y = 100 + int(math.sin(cx / FAR_W * math.pi * 2 * 2 + 2.6) * 7)
        def tree(off, cx=cx, r=r, base_y=base_y):
            ell(df, cx + off, base_y - r, r, r, hexc("#1d5558"))
            ell(df, cx + off - 2, base_y - r - 2, r - 4, max(2, r - 4), hexc("#2b7770"))
        wrap_draw(df, FAR_W, tree)
    return Image.alpha_composite(back, front)


def far_desert():
    back, db = far_canvas()
    front, df = far_canvas()
    rnd = random.Random(89)
    # Дальние столовые горы (месы).
    back_col = hexc("#b97a45")
    back_light = hexc("#d39a62")
    for cx, w, top in [(48, 54, 50), (148, 70, 40), (252, 48, 56), (308, 36, 62)]:
        def mesa(off, cx=cx, w=w, top=top):
            poly(db, [(cx + off - w // 2 - 8, FAR_H), (cx + off - w // 2, top + 6), (cx + off - w // 2 + 5, top),
                      (cx + off + w // 2 - 5, top), (cx + off + w // 2, top + 6), (cx + off + w // 2 + 8, FAR_H)], back_col)
            rect(db, cx + off - w // 2 + 5, top, cx + off + w // 2 - 5, top + 4, back_light)
            rect(db, cx + off - w // 2, top + 10, cx + off - w // 2 + 4, FAR_H, back_light)
        wrap_draw(db, FAR_W, mesa)
    # Дальние дюны.
    def dunes(d, base_y, amp, color, phase):
        p = [(0, FAR_H)]
        for xx in range(0, FAR_W + 1, 8):
            y = base_y + math.sin(xx / FAR_W * math.pi * 2 * 2 + phase) * amp + math.sin(xx / FAR_W * math.pi * 2 * 4 + phase * 1.5) * amp * 0.3
            p.append((xx, y))
        p.append((FAR_W, FAR_H))
        d.polygon(p, fill=color)
    dunes(db, 80, 8, hexc("#c98a4f"), 0.4)
    # Марево.
    haze = Image.new("RGBA", (FAR_W, FAR_H), (0, 0, 0, 0))
    hd = ImageDraw.Draw(haze)
    rect(hd, 0, 64, FAR_W, 76, hexc("#f3d09b", 40))
    rect(hd, 0, 74, FAR_W, 84, hexc("#f3d09b", 28))
    # Передние дюны и кактусы.
    dunes(df, 94, 10, hexc("#925529"), 2.2)
    dunes(df, 104, 6, hexc("#733e1d"), 3.8)
    for i in range(5):
        cx = int((i + 0.5) * FAR_W / 5 + rnd.randint(-15, 15))
        def cactus(off, cx=cx):
            col = hexc("#4f6b2c")
            rect(df, cx + off - 2, 88, cx + off + 2, 106, col)
            rect(df, cx + off - 7, 93, cx + off - 5, 97, col)
            rect(df, cx + off - 7, 93, cx + off - 2, 95, col)
            rect(df, cx + off + 5, 90, cx + off + 7, 95, col)
            rect(df, cx + off + 2, 93, cx + off + 7, 95, col)
        wrap_draw(df, FAR_W, cactus)
    return Image.alpha_composite(Image.alpha_composite(back, haze), front)


FAR_BUILDERS = {
    "forest": far_forest,
    "snow": far_snow,
    "castle": far_castle,
    "night": far_night,
    "meadow": far_meadow,
    "desert": far_desert,
}


# ---------------------------------------------------------------------------
# Листы пропов (6 ячеек 96×96 в ряд)
# ---------------------------------------------------------------------------

OUTLINE = {
    "forest": hexc("#04201a"),
    "snow": hexc("#0d2940"),
    "castle": hexc("#0c091b"),
    "night": hexc("#04061c"),
    "meadow": hexc("#0e3a46"),
    "desert": hexc("#3b1f0c"),
}


def prop_forest(index):
    img, d = new_cell()
    if index == 0:  # ветка с листьями
        poly(d, [(8, 72), (26, 56), (66, 30), (70, 36), (30, 64), (14, 80)], hexc("#7a4a25"))
        poly(d, [(12, 70), (28, 56), (66, 31), (67, 34), (30, 60), (15, 75)], hexc("#a66635"))
        for bx, by in [(36, 48), (54, 36), (22, 62)]:
            poly(d, [(bx, by), (bx + 14, by - 18), (bx + 6, by + 2)], hexc("#6b4323"))
            ell(d, bx + 14, by - 16, 9, 5, hexc("#3fae5a"))
            ell(d, bx + 17, by - 18, 5, 3, hexc("#79d66b"))
            ell(d, bx - 2, by + 2, 8, 5, hexc("#2f9450"))
        ell(d, 80, 22, 10, 6, hexc("#45b85e"))
        ell(d, 84, 20, 5, 3, hexc("#83dc74"))
    elif index == 1:  # папоротник
        stem = hexc("#1f7a4a")
        light = hexc("#4fbf6a")
        for angle, length in [(-60, 36), (-30, 46), (0, 52), (30, 46), (60, 36)]:
            rad = math.radians(angle - 90)
            pts = [(48, 88)]
            for t in range(1, 6):
                r = length * t / 5
                pts.append((48 + math.cos(rad) * r, 88 + math.sin(rad) * r))
            d.line(pts, fill=stem, width=3)
            for t in range(1, 5):
                r = length * t / 5
                fx = 48 + math.cos(rad) * r
                fy = 88 + math.sin(rad) * r
                nx = -math.sin(rad)
                ny = math.cos(rad)
                size = 8 - t
                poly(d, [(fx, fy), (fx + nx * size + math.cos(rad) * 4, fy + ny * size + math.sin(rad) * 4),
                         (fx + math.cos(rad) * 5, fy + math.sin(rad) * 5)], light if t % 2 else stem)
                poly(d, [(fx, fy), (fx - nx * size + math.cos(rad) * 4, fy - ny * size + math.sin(rad) * 4),
                         (fx + math.cos(rad) * 5, fy + math.sin(rad) * 5)], stem if t % 2 else light)
    elif index == 2:  # мшистый пень
        poly(d, [(22, 88), (28, 48), (68, 48), (74, 88)], hexc("#6e4526"))
        poly(d, [(28, 48), (68, 48), (70, 62), (26, 62)], hexc("#86562f"))
        rect(d, 44, 61, 58, 88, hexc("#57351d"))
        ell(d, 48, 48, 24, 10, hexc("#a97643"))
        ell(d, 48, 47, 14, 5, hexc("#855a32"))
        ell(d, 48, 46, 5, 2, hexc("#6b4525"))
        ell(d, 28, 44, 15, 8, hexc("#3fae5a"))
        ell(d, 24, 41, 8, 5, hexc("#76d46b"))
        ell(d, 64, 50, 9, 6, hexc("#319552"))
        rect(d, 62, 58, 72, 72, hexc("#3fae5a"))
        ell(d, 67, 58, 7, 4, hexc("#76d46b"))
    elif index == 3:  # световое пятно (без контура)
        glow = Image.new("RGBA", (96, 96), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        for r, a in [(38, 28), (28, 42), (19, 70), (10, 130)]:
            gd.ellipse([48 - r, 48 - r, 48 + r, 48 + r], fill=hexc("#eaffb0", a))
        gd.ellipse([42, 42, 54, 54], fill=hexc("#fbffd9", 210))
        for gx, gy in [(26, 30), (72, 34), (30, 70), (68, 68)]:
            gd.point((gx, gy), fill=hexc("#fbffd9", 220))
            gd.point((gx + 1, gy), fill=hexc("#fbffd9", 220))
        return glow
    elif index == 4:  # мшистый камень
        poly(d, [(16, 84), (22, 58), (40, 42), (62, 44), (78, 62), (82, 84)], hexc("#6f7c74"))
        poly(d, [(24, 62), (40, 46), (58, 48), (50, 60)], hexc("#8f9c92"))
        poly(d, [(20, 82), (26, 66), (36, 68), (40, 84)], hexc("#58645e"))
        ell(d, 40, 44, 18, 8, hexc("#3fae5a"))
        ell(d, 34, 41, 9, 5, hexc("#78d66c"))
        ell(d, 62, 58, 9, 5, hexc("#35a054"))
    elif index == 5:  # лиана
        stem = hexc("#2f8f4f")
        light = hexc("#5ec96a")
        for xx, length in [(34, 66), (52, 80), (66, 50)]:
            pts = []
            for yy in range(10, 10 + length, 4):
                pts.append((xx + math.sin(yy / 9.0) * 5, yy))
            d.line(pts, fill=stem, width=3)
            for k in range(2, len(pts), 2):
                px, py = pts[k]
                side = -1 if (k // 2) % 2 == 0 else 1
                ell(d, px + side * 8, py, 8, 4, light if k % 4 == 0 else stem)
                ell(d, px + side * 9, py - 1, 4, 2, light)
    return finish_outline(img, OUTLINE["forest"])


def prop_snow(index):
    img, d = new_cell()
    if index == 0:  # сугроб-штамп
        ell(d, 48, 78, 40, 14, hexc("#c9e9f7"))
        ell(d, 34, 68, 24, 18, hexc("#eef9ff"))
        ell(d, 58, 70, 26, 16, hexc("#e3f4fc"))
        ell(d, 42, 62, 14, 8, hexc("#ffffff"))
        poly(d, [(10, 86), (32, 78), (66, 80), (86, 86), (86, 88), (10, 88)], hexc("#9ecde4"))
    elif index == 1:  # сосульки
        rect(d, 14, 12, 82, 20, hexc("#bfe4f4"))
        rect(d, 14, 12, 82, 15, hexc("#f2fcff"))
        for cx, w, ln in [(24, 8, 38), (38, 7, 56), (52, 9, 44), (67, 7, 62), (79, 6, 30)]:
            poly(d, [(cx - w // 2, 20), (cx + w // 2, 20), (cx + 1, 20 + ln), (cx - 1, 20 + ln)], hexc("#a9daf2"))
            poly(d, [(cx - w // 2 + 1, 20), (cx - 1, 20), (cx - 1, 20 + ln - 4)], hexc("#e9fbff"))
        ell(d, 45, 12, 12, 6, hexc("#ffffff"))
    elif index == 2:  # снежный куст
        stem = hexc("#2b6079")
        for bx, by, tx, ty in [(48, 84, 24, 44), (48, 84, 44, 30), (48, 84, 64, 32), (48, 84, 78, 52), (48, 84, 36, 62), (48, 84, 62, 60)]:
            d.line([(bx, by), ((bx + tx) // 2 + 4, (by + ty) // 2), (tx, ty)], fill=stem, width=4)
        for cx, cy, r in [(24, 40, 14), (44, 28, 15), (64, 30, 14), (78, 48, 12), (36, 58, 12), (62, 56, 13)]:
            ell(d, cx, cy, r, r * 0.7, hexc("#f4fcff"))
            ell(d, cx - 2, cy - 3, r - 4, max(2, r * 0.7 - 4), hexc("#ffffff"))
            ell(d, cx + 3, cy + 5, r - 3, 3, hexc("#b6dcee"))
    elif index == 3:  # заснеженный камень
        poly(d, [(18, 82), (26, 56), (44, 42), (66, 48), (80, 66), (80, 82)], hexc("#5f86a3"))
        poly(d, [(26, 58), (44, 44), (62, 50), (52, 60)], hexc("#86afc9"))
        ell(d, 44, 44, 24, 10, hexc("#f4fcff"))
        ell(d, 40, 40, 14, 6, hexc("#ffffff"))
        poly(d, [(58, 54), (74, 60), (78, 72), (64, 66)], hexc("#f4fcff"))
    elif index == 4:  # кристаллы льда
        for cx, base, top_x, top_y, w in [(34, 86, 28, 34, 10), (50, 86, 54, 16, 12), (66, 86, 74, 38, 9)]:
            col = hexc("#a9e4fb", 230)
            poly(d, [(cx - w, base), (top_x, top_y), (cx + w, base)], col)
            poly(d, [(cx - w, base), (top_x, top_y), (top_x + 2, top_y + 12), (cx - 1, base)], hexc("#e2f9ff", 240))
            poly(d, [(cx + w, base), (top_x, top_y), (top_x + 5, top_y + 18), (cx + 2, base)], hexc("#75c2e8", 240))
        ell(d, 48, 86, 32, 5, hexc("#dff5ff"))
    elif index == 5:  # ветка в снегу
        poly(d, [(8, 76), (26, 62), (70, 34), (74, 40), (30, 70), (14, 84)], hexc("#6b4a35"))
        poly(d, [(12, 74), (28, 62), (70, 35), (72, 38), (30, 66), (16, 78)], hexc("#94694a"))
        for bx, by in [(34, 56), (54, 42)]:
            poly(d, [(bx, by), (bx + 16, by - 18), (bx + 8, by + 2)], hexc("#6b4a35"))
        ell(d, 34, 54, 15, 6, hexc("#f4fcff"))
        ell(d, 56, 40, 16, 6, hexc("#f4fcff"))
        ell(d, 42, 48, 8, 4, hexc("#ffffff"))
        ell(d, 64, 34, 8, 4, hexc("#ffffff"))
    return finish_outline(img, OUTLINE["snow"])


def prop_castle(index):
    img, d = new_cell()
    stone = hexc("#5a4f86")
    stone_light = hexc("#7a6fae")
    stone_dark = hexc("#3a3260")
    if index == 0:  # готическое окно
        poly(d, [(24, 86), (24, 44), (34, 26), (48, 16), (62, 26), (72, 44), (72, 86)], stone_dark)
        poly(d, [(29, 84), (29, 46), (38, 30), (48, 22), (58, 30), (67, 46), (67, 84)], stone)
        poly(d, [(34, 82), (34, 48), (41, 35), (48, 28), (55, 35), (62, 48), (62, 82)], hexc("#ffcf6b"))
        poly(d, [(36, 60), (36, 50), (42, 38), (48, 32), (52, 36), (48, 48), (48, 60)], hexc("#fff0b0"))
        rect(d, 46, 28, 50, 82, stone_dark)
        rect(d, 34, 58, 62, 62, stone_dark)
        rect(d, 20, 84, 76, 90, stone_light)
    elif index == 1:  # факельная ниша
        poly(d, [(22, 88), (22, 34), (32, 20), (48, 14), (64, 20), (74, 34), (74, 88)], stone_dark)
        poly(d, [(28, 86), (28, 38), (36, 26), (48, 21), (60, 26), (68, 38), (68, 86)], hexc("#201a3b"))
        rect(d, 43, 52, 53, 82, hexc("#6e5a3f"))
        rect(d, 46, 56, 50, 80, hexc("#8e7350"))
        rect(d, 38, 48, 58, 54, hexc("#4d3d2d"))
        # факел и пламя
        rect(d, 46, 36, 50, 50, hexc("#a67c52"))
        ell(d, 48, 30, 14, 16, hexc("#ff9d2e", 130))
        poly(d, [(48, 8), (58, 28), (54, 40), (48, 44), (41, 38), (39, 26)], hexc("#ff8a1f"))
        poly(d, [(48, 18), (54, 30), (51, 40), (48, 42), (44, 36), (43, 27)], hexc("#ffd35c"))
        poly(d, [(48, 28), (51, 34), (48, 40), (45, 34)], hexc("#fff6c9"))
        rect(d, 18, 86, 78, 90, stone_light)
    elif index == 2:  # трещина кладки
        poly(d, [(14, 82), (16, 38), (34, 26), (60, 28), (80, 42), (82, 82)], stone_dark)
        poly(d, [(19, 78), (21, 42), (36, 32), (58, 34), (75, 46), (77, 78)], stone)
        rect(d, 19, 56, 77, 59, stone_dark)
        rect(d, 46, 32, 49, 56, stone_dark)
        rect(d, 30, 59, 33, 78, stone_dark)
        rect(d, 60, 59, 63, 78, stone_dark)
        poly(d, [(44, 34), (50, 42), (46, 48), (54, 56), (50, 64), (56, 72), (52, 78), (48, 70), (51, 63), (44, 55), (48, 47), (42, 41)], hexc("#1b1635"))
        poly(d, [(60, 60), (68, 66), (65, 72), (70, 77), (66, 78), (62, 72), (64, 67)], hexc("#1b1635"))
        rect(d, 24, 38, 30, 42, stone_light)
    elif index == 3:  # цепь
        for i in range(5):
            cy = 14 + i * 15
            if i % 2 == 0:
                d.rounded_rectangle([38, cy, 58, cy + 20], radius=8, outline=hexc("#9aa0b8"), width=4)
                d.arc([39, cy + 1, 57, cy + 19], 200, 320, fill=hexc("#d8dcee"), width=2)
            else:
                rect(d, 46, cy - 2, 50, cy + 18, hexc("#7f869e"))
                rect(d, 46, cy - 2, 48, cy + 16, hexc("#b9bfd6"))
        ell(d, 48, 14, 8, 6, hexc("#7f869e"))
        poly(d, [(48, 84), (56, 92), (48, 88), (40, 92)], hexc("#7f869e"))
    elif index == 4:  # знамя
        rect(d, 20, 14, 26, 88, hexc("#6b5a3f"))
        rect(d, 22, 16, 24, 86, hexc("#9a835a"))
        ell(d, 23, 13, 6, 5, hexc("#c9a86b"))
        poly(d, [(26, 20), (76, 20), (78, 72), (64, 62), (50, 74), (36, 62), (28, 72)], hexc("#5a2f8a"))
        poly(d, [(26, 20), (76, 20), (77, 28), (26, 28)], hexc("#7b47b5"))
        poly(d, [(26, 20), (32, 20), (34, 66), (28, 72)], hexc("#3f1f63"))
        # эмблема-ромб
        poly(d, [(51, 32), (63, 44), (51, 56), (39, 44)], hexc("#f0c869"))
        poly(d, [(51, 38), (57, 44), (51, 50), (45, 44)], hexc("#8a5a1f"))
    elif index == 5:  # обломок арки
        poly(d, [(10, 86), (14, 52), (28, 30), (50, 20), (66, 28), (78, 48), (70, 52), (60, 36), (48, 30), (32, 38), (22, 56), (20, 86)], stone_dark)
        poly(d, [(16, 82), (20, 54), (32, 34), (50, 26), (64, 32), (72, 46), (69, 48), (61, 38), (49, 33), (35, 40), (25, 57), (24, 82)], stone)
        rect(d, 10, 82, 26, 90, stone_light)
        rect(d, 34, 48, 44, 56, stone_dark)
        rect(d, 52, 40, 60, 46, stone_dark)
        poly(d, [(72, 48), (82, 62), (78, 70), (70, 58)], stone_dark)
    return finish_outline(img, OUTLINE["castle"])


def prop_night(index):
    img, d = new_cell()
    if index == 0:  # крупная звезда со свечением
        glow = Image.new("RGBA", (96, 96), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        gd.ellipse([16, 16, 80, 80], fill=hexc("#ffe98a", 36))
        gd.ellipse([28, 28, 68, 68], fill=hexc("#ffe98a", 54))
        base = Image.alpha_composite(glow, img)
        d2 = ImageDraw.Draw(base)
        poly(d2, star_points(48, 48, 30, 8, 4), hexc("#ffe98a"))
        poly(d2, star_points(48, 48, 21, 6, 4), hexc("#fffbe0"))
        ell(d2, 48, 48, 5, 5, hexc("#ffffff"))
        return base
    elif index == 1:  # россыпь звёзд
        glow = Image.new("RGBA", (96, 96), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        for x, y, r in [(28, 34, 18), (62, 28, 14), (52, 66, 16), (24, 70, 12)]:
            gd.ellipse([x - r, y - r, x + r, y + r], fill=hexc("#bfd0ff", 36))
        base = Image.alpha_composite(glow, img)
        d2 = ImageDraw.Draw(base)
        for x, y, o in [(28, 34, 15), (62, 28, 11), (52, 66, 12), (24, 70, 8), (74, 62, 8)]:
            poly(d2, star_points(x, y, o, o * 0.32, 4), hexc("#e6eeff"))
            poly(d2, star_points(x, y, o * 0.6, o * 0.25, 4), hexc("#ffffff"))
    elif index == 2:  # созвездие
        pts = [(16, 30), (34, 16), (54, 28), (72, 20), (80, 50), (58, 60), (40, 76), (24, 58)]
        d.line(pts, fill=hexc("#9db6ff", 150), width=2)
        for x, y in pts:
            ell(d, x, y, 9, 9, hexc("#c8dcff", 70))
            ell(d, x, y, 4, 4, hexc("#ffffff"))
    elif index == 3:  # полумесяц
        glow = Image.new("RGBA", (96, 96), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        gd.ellipse([12, 12, 84, 84], fill=hexc("#fff0a8", 40))
        base = Image.alpha_composite(glow, img)
        d2 = ImageDraw.Draw(base)
        d2.ellipse([22, 18, 74, 78], fill=hexc("#fff1a8"))
        d2.ellipse([16, 14, 72, 74], fill=(0, 0, 0, 0))
        # маска-вырез: перерисовываем прозрачностью
        mask = Image.new("L", (96, 96), 0)
        md = ImageDraw.Draw(mask)
        md.ellipse([22, 18, 74, 78], fill=255)
        md.ellipse([14, 12, 70, 72], fill=0)
        cut = Image.new("RGBA", (96, 96), hexc("#fff1a8"))
        cut.putalpha(mask)
        cut_hi = Image.new("RGBA", (96, 96), hexc("#fffbe0"))
        m2 = Image.new("L", (96, 96), 0)
        md2 = ImageDraw.Draw(m2)
        md2.ellipse([24, 20, 70, 74], fill=255)
        md2.ellipse([20, 14, 70, 68], fill=0)
        cut_hi.putalpha(m2)
        return Image.alpha_composite(base, Image.alpha_composite(cut, cut_hi))
    elif index == 4:  # облачная полоса
        for cx, cy, rx, ry, col in [(34, 50, 24, 11, "#2c3e7c"), (56, 48, 26, 13, "#33498e"),
                                    (74, 54, 16, 9, "#2c3e7c"), (22, 56, 14, 8, "#25346b"), (48, 42, 16, 9, "#4058a6")]:
            ell(d, cx, cy, rx, ry, hexc(col, 190))
        for cx, cy, rx, ry in [(40, 44, 14, 5), (60, 42, 14, 5)]:
            ell(d, cx, cy, rx, ry, hexc("#6a83d6", 130))
    elif index == 5:  # искры
        for x, y, o in [(26, 40, 14), (58, 28, 10), (68, 64, 16), (36, 72, 8)]:
            ell(d, x, y, o + 6, o + 6, hexc("#ffe98a", 48))
            poly(d, star_points(x, y, o, o * 0.28, 4), hexc("#fff3b0"))
            ell(d, x, y, 3, 3, hexc("#ffffff"))
    return img


def prop_meadow(index):
    img, d = new_cell()
    if index == 0:  # холмистая кулиса
        poly(d, [(6, 88), (8, 66), (22, 48), (42, 40), (62, 46), (80, 62), (90, 88)], hexc("#2f8474"))
        poly(d, [(10, 82), (14, 66), (28, 50), (44, 44), (58, 48), (54, 56), (38, 54), (26, 60), (18, 76), (16, 88)], hexc("#49a88a"))
        ell(d, 40, 46, 14, 6, hexc("#7fd6a6"))
        poly(d, [(58, 88), (64, 70), (78, 62), (88, 72), (90, 88)], hexc("#276f66"))
        ell(d, 74, 66, 12, 5, hexc("#4ba489"))
        for gx in [24, 35, 52, 70]:
            poly(d, [(gx, 86), (gx + 2, 76), (gx + 4, 86)], hexc("#8fe0a8"))
    elif index == 1:  # полевой куст
        for cx, cy, r in [(32, 62, 20), (50, 50, 22), (68, 62, 18), (50, 70, 20)]:
            ell(d, cx, cy, r, r, hexc("#2f8a62"))
        for cx, cy, r in [(30, 56, 12), (48, 42, 13), (64, 54, 10)]:
            ell(d, cx, cy, r, r, hexc("#57bd7c"))
        for cx, cy in [(36, 54), (56, 46), (66, 62)]:
            ell(d, cx, cy, 5, 5, hexc("#ffd166"))
            ell(d, cx, cy, 2, 2, hexc("#fff2b8"))
        for gx in [30, 44, 60]:
            rect(d, gx, 80, gx + 3, 90, hexc("#6b4a2a"))
    elif index == 2:  # облако
        for cx, cy, rx, ry in [(30, 58, 20, 12), (50, 46, 24, 16), (72, 56, 18, 12), (50, 62, 30, 12)]:
            ell(d, cx, cy, rx, ry, hexc("#f5fbff"))
        for cx, cy, rx, ry in [(34, 52, 12, 7), (52, 41, 14, 8)]:
            ell(d, cx, cy, rx, ry, hexc("#ffffff"))
        ell(d, 50, 68, 30, 7, hexc("#bfe0ef"))
    elif index == 3:  # цветы на траве
        for gx in [20, 32, 46, 58, 72]:
            poly(d, [(gx, 88), (gx + 3, 66), (gx + 7, 88)], hexc("#2f8a62"))
            poly(d, [(gx + 3, 72), (gx - 3, 64), (gx + 2, 74)], hexc("#49a878"))
        for cx, cy, col, center in [(22, 58, "#ff8fb3", "#ffe38a"), (42, 48, "#ffffff", "#ffd166"),
                                     (62, 60, "#ffd166", "#b05a2a"), (78, 70, "#ff8fb3", "#ffe38a")]:
            for ang in range(0, 360, 72):
                rad = math.radians(ang)
                ell(d, cx + math.cos(rad) * 7, cy + math.sin(rad) * 7, 5, 5, hexc(col))
            ell(d, cx, cy, 4, 4, hexc(center))
    elif index == 4:  # камень с мхом
        poly(d, [(16, 84), (22, 62), (38, 48), (60, 50), (76, 66), (82, 84)], hexc("#8b8f95"))
        poly(d, [(24, 64), (38, 52), (56, 54), (48, 64)], hexc("#b2b7bd"))
        ell(d, 62, 56, 14, 7, hexc("#4ba878"))
        ell(d, 58, 53, 7, 4, hexc("#7fd6a0"))
        poly(d, [(20, 82), (26, 70), (34, 74), (38, 84)], hexc("#6c7077"))
    elif index == 5:  # округлое дерево
        rect(d, 43, 58, 53, 88, hexc("#7a5130"))
        rect(d, 45, 60, 48, 86, hexc("#a06a3e"))
        poly(d, [(42, 88), (34, 84), (43, 80)], hexc("#7a5130"))
        poly(d, [(54, 88), (62, 84), (53, 80)], hexc("#7a5130"))
        for cx, cy, r in [(48, 38, 24), (32, 46, 17), (64, 46, 17), (48, 54, 18)]:
            ell(d, cx, cy, r, r, hexc("#2f8a62"))
        for cx, cy, r in [(44, 30, 14), (32, 40, 9), (60, 40, 9)]:
            ell(d, cx, cy, r, r, hexc("#57bd7c"))
        for cx, cy in [(40, 34), (58, 46), (46, 54)]:
            ell(d, cx, cy, 4, 4, hexc("#ff8fb3"))
    return finish_outline(img, OUTLINE["meadow"])


def prop_desert(index):
    img, d = new_cell()
    if index == 0:  # кактус
        green = hexc("#3f9a4e")
        light = hexc("#6fc468")
        dark = hexc("#2b7439")
        rect(d, 41, 28, 55, 88, green)
        ell(d, 48, 28, 7, 7, green)
        # левая рука
        rect(d, 24, 50, 32, 68, green)
        rect(d, 24, 62, 44, 70, green)
        ell(d, 28, 50, 4, 4, green)
        # правая рука
        rect(d, 64, 40, 72, 58, green)
        rect(d, 52, 54, 72, 62, green)
        ell(d, 68, 40, 4, 4, green)
        rect(d, 44, 30, 47, 86, light)
        rect(d, 27, 52, 30, 66, light)
        rect(d, 67, 42, 70, 56, light)
        rect(d, 55, 30, 55, 88, dark)
        for yy in range(34, 86, 10):
            rect(d, 41, yy, 41, yy + 3, hexc("#d9e8a8"))
            rect(d, 55, yy + 4, 55, yy + 7, hexc("#d9e8a8"))
        ell(d, 48, 24, 6, 6, hexc("#ff8fb3"))
        ell(d, 48, 24, 3, 3, hexc("#ffe38a"))
    elif index == 1:  # камни
        for pts, col, hi in [([(10, 86), (18, 64), (34, 52), (48, 62), (52, 86)], "#c47f3f", "#e3a55c"),
                             ([(40, 86), (48, 62), (62, 46), (78, 56), (86, 86)], "#a86732", "#cf8d4c"),
                             ([(22, 86), (30, 74), (44, 72), (52, 86)], "#e0a45e", "#f2c27c")]:
            poly(d, pts, hexc(col))
            cx = sum(p[0] for p in pts) / len(pts)
            poly(d, [pts[1], pts[2], (cx, (pts[1][1] + pts[2][1]) // 2 + 4)], hexc(hi))
    elif index == 2:  # потрескавшаяся плита
        poly(d, [(10, 76), (18, 46), (44, 34), (76, 42), (86, 68), (78, 86), (26, 86)], hexc("#b77a45"))
        poly(d, [(16, 72), (23, 48), (44, 40), (72, 47), (80, 68), (74, 80), (28, 80)], hexc("#d99a5c"))
        for path in [[(36, 40), (42, 54), (38, 64), (48, 78)], [(42, 54), (60, 58), (66, 74)],
                     [(60, 58), (72, 48)], [(26, 68), (38, 64)], [(48, 78), (58, 82)]]:
            d.line(path, fill=hexc("#6e3d1b"), width=3)
        poly(d, [(22, 52), (44, 42), (58, 46), (34, 54)], hexc("#f0bb7c"))
    elif index == 3:  # песчаный вихрь (без жёсткого контура)
        swirl = Image.new("RGBA", (96, 96), (0, 0, 0, 0))
        sd = ImageDraw.Draw(swirl)
        for i, (yy, rx, a) in enumerate([(26, 24, 120), (40, 32, 150), (56, 28, 130), (70, 22, 100), (82, 14, 80)]):
            sd.arc([48 - rx, yy - 9, 48 + rx, yy + 9], 190, 350, fill=hexc("#f5d49a", a), width=5)
            sd.arc([48 - rx + 6, yy - 7, 48 + rx - 6, yy + 7], 10, 160, fill=hexc("#c99150", a), width=3)
        for x, y in [(18, 30), (76, 44), (24, 66), (66, 76)]:
            ell(sd, x, y, 3, 2, hexc("#f5d49a", 120))
        return swirl
    elif index == 4:  # сухой куст
        col = hexc("#9a6634")
        dark = hexc("#6f4520")
        for bx, by, tx, ty in [(48, 88, 16, 40), (48, 88, 34, 26), (48, 88, 52, 22), (48, 88, 70, 34), (48, 88, 82, 52),
                                (48, 88, 30, 56), (48, 88, 66, 58)]:
            d.line([(bx, by), ((bx + tx) // 2 + 3, (by + ty) // 2), (tx, ty)], fill=col, width=4)
            d.line([(tx, ty), (tx - 5, ty - 6)], fill=dark, width=3)
            d.line([(tx, ty), (tx + 6, ty - 4)], fill=dark, width=3)
        for cx, cy in [(28, 68), (62, 70), (48, 50)]:
            ell(d, cx, cy, 6, 4, hexc("#c98d4c"))
    elif index == 5:  # песчаниковый столб
        poly(d, [(30, 88), (26, 36), (34, 22), (48, 16), (64, 22), (70, 40), (66, 88)], hexc("#c07c42"))
        poly(d, [(34, 84), (30, 38), (37, 26), (48, 21), (46, 44), (42, 84)], hexc("#e0a35f"))
        poly(d, [(62, 84), (65, 42), (62, 28), (50, 42), (54, 84)], hexc("#9c5f2d"))
        for yy in [38, 54, 70]:
            d.line([(30 - (yy - 38) // 12, yy), (48, yy + 4), (66 + (yy - 38) // 12, yy - 2)], fill=hexc("#8f5428"), width=3)
    return finish_outline(img, OUTLINE["desert"])


PROP_BUILDERS = {
    "forest": prop_forest,
    "snow": prop_snow,
    "castle": prop_castle,
    "night": prop_night,
    "meadow": prop_meadow,
    "desert": prop_desert,
}


# ---------------------------------------------------------------------------
# Сборка
# ---------------------------------------------------------------------------

def compose_preview(base: Image.Image, far: Image.Image, props: Image.Image, size=(280, 152)):
    py = Image.new("RGBA", size, (0, 0, 0, 0))
    py = Image.alpha_composite(py, base.resize(size, Image.NEAREST))
    far_h = int(size[1] * 0.62)
    far_w = int(far_h * far.width / far.height)
    tile = far.resize((far_w, far_h), Image.NEAREST)
    x = 0
    while x < size[0]:
        py.alpha_composite(tile, (x, size[1] - far_h))
        x += far_w
    cell_w = props.width // 6
    prop = props.crop((0, 0, cell_w, props.height)).resize((84, 84), Image.NEAREST)
    py.alpha_composite(prop, (24, size[1] - 96))
    prop2 = props.crop((cell_w * 2, 0, cell_w * 3, props.height)).resize((72, 72), Image.NEAREST)
    py.alpha_composite(prop2, (176, size[1] - 82))
    return py


def main():
    os.makedirs(ROOT, exist_ok=True)
    for theme, cols in BASES.items():
        out_dir = os.path.join(ROOT, theme)
        os.makedirs(out_dir, exist_ok=True)
        stops = [(i / (len(cols) - 1), c) for i, c in enumerate(cols)]
        base = make_base(stops)
        base.save(os.path.join(out_dir, "base.png"))

        far_small = FAR_BUILDERS[theme]()
        far = far_small.resize((far_small.width * UP, far_small.height * UP), Image.NEAREST)
        far.save(os.path.join(out_dir, "far_layer.png"))

        sheet_small = Image.new("RGBA", (96 * 6, 96), (0, 0, 0, 0))
        for idx in range(6):
            prop = PROP_BUILDERS[theme](idx)
            sheet_small.alpha_composite(prop, (idx * 96, 0))
        sheet = sheet_small.resize((sheet_small.width * UP, sheet_small.height * UP), Image.NEAREST)
        sheet.save(os.path.join(out_dir, "props_sheet.png"))

        # Бесшовность дальнего слоя: левая и правая колонки не должны давать шва.
        preview = compose_preview(base, far_small.resize((FAR_W * 2, FAR_H * 2), Image.NEAREST), sheet)
        preview.save(os.path.join(out_dir, "preview.png"))
        print("ok:", theme, base.size, far.size, sheet.size)


if __name__ == "__main__":
    main()
