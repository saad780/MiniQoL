"""Draws the Dialogue window's art into src/MiniQoL/Media/Dialogue/.

    python tools/draw_dialogue_media.py

Parchment.tga  256x256, 32-bit: warm tan paper with soft mottling, fine grain, a few
               fibres and darker, slightly burnt edges. Stretched over the
               window's body, so it is drawn smooth rather than tiled.
Divider.tga    256x32, 32-bit white with alpha: a rule that fades out at both
               ends with a small diamond in the middle. Tinted in game.
Check.tga      32x32, 32-bit white with alpha: a check mark for the chosen
               quest reward. Tinted in game.

Seeded, so running it again draws the same files.
"""
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "src" / "MiniQoL" / "Media" / "Dialogue"


def write_tga(path, rgba):
    """Uncompressed 32-bit TGA, rows stored bottom-up like the other Media art."""
    height, width, _ = rgba.shape
    header = bytearray(18)
    header[2] = 2  # uncompressed true colour
    header[12:14] = width.to_bytes(2, "little")
    header[14:16] = height.to_bytes(2, "little")
    header[16] = 32
    header[17] = 0x08  # 8 alpha bits, bottom-left origin
    bgra = rgba[::-1, :, [2, 1, 0, 3]].astype(np.uint8)
    path.write_bytes(bytes(header) + bgra.tobytes())


def blur(field, radius):
    """Separable box blur, applied three times (close to a gaussian), wrapping."""
    for _ in range(3):
        for axis in (0, 1):
            acc = np.zeros_like(field)
            for offset in range(-radius, radius + 1):
                acc += np.roll(field, offset, axis=axis)
            field = acc / (2 * radius + 1)
    return field


def normalise(field):
    field = field - field.min()
    return field / max(field.max(), 1e-9)


def parchment(size=256, seed=7):
    rng = np.random.default_rng(seed)
    # Large stains and mottling, then medium cloudiness, then grain.
    stains = normalise(blur(rng.standard_normal((size, size)), 22))
    clouds = normalise(blur(rng.standard_normal((size, size)), 6))
    grain = rng.standard_normal((size, size)) * 0.5
    grain = blur(grain, 1) * 0.6 + grain * 0.4

    # Fibres: short faint strokes running mostly left to right.
    fibres = np.zeros((size, size))
    for _ in range(140):
        x, y = rng.uniform(0, size, 2)
        length = rng.uniform(8, 30)
        angle = rng.normal(0, 0.35)
        for step in np.linspace(0, length, int(length * 2)):
            px = int(x + np.cos(angle) * step) % size
            py = int(y + np.sin(angle) * step) % size
            fibres[py, px] += 1
    fibres = blur(fibres, 1)
    fibres = fibres / max(fibres.max(), 1e-9)

    yy, xx = np.mgrid[0:size, 0:size] / (size - 1)
    # Distance to the nearest edge, 0 at the edge and 0.5 in the middle; the
    # edge band is roughened so the darkening is not a clean rectangle.
    edge = np.minimum.reduce([xx, 1 - xx, yy, 1 - yy])
    edge = edge + (clouds - 0.5) * 0.035
    burn = np.clip(1 - edge / 0.16, 0, 1) ** 2.2

    light = (
        1.0
        - 0.15 * stains
        - 0.07 * clouds
        + 0.022 * grain
        - 0.05 * fibres
        - 0.36 * burn
    )
    # Warm tan paper, about the game's own quest parchment (a paler cream
    # read as white), shading toward umber where it darkens.
    paper = np.array([0.97, 0.76, 0.48])
    umber = np.array([0.52, 0.29, 0.10])
    mix = np.clip(1 - light, 0, 1)[..., None]
    colour = paper * (1 - mix * 0.9) + umber * mix * 0.9 * 0.55
    colour = colour * np.clip(light, 0, 1.05)[..., None] ** 0.35
    rgb = np.clip(colour * 255, 0, 255)
    alpha = np.full((size, size, 1), 255.0)
    return np.concatenate([rgb, alpha], axis=2)


def divider(width=256, height=32):
    yy, xx = np.mgrid[0:height, 0:width].astype(float)
    cx, cy = (width - 1) / 2, (height - 1) / 2
    # A hairline rule, 1.4 px, fading out toward both ends.
    along = np.abs(xx - cx) / cx
    fade = np.clip(1 - along, 0, 1) ** 1.3
    rule = np.clip(1.2 - np.abs(yy - cy) / 0.7, 0, 1) * fade
    # A diamond in the middle: |dx| + |dy| <= r, with a soft rim.
    diamond_r = 6.0
    d = np.abs(xx - cx) + np.abs(yy - cy)
    diamond = np.clip(diamond_r + 0.6 - d, 0, 1)
    # Small dots either side of the diamond.
    dots = np.zeros_like(xx)
    for offset in (-14.0, 14.0):
        dist = np.hypot(xx - (cx + offset), yy - cy)
        dots = np.maximum(dots, np.clip(2.2 - dist, 0, 1))
    # Keep the rule from running through the diamond's gap and dots.
    gap = np.clip((np.abs(xx - cx) - 18) / 3, 0, 1)
    alpha = np.maximum.reduce([rule * gap, diamond, dots])
    rgba = np.zeros((height, width, 4))
    rgba[..., :3] = 255
    rgba[..., 3] = np.clip(alpha, 0, 1) * 255
    return rgba


def check(size=32, width=2.6):
    """A check mark: two strokes of even width with soft edges."""
    yy, xx = np.mgrid[0:size, 0:size].astype(float) + 0.5
    points = [(7.5, 16.5), (13.5, 22.5), (25.0, 9.5)]
    dist = np.full((size, size), 1e9)
    for (x1, y1), (x2, y2) in zip(points, points[1:]):
        dx, dy = x2 - x1, y2 - y1
        t = np.clip(((xx - x1) * dx + (yy - y1) * dy) / (dx * dx + dy * dy), 0, 1)
        dist = np.minimum(dist, np.hypot(xx - (x1 + t * dx), yy - (y1 + t * dy)))
    rgba = np.zeros((size, size, 4))
    rgba[..., :3] = 255
    rgba[..., 3] = np.clip(width + 0.5 - dist, 0, 1) * 255
    return rgba


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    write_tga(OUT / "Parchment.tga", parchment())
    write_tga(OUT / "Divider.tga", divider())
    write_tga(OUT / "Check.tga", check())
    for name in ("Parchment.tga", "Divider.tga", "Check.tga"):
        print(OUT / name, (OUT / name).stat().st_size, "bytes")


if __name__ == "__main__":
    main()
