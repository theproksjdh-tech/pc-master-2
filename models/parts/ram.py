"""RAM kits: two modules in slots A2 and B2 (nodes STICK_1, STICK_2) or, for *_x1, one in A2."""
import spec as S

VARIANTS = {
    "ram_plain": {"style": "plain"},
    "ram_black": {"style": "sink", "body": "#2a2e39", "stripe": "#c9ced8"},
    "ram_red": {"style": "sink", "body": "#d8362f", "stripe": "#20232c"},
    "ram_blue": {"style": "sink", "body": "#2b6de0", "stripe": "#e9ecf2"},
    "ram_white": {"style": "sink", "body": "#e9ecf2", "stripe": "#54c7ff"},
    "ram_rgb_black": {"style": "rgb", "body": "#2a2e39", "stripe": "#aab1bd"},
    "ram_rgb_white": {"style": "rgb", "body": "#eef0f5", "stripe": "#c0c6d2"},
}

for n, v in list(VARIANTS.items()):
    VARIANTS[n + "_x1"] = dict(v, sticks=1)

RAINBOW = ("#ff4f6d", "#ffb02e", "#4cff8f", "#35c8ff", "#a96bff")
GOLD = "#f4c150"


def yz_plate(k, pts, x0, x1, color, kind="satin", r=0.0006, seg=1):
    """A polygon given in case (y, z), extruded along x from x0 to x1."""
    with k.place(((x0 + x1) / 2, 0, 0), (0, 90, 0)):
        k.prism([(-z, y) for y, z in pts], x1 - x0, (0, 0, 0), color, kind, r=r, seg=seg)


def stick(k, x, v):
    y0, y1 = S.RAM_Y0 + 0.002, S.RAM_Y1 - 0.002      # inside the slot ends
    yc, L = (y0 + y1) / 2, y1 - y0
    z_in = -0.0765
    k.slab(x - 0.0006, x + 0.0006, y0, y1, z_in, -0.0455, "#1f7d4d", "gloss", r=0.0)
    # gold edge fingers with the key notch
    fingers = []
    y = y0 + 0.004
    while y < y1 - 0.003:
        if abs(y - (yc + 0.006)) > 0.003:
            fingers.append(((x, y, z_in + 0.0022), (0.0015, 0.0012, 0.0036)))
        y += 0.0022
    k.boxes(fingers, GOLD, "alu")
    st = v["style"]
    if st == "plain":
        chips, pads = [], []
        for i in range(8):
            cy = y0 + 0.012 + i * (L - 0.024) / 7
            for s in (-1, 1):
                chips.append(((x + s * 0.0012, cy, -0.0605), (0.0012, 0.0105, 0.0125)))
                pads.append(((x + s * 0.0008, cy, -0.0505), (0.0005, 0.004, 0.0016)))
        k.boxes(chips, "#1a1d27")
        k.boxes(pads, "#c89b63")
        k.slab(x + 0.0018, x + 0.0022, yc - 0.026, yc + 0.026, -0.0655, -0.0545, "#eef0f5", "matte", r=0.0)
        k.boxes([((x + 0.0023, yc - 0.016 + i * 0.004, -0.060), (0.0002, 0.0016, 0.007)) for i in range(9)],
                "#2b2f3a")
        return
    top = -0.0415 if st == "sink" else -0.0425
    outline = [(y0 + 0.001, -0.0712), (y1 - 0.001, -0.0712), (y1 - 0.001, top - 0.006), (y1 - 0.009, top),
               (yc + 0.024, top), (yc + 0.017, top - 0.0042), (yc - 0.017, top - 0.0042), (yc - 0.024, top),
               (y0 + 0.009, top), (y0 + 0.001, top - 0.006)]
    yz_plate(k, outline, x - 0.0034, x + 0.0034, v["body"], "satin", r=0.0007)
    for s in (-1, 1):
        fx = x + s * 0.0036
        for a, b in ((-0.045, -0.018), (0.018, 0.045)):
            yz_plate(k, [(yc + a, -0.0655), (yc + b - 0.006, -0.0655), (yc + b, -0.052), (yc + a + 0.006, -0.052)],
                     fx - 0.0002, fx + 0.0002, v["stripe"], "alu", r=0.0)
        yz_plate(k, [(yc - 0.012, -0.062), (yc + 0.012, -0.062), (yc + 0.012, -0.055), (yc - 0.012, -0.055)],
                 fx - 0.0002, fx + 0.0002, v["stripe"], "satin", r=0.0)
    if st == "rgb":
        z0, z1 = top - 0.0045, top + 0.0062
        seg = (L - 0.014) / len(RAINBOW)
        for i, c in enumerate(RAINBOW):
            a = y0 + 0.007 + i * seg
            k.slab(x - 0.0028, x + 0.0028, a, a + seg, z0, z1, c, "led",
                   r=0.0018 if i in (0, len(RAINBOW) - 1) else 0.0, seg=1)


def build(k, v):
    for i, x in enumerate(S.RAM_USE[:v.get("sticks", 2)]):
        with k.node("STICK_%d" % (i + 1)):
            with k.case():
                stick(k, x, v)
