"""Draws the showcase's explosion: fx/explosion/explosion1_0001.png to explosion1_0090.png, three seconds at 30 a second.

    python tools/make_explosion.py

Needs Pillow. A flash, a ring, puffs of fire that cool to smoke as they slow down, and sparks. What is drawn is the
sample's own. tools/import_space_scene_assets.py copies the frames to swarm/ and baseline_raw/swarm/.
"""
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FRAMES, WIDTH, HEIGHT, BIG = 90, 64, 48, 6
random.seed(23)

# From the hottest to the coldest: heat, then red, green and blue.
FIRE = [(1.0, (255, 252, 226)), (0.80, (255, 226, 128)), (0.60, (255, 164, 52)), (0.42, (226, 88, 28)), (0.26, (126, 46, 34)),
    (0.12, (62, 48, 54)), (0.0, (38, 38, 46))]


def ease(t):
    return 1.0 - (1.0 - min(1.0, max(0.0, t))) ** 3


def heat_color(heat):
    for (hot, a), (cold, b) in zip(FIRE, FIRE[1:]):
        if heat >= cold:
            t = (min(hot, heat) - cold) / (hot - cold)
            return tuple(int(b[i] + (a[i] - b[i]) * t) for i in range(3))
    return FIRE[-1][1]


def soft_disc(size, lumps):
    """A soft round puff with an uneven edge, white on black."""
    image = Image.new("L", (size, size))
    pixels = image.load()
    half = size / 2
    waves = [(n, random.uniform(0, math.tau), random.uniform(0.3, 1.0) * lumps / n) for n in (2, 3, 5, 7)]
    for y in range(size):
        for x in range(size):
            dx, dy = (x + 0.5 - half) / half, (y + 0.5 - half) / half
            angle = math.atan2(dy, dx)
            edge = 0.80 + sum(high * math.sin(n * angle + turn) for n, turn, high in waves)
            t = max(0.0, 1.0 - math.hypot(dx, dy) / max(0.2, edge))
            pixels[x, y] = int(255 * min(1.0, t * 1.9) ** 1.4)
    return image


PUFFS = [soft_disc(96, 0.22) for _ in range(10)]
GLOW = soft_disc(96, 0.0)


class Puff:
    def __init__(self, big):
        angle = random.uniform(0, math.tau)
        self.reach = random.uniform(0.0, 13.0) if big else random.uniform(7.0, 19.0)
        self.dx, self.dy = math.cos(angle), math.sin(angle) * 0.82
        self.size = random.uniform(5.5, 9.0) if big else random.uniform(2.6, 5.0)
        self.start = random.uniform(0.0, 0.05) if big else random.uniform(0.01, 0.13)
        self.life = random.uniform(0.55, 0.92) if big else random.uniform(0.32, 0.70)
        self.shape, self.turn, self.spin = random.choice(PUFFS), random.uniform(0, 360), random.uniform(-50, 50)

    def at(self, time):
        t = (time - self.start) / self.life
        if not 0.0 <= t < 1.0:
            return None
        far = self.reach * ease(t * 1.5)
        size = self.size * (0.35 + 0.65 * ease(t * 4.0)) * (1.0 + 0.45 * t)
        heat = max(0.0, 1.05 - t * 1.5 - far * 0.011)
        solid = (1.0 - max(0.0, t - 0.25) / 0.75) ** 1.3 * (0.94 if heat > 0.2 else 0.70)
        return heat, WIDTH / 2 + self.dx * far, HEIGHT / 2 + self.dy * far - 2.5 * t * t, size, solid


def stamp(frame, shape, color, x, y, radius, solid):
    size = max(2, int(radius * 2 * BIG))
    mask = shape.resize((size, size), Image.BILINEAR).point(lambda value: int(value * max(0.0, min(1.0, solid))))
    layer = Image.new("RGBA", frame.size, color + (0,))
    layer.paste(color + (255,), (0, 0) + frame.size)
    alpha = Image.new("L", frame.size)
    alpha.paste(mask, (int(x * BIG - size / 2), int(y * BIG - size / 2)))
    layer.putalpha(alpha)
    frame.alpha_composite(layer)


def draw(index, puffs, sparks):
    time = index / (FRAMES - 1)
    frame = Image.new("RGBA", (WIDTH * BIG, HEIGHT * BIG), (255, 190, 110, 0))
    alive = sorted((state + (puff,) for puff in puffs for state in [puff.at(time)] if state), key=lambda state: state[0])
    for heat, x, y, size, solid, puff in alive:
        stamp(frame, puff.shape.rotate(puff.turn + puff.spin * time), heat_color(heat), x, y, size, solid)

    if time < 0.30:
        t = time / 0.30
        ring = Image.new("L", frame.size)
        reach = 23.0 * ease(t)
        ImageDraw.Draw(ring).ellipse([BIG * v for v in (WIDTH / 2 - reach, HEIGHT / 2 - reach * 0.82, WIDTH / 2 + reach, HEIGHT / 2 + reach * 0.82)],
            outline=int(170 * (1.0 - t) ** 1.5), width=int(BIG * 1.3))
        layer = Image.new("RGBA", frame.size, (255, 214, 150, 0))
        layer.putalpha(ring)
        frame.alpha_composite(layer)
    if time < 0.20:
        t = time / 0.20
        stamp(frame, GLOW, (255, 250, 232), WIDTH / 2, HEIGHT / 2, 4.0 + 13.0 * ease(t * 2.5), (1.0 - t) ** 0.9)

    pen = ImageDraw.Draw(frame)
    for angle, reach, life, thick in sparks:
        t = time / life
        if t >= 1.0:
            continue
        head, tail = reach * ease(t), reach * ease(t - 0.10)
        points = [(BIG * (WIDTH / 2 + math.cos(angle) * d), BIG * (HEIGHT / 2 + math.sin(angle) * d * 0.82 + 3.0 * t * t * BIG / 6)) for d in (tail, head)]
        pen.line(points, fill=heat_color(1.0 - t * 0.7) + (int(255 * (1.0 - t) ** 0.7),), width=max(1, int(thick * BIG * (1.0 - t * 0.6))))

    # Smaller, with the colours weighed by how solid they are, so that edges don't darken.
    red, green, blue, alpha = frame.split()
    solid = [ImageChops.multiply(channel, alpha).resize((WIDTH, HEIGHT), Image.BOX) for channel in (red, green, blue)]
    alpha = alpha.resize((WIDTH, HEIGHT), Image.BOX)
    out = Image.new("RGBA", (WIDTH, HEIGHT))
    pixels, a = out.load(), alpha.load()
    channels = [channel.load() for channel in solid]
    for y in range(HEIGHT):
        for x in range(WIDTH):
            if a[x, y]:
                pixels[x, y] = tuple(min(255, channel[x, y] * 255 // a[x, y]) for channel in channels) + (a[x, y],)
    return out


if __name__ == "__main__":
    folder = os.path.join(HERE, "fx", "explosion")
    os.makedirs(folder, exist_ok=True)
    puffs = [Puff(True) for _ in range(26)] + [Puff(False) for _ in range(34)]
    sparks = [(random.uniform(0, math.tau), random.uniform(16, 29), random.uniform(0.18, 0.46), random.uniform(0.5, 1.0)) for _ in range(20)]
    for index in range(FRAMES):
        draw(index, puffs, sparks).save(os.path.join(folder, f"explosion1_{index + 1:04d}.png"), optimize=True)
