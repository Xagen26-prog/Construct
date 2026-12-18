#!/usr/bin/env python3
"""Сборка слоистых фонов для Construct.

Для каждой темы в assets/backgrounds/layers/<theme>/:
  base.png      — вертикальный градиент (растягивается на комнату);
  far_layer.png — детальный дальний слой (пиксель-арт, альфа, бесшовный
                  повтор по горизонтали);
  preview.png   — превью для окна выбора фона.

Исходники дальних слоёв — tools/far_src/<theme>.jpg: пиксель-арт на
однотонном ярко-пурпурном фоне (#FF00FF). Скрипт вырезает этот фон
(оценка альфы по расстоянию до ключевого цвета + очистка от пурпурного
ореола), удаляет мелкие «висящие» точки в небе, приводит к ширине 1184
и сшивает края перекрытием, чтобы тайл повторялся без шва.

Пропы в фон не входят: они отдельные объекты.
Запуск: /tmp/pyenv/bin/python tools/build_layered_backgrounds.py
"""
from __future__ import annotations

import math
import os
import random

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(os.path.dirname(HERE), "assets", "backgrounds", "layers")
SRC = os.path.join(HERE, "far_src")

BASE_UP = 8  # масштаб пикселей базы (32x112 -> 256x896)
FAR_WIDTH = 1184  # итоговая ширина тайла (1280 минус перекрытие 96)
FAR_OVERLAP = 96
KEY = (255, 0, 255)

BASES = {
    "forest": ("#1f6e56", "#124a3c", "#072a23"),
    "snow": ("#9ad4ee", "#4f90bc", "#163a5c"),
    "castle": ("#4a3a70", "#2b2148", "#120c26"),
    "night": ("#273a82", "#141d55", "#070a24"),
    "meadow": ("#a4e4ea", "#4fb3c8", "#236b8e"),
    "desert": ("#f0c682", "#cf9149", "#6e3f1d"),
}


def hexc(value: str):
    value = value.lstrip("#")
    return (int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16))


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def make_base(stops, theme, width=32, height=112):
    """Вертикальный градиент с лёгким дизерингом; для ночи — редкие звёзды."""
    palette = []
    steps = 16
    for i in range(steps):
        t = i / (steps - 1)
        for s in range(len(stops) - 1):
            p0, c0 = stops[s]
            p1, c1 = stops[s + 1]
            if p0 <= t <= p1:
                local = 0.0 if p1 == p0 else (t - p0) / (p1 - p0)
                palette.append(lerp(c0, c1, local))
                break
    small = Image.new("RGB", (width, height))
    px = small.load()
    bayer = ((0, 2), (3, 1))
    max_index = len(palette) - 1
    for y in range(height):
        f = y / max(height - 1, 1) * max_index
        lo = int(math.floor(f))
        frac = f - lo
        for x in range(width):
            threshold = (bayer[y % 2][x % 2] + 0.5) / 4.0
            idx = min(max_index, lo + (1 if frac > threshold else 0))
            px[x, y] = palette[idx]
    img = small.resize((width * BASE_UP, height * BASE_UP), Image.NEAREST)
    if theme == "night":
        # Звёзды рисуем уже в конечном размере, иначе пиксели базы
        # растягиваются в длинные полосы.
        rnd = random.Random(7)
        px = img.load()
        w, h = img.size
        for _ in range(70):
            sx = rnd.randrange(w - 3)
            sy = rnd.randrange(0, int(h * 0.58))
            bright = rnd.random() < 0.3
            col = (255, 243, 176) if bright else (170, 186, 255)
            dim = (120, 136, 210)
            px[sx, sy] = col
            if bright:
                px[sx + 1, sy] = dim
                px[sx, sy + 1] = dim
    return img


def _smoothstep(edge0, edge1, x):
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def _drop_small_islands(alpha: Image.Image, min_area=600):
    """Обнуляет альфу мелких замкнутых островков (снежинки, звёзды в небе)."""
    w, h = alpha.size
    data = alpha.load()
    seen = bytearray(w * h)
    for y in range(h):
        for x in range(w):
            if data[x, y] < 128 or seen[y * w + x]:
                continue
            stack = [(x, y)]
            seen[y * w + x] = 1
            comp = []
            while stack:
                cx, cy = stack.pop()
                comp.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny * w + nx] and data[nx, ny] >= 128:
                        seen[ny * w + nx] = 1
                        stack.append((nx, ny))
            if len(comp) < min_area:
                for cx, cy in comp:
                    for dy in (-1, 0, 1):
                        for dx in (-1, 0, 1):
                            if 0 <= cx + dx < w and 0 <= cy + dy < h:
                                data[cx + dx, cy + dy] = 0
    return alpha


