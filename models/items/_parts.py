"""Parts shared by several props: circuit boards with components, fan blades, a fan."""
import math

from blib import rad

PCB_GREEN = "#1f8a5a"
PCB_DARK = "#14543a"
BLACK_IC = "#1a1f2b"
GOLD = "#f2c14e"
SILVER = "#cfd6e2"
TAN = "#c89b63"


def board(k, w, d, at=(0, 0, 0), color=PCB_GREEN, t=0.0016, corner=0.002, holes=True):
    """A PCB lying flat with its bottom at `at`. Returns the z of the top face."""
    x, y, z = at
    k.rbox(w, d, t, (x, y, z + t * 0.5), color, "gloss", corner=corner)
    top = z + t
    if holes:
        for sx in (-1, 1):
            for sy in (-1, 1):
                k.ring(0.0026, 0.0012, 0.0004, (x + sx * (w * 0.5 - 0.0045), y + sy * (d * 0.5 - 0.0045), top),
                       GOLD, "metal", seg=12, bevel=0.0001)
    return top


def chip(k, w, d, at, h=0.0022, color=BLACK_IC, pins=8, sides="x", label=None, label_size=None):
    """An IC package standing on a board at `at` (its bottom); pins on the two sides along x or y."""
    x, y, z = at
    k.box((w, d, h), (x, y, z + h * 0.55), color, "matte", r=h * 0.18, seg=1)
    k.cyl(min(w, d) * 0.07, 0.0002, (x - w * 0.34, y - d * 0.3, z + h * 1.06), "#6b7280", "matte", seg=10,
          bevel=0.0)
    if pins:
        for i in range(pins):
            f = (i + 0.5) / pins - 0.5
            for s in (-1, 1):
                if sides == "x":
                    k.box((0.0012, d / pins * 0.45, 0.0005), (x + s * (w * 0.5 + 0.0005), y + f * d * 0.9,
                          z + 0.0006), SILVER, "metal", r=0.0, smooth=False, wn=False)
                else:
                    k.box((w / pins * 0.45, 0.0012, 0.0005), (x + f * w * 0.9, y + s * (d * 0.5 + 0.0005),
                          z + 0.0006), SILVER, "metal", r=0.0, smooth=False, wn=False)
    if label:
        k.text(label, label_size or min(w, d) * 0.22, (x, y, z + h * 1.06), "#c3cad8", "matte")


def smd(k, at, kind="c", rot=0, size=0.0028):
    """A tiny chip capacitor ('c') or resistor ('r') with silver ends."""
    x, y, z = at
    l, w = size, size * 0.52
    with k.place((x, y, z), (0, 0, rot)):
        body = TAN if kind == "c" else "#20242e"
        k.box((l * 0.62, w, w * 0.75), (0, 0, w * 0.375), body, "matte", r=0.0, smooth=False, wn=False)
        for s in (-1, 1):
            k.box((l * 0.2, w * 1.04, w * 0.8), (s * l * 0.4, 0, w * 0.4), SILVER, "metal", r=0.0, smooth=False,
                  wn=False)


def electrolytic(k, at, r=0.0035, h=0.008, sleeve="#1f2a44", top="#c7ced9"):
    """An aluminium can capacitor."""
    x, y, z = at
    k.cyl(r, h, (x, y, z + h * 0.5), sleeve, "gloss", seg=20, bevel=r * 0.15, bseg=1)
    k.cyl(r * 0.86, 0.0006, (x, y, z + h + 0.0003), top, "metal", seg=20, bevel=0.0)
    for a in (0, 90):
        k.box((r * 1.3, r * 0.1, 0.0004), (x, y, z + h + 0.0007), "#6b7280", "matte", r=0.0, rot=(0, 0, a),
              smooth=False, wn=False)


def header(k, at, n, pitch=0.0025, axis="x", h=0.006):
    """A row of gold pins on a black plastic strip."""
    x, y, z = at
    for i in range(n):
        o = (i - (n - 1) * 0.5) * pitch
        px, py = (x + o, y) if axis == "x" else (x, y + o)
        k.box((pitch * 0.92, pitch * 0.92, 0.0022), (px, py, z + 0.0011), "#171c28", "matte", r=0.0002, seg=1)
        k.box((0.0007, 0.0007, h), (px, py, z + 0.0022 + h * 0.4), GOLD, "metal", r=0.00015, seg=1)