def key_far(path: str) -> Image.Image:
    """Вырезает пурпурное небо.

    Небо — только область, связанная с верхним краем (заливка от верха),
    поэтому похожие на ключевой цвет детали внутри сцены (цветы, туман)
    остаются целыми. Полупрозрачность и снятие ореола — только в узкой
    полосе у границы неба.
    """
    src = Image.open(path).convert("RGB")
    w, h = src.size
    rgb = src.load()
    kr, kg, kb = KEY
    dist = [0.0] * (w * h)
    for y in range(h):
        row = y * w
        for x in range(w):
            r, g, b = rgb[x, y]
            dist[row + x] = math.sqrt((r - kr) ** 2 + (g - kg) ** 2 + (b - kb) ** 2)
    sky = bytearray(w * h)
    stack = []

    def seed(ex, ey):
        if 0 <= ex < w and 0 <= ey < h and not sky[ey * w + ex] and dist[ey * w + ex] < 115.0:
            sky[ey * w + ex] = 1
            stack.append((ex, ey))

    for x in range(w):
        seed(x, 0)
    for y in range(h):
        seed(0, y)
        seed(w - 1, y)
    while stack:
        cx, cy = stack.pop()
        for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
            if 0 <= nx < w and 0 <= ny < h and not sky[ny * w + nx] and dist[ny * w + nx] < 115.0:
                sky[ny * w + nx] = 1
                stack.append((nx, ny))
    # замкнутые «окна» чистого пурпурного неба (между арками, флагами и т.п.)
    for idx in range(w * h):
        if not sky[idx] and dist[idx] < 70.0:
            sky[idx] = 1
    # мелкие «висящие» островки (снежинки, звёзды) тоже убираем
    seen = bytearray(w * h)
    for y in range(h):
        for x in range(w):
            idx = y * w + x
            if sky[idx] or seen[idx]:
                continue
            comp = []
            st = [(x, y)]
            seen[idx] = 1
            while st:
                cx, cy = st.pop()
                comp.append(cy * w + cx)
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    nidx = ny * w + nx
                    if 0 <= nx < w and 0 <= ny < h and not seen[nidx] and not sky[nidx]:
                        seen[nidx] = 1
                        st.append((nx, ny))
            if len(comp) < 600:
                for cidx in comp:
                    sky[cidx] = 1
    # полоса у границы неба: оценка альфы и снятие пурпурного ореола
    band = bytearray(w * h)
    for y in range(h):
        for x in range(w):
            if sky[y * w + x]:
                continue
            near = False
            for dy in (-2, -1, 0, 1, 2):
                for dx in (-2, -1, 0, 1, 2):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and sky[ny * w + nx]:
                        near = True
                        break
                if near:
                    break
            if near:
                band[y * w + x] = 1
    out = Image.new("RGBA", (w, h))
    opx = out.load()
    for y in range(h):
        for x in range(w):
            idx = y * w + x
            if sky[idx]:
                opx[x, y] = (0, 0, 0, 0)
                continue
            r, g, b = rgb[x, y]
            if band[idx]:
                a = _smoothstep(15.0, 170.0, dist[idx])
                if a <= 0.04:
                    opx[x, y] = (0, 0, 0, 0)
                    continue
                if a < 0.999:
                    # F = (C - (1-a)*K) / a — убираем примесь ключевого цвета
                    inv = 1.0 - a
                    fr = (r - inv * kr) / a
                    fg = (g - inv * kg) / a
                    fb = (b - inv * kb) / a
                    r, g, b = (int(max(0, min(255, v))) for v in (fr, fg, fb))
                opx[x, y] = (r, g, b, int(round(a * 255)))
            else:
                opx[x, y] = (r, g, b, 255)
    return out


def make_seamless(img: Image.Image, overlap: int = FAR_OVERLAP) -> Image.Image:
    """Сшивает левый и правый края перекрытием: тайл повторяется без шва."""
    w, h = img.size
    out_w = w - overlap
    out = img.crop((0, 0, out_w, h))
    left = img.load()
    opx = out.load()
    for x in range(overlap):
        t = x / overlap  # 0 у левого края -> 1 на стыке с основным полотном
        for y in range(h):
            a = left[w - overlap + x, y]
            b = left[x, y]
            # смешиваем в premultiplied-виде, чтобы прозрачность не давала кайму
            aa = a[3] / 255.0
            ba = b[3] / 255.0
            wa = (1.0 - t) * aa
            wb = t * ba
            alpha = wa + wb
            if alpha <= 0.001:
                opx[x, y] = (0, 0, 0, 0)
                continue
            r = (a[0] * wa + b[0] * wb) / alpha
            g = (a[1] * wa + b[1] * wb) / alpha
            bl = (a[2] * wa + b[2] * wb) / alpha
            opx[x, y] = (int(r), int(g), int(bl), int(round(alpha * 255)))
    return out


def build_far(theme: str) -> Image.Image:
    cut = key_far(os.path.join(SRC, theme + ".jpg"))
    w, h = cut.size
    target_w = FAR_WIDTH + FAR_OVERLAP
    target_h = int(round(h * target_w / w))
    cut = cut.resize((target_w, target_h), Image.LANCZOS)
    return make_seamless(cut, FAR_OVERLAP)


def compose_preview(base: Image.Image, far: Image.Image, size=(280, 152)) -> Image.Image:
    py = Image.new("RGBA", size, (0, 0, 0, 0))
    py = Image.alpha_composite(py, base.convert("RGBA").resize(size, Image.NEAREST))
    far_h = int(size[1] * 0.62)
    far_w = max(1, int(far_h * far.width / far.height))
    tile = far.resize((far_w, far_h), Image.LANCZOS)
    x = 0
    while x < size[0]:
        py.alpha_composite(tile, (x, size[1] - far_h), (0, 0, min(far_w, size[0] - x), far_h))
        x += far_w
    return py


def main():
    os.makedirs(ROOT, exist_ok=True)
    for theme, cols in BASES.items():
        out_dir = os.path.join(ROOT, theme)
        os.makedirs(out_dir, exist_ok=True)
        stops = [(i / (len(cols) - 1), hexc(c)) for i, c in enumerate(cols)]
        base = make_base(stops, theme)
        base.save(os.path.join(out_dir, "base.png"))
        far = build_far(theme)
        far.save(os.path.join(out_dir, "far_layer.png"))
        preview = compose_preview(base, far)
        preview.save(os.path.join(out_dir, "preview.png"))
        print("ok:", theme, base.size, far.size, preview.size)


if __name__ == "__main__":
    main()