def traces(k, at, w, d, n=14, color="#3fb581", seed_rng=None):
    """A few decorative copper traces on a board (bent thin strips)."""
    x, y, z = at
    rng = seed_rng or k.rng
    for _ in range(n):
        sx = x + (rng.random() - 0.5) * w * 0.82
        sy = y + (rng.random() - 0.5) * d * 0.82
        l1 = w * (0.06 + rng.random() * 0.18)
        l2 = d * (0.06 + rng.random() * 0.18)
        dx = 1 if rng.random() < 0.5 else -1
        dy = 1 if rng.random() < 0.5 else -1
        ex = max(x - w * 0.45, min(x + w * 0.45, sx + l1 * dx))
        ey = max(y - d * 0.45, min(y + d * 0.45, sy + l2 * dy))
        k.box((abs(ex - sx) + 0.0006, 0.0006, 0.0001), ((sx + ex) * 0.5, sy, z + 0.0001), color, "gloss",
              r=0.0, smooth=False, wn=False)
        k.box((0.0006, abs(ey - sy) + 0.0006, 0.0001), (ex, (sy + ey) * 0.5, z + 0.0001), color, "gloss",
              r=0.0, smooth=False, wn=False)
        k.cyl(0.0007, 0.0003, (ex, ey, z + 0.0002), GOLD, "metal", seg=8, bevel=0.0)


def fan_blade(k, r0, r1, a0, sweep, rise, thick, color, kind="gloss", steps=6, rsteps=4, hook=0.35):
    """One blade of a fan lying around the local Z axis: a twisted, swept sheet from radius r0 to r1.

    The sheet rises by `rise` across its chord (the pitch) and leans forward by `hook` at the tip."""
    top, bot = [], []
    for i in range(rsteps + 1):
        fr = i / rsteps
        r = r0 + (r1 - r0) * fr
        lean = hook * fr * fr
        for j in range(steps + 1):
            fj = j / steps
            a = rad(a0 + sweep * (fj * (1.0 + 0.25 * fr) + lean))
            z = rise * (fj - 0.5) * (0.6 + 0.4 * fr)
            top.append((r * math.cos(a), r * math.sin(a), z + thick * 0.5))
            bot.append((r * math.cos(a), r * math.sin(a), z - thick * 0.5))
    n = len(top)
    cols = steps + 1
    verts = top + bot
    faces = []
    for i in range(rsteps):
        for j in range(steps):
            a = i * cols + j
            faces.append((a, a + 1, a + cols + 1, a + cols))
            faces.append((n + a, n + a + cols, n + a + cols + 1, n + a + 1))
    for j in range(steps):
        a = j
        faces.append((a, n + a, n + a + 1, a + 1))
        b = rsteps * cols + j
        faces.append((b, b + 1, n + b + 1, n + b))
    for i in range(rsteps):
        a = i * cols
        faces.append((a, a + cols, n + a + cols, n + a))
        b = a + steps
        faces.append((b, n + b, n + b + cols, b + cols))
    k.mesh(verts, faces, color, kind, sharp=50, wn=False)


def fan_wheel(k, r_hub, r_tip, blades=9, rise=0.008, thick=0.0012, color="#dfe6f5", hub="#20263a",
              hub_h=0.01, label="#5b5cf0", kind="gloss"):
    """A fan wheel around the local Z axis (the front is +Z): hub with a sticker plus blades."""
    for i in range(blades):
        fan_blade(k, r_hub * 0.9, r_tip, i * 360.0 / blades, 360.0 / blades * 0.72, rise, thick, color, kind)
    k.cyl(r_hub, hub_h, (0, 0, 0), hub, "gloss", seg=28, bevel=hub_h * 0.22)
    k.cyl(r_hub * 0.62, 0.0006, (0, 0, hub_h * 0.5 + 0.0003), label, "gloss", seg=28, bevel=0.0)
    k.cyl(r_hub * 0.2, 0.0008, (0, 0, hub_h * 0.5 + 0.0004), "#ffffff", "gloss", seg=16, bevel=0.0)
