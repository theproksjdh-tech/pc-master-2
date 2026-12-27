"""CPU coolers. Base contact face: flat, facing -Z, at z = COOL_FACE (the paste shader relies on it);
screw heads at SOCKET +- SCREW_OFF, z ~ SCREW_Z (the repaste screw circles are drawn there)."""
import math

import spec as S

VARIANTS = {
    "cool_stock_intel": {"kind": "intel"},
    "cool_stock_amd": {"kind": "amd"},
    "cool_tower_silver": {"kind": "tower", "fins": "#cfd5de", "cap": "#c9ced8", "blade": "#2b2f3a",
                          "accent": "#19c3c9", "frame": "#22252e"},
    "cool_tower_black": {"kind": "tower", "fins": "#4a505e", "cap": "#262a34", "blade": "#3a3f4b",
                         "accent": "#e8453c", "frame": "#1b1e26"},
    "cool_tower_blue": {"kind": "tower", "fins": "#cfd5de", "cap": "#2b6de0", "blade": "#2b6de0",
                        "accent": "#7fd4ff", "frame": "#1b1e26"},
    "cool_tower_white": {"kind": "tower", "fins": "#e9ecf2", "cap": "#f4f6fa", "blade": "#f4f6fa",
                         "accent": "#54c7ff", "frame": "#dfe3ec"},
    "cool_dual_brown": {"kind": "dual", "fins": "#cfd5de", "cap": "#c9ced8", "blade": "#8a5236",
                        "accent": "#5e3624", "frame": "#dcc6a6"},
    "cool_dual_black": {"kind": "dual", "fins": "#4a505e", "cap": "#262a34", "blade": "#2a2e38",
                        "accent": "#e2b13c", "frame": "#1b1e26"},
    "cool_dual_silver": {"kind": "dual", "fins": "#cfd5de", "cap": "#c9ced8", "blade": "#3a3f4b",
                         "accent": "#7b8494", "frame": "#262a34"},
    "cool_aio240_black": {"kind": "aio", "rad": 240, "body": "#1d2029", "blade": "#3b4150",
                          "frame": "#171a21", "glow": "#35d6ff"},
    "cool_aio240_white": {"kind": "aio", "rad": 240, "body": "#eceef3", "blade": "#dfe3ea",
                          "frame": "#f4f6fa", "glow": "#ff5fd2"},
    "cool_aio360_black": {"kind": "aio", "rad": 360, "body": "#1d2029", "blade": "#3b4150",
                          "frame": "#171a21", "glow": "#9a6bff"},
    "cool_aio360_white": {"kind": "aio", "rad": 360, "body": "#eceef3", "blade": "#dfe3ea",
                          "frame": "#f4f6fa", "glow": "#35d6ff"},
}

COPPER = "#d9854f"
NICKEL = "#d5d9e0"
FACE = S.COOL_FACE


def screws(k, head="#e4e7ee", shaft=True, spring=False, z=S.SCREW_Z, slot=True):
    """Four screws through the board at the mounting holes (in socket-centred case coords)."""
    o = S.SCREW_OFF
    for sx in (-o, o):
        for sy in (-o, o):
            if shaft:
                k.disc(0.0022, z - (S.MB_Z - 0.003), (sx, sy, (z + S.MB_Z - 0.003) / 2), "#aab1bd", "alu",
                       seg=8)
            if spring:
                k.helix(0.0034, 0.0007, 4, z - FACE - 0.004, (sx, sy, FACE + 0.001), "#8d95a3", "alu",
                        seg=5, steps_per_turn=9)
            k.disc(0.0046, 0.0028, (sx, sy, z - 0.0006), head, "alu", seg=14, bevel=0.0006)
            if slot:
                k.boxes([((sx, sy, z + 0.0009), (0.0056, 0.0011, 0.0006)),
                         ((sx, sy, z + 0.0009), (0.0011, 0.0056, 0.0006))], "#4a5060")


def bent_fins(k, n, r0, r1, z0, z1, bend, th, color, kind="alu"):
    """Thin curved radial fins (Intel stock cooler)."""
    verts, faces = [], []
    seg = 4
    for f in range(n):
        base = len(verts)
        for i in range(seg + 1):
            t = i / seg
            r = r0 + (r1 - r0) * t
            a = f * 2 * math.pi / n + bend * t * t
            da = th / 2 / r
            for aa in (a - da, a + da):
                for z in (z0, z1 - (z1 - z0) * 0.1 * t):
                    verts.append((r * math.cos(aa), r * math.sin(aa), z))
        for i in range(seg):
            p, q = base + i * 4, base + (i + 1) * 4
            # verts per step: 0 (a-, z0) 1 (a-, z1) 2 (a+, z0) 3 (a+, z1)
            faces += [(p, p + 1, q + 1, q), (p + 2, q + 2, q + 3, p + 3), (p + 1, p + 3, q + 3, q + 1),
                      (p, q, q + 2, p + 2)]
        faces.append((base + seg * 4, base + seg * 4 + 1, base + seg * 4 + 3, base + seg * 4 + 2))
    k.mesh(verts, faces, color, kind, smooth=False, wn=False)


def stock_intel(k):
    with k.node("body"):
        with k.case(), k.place((S.SX, S.SY, 0)):
            k.disc(0.0205, 0.012, (0, 0, FACE + 0.006), COPPER, "alu", seg=28, bevel=0.0008)
            k.disc(0.022, 0.017, (0, 0, FACE + 0.0155), NICKEL, "alu", seg=28, bevel=0.0008)
            bent_fins(k, 38, 0.0205, 0.0445, FACE + 0.003, FACE + 0.024, 0.45, 0.0011, "#c3cad6")
            z = FACE + 0.032
            k.ring(0.0472, 0.0445, 0.012, (0, 0, z - 0.001), "#1c1f27", "satin", seg=40, bevel=0.0007)
            o = S.SCREW_OFF
            for sx in (-1, 1):
                for sy in (-1, 1):
                    ang = math.degrees(math.atan2(sy, sx))
                    k.box((0.012, 0.007, 0.004), (sx * 0.0345, sy * 0.0345, FACE + 0.0265), "#1c1f27", "satin",
                          r=0.001, seg=1, rot=(0, 0, ang))
                    k.disc(0.0048, FACE + 0.0285 - (S.MB_Z - 0.0035),
                           (sx * o, sy * o, (FACE + 0.0285 + S.MB_Z - 0.0035) / 2), "#20232c", "satin", seg=12)
                    k.disc(0.0052, 0.005, (sx * o, sy * o, S.SCREW_Z - 0.0006), "#eef0f4", "gloss", seg=14,
                           bevel=0.001)
                    k.boxes([((sx * o, sy * o, S.SCREW_Z + 0.0021), (0.0062, 0.0014, 0.0006))], "#3b4150")
        with k.case(), k.place((S.SX, S.SY, 0)):
            # hub struts
            for a in (0, 90, 180, 270):
                k.box((0.03, 0.0022, 0.0016), (math.cos(math.radians(a)) * 0.031, math.sin(math.radians(a)) * 0.031,
                                               FACE + 0.0255), "#1c1f27", r=0.0, rot=(0, 0, a), smooth=False,
                      wn=False)
    with k.case():
        with k.spinner("FAN_1", (S.SX, S.SY, FACE + 0.0325), "z"):
            k.rotor(0.0165, 0.0430, 7, 0.011, "#262a35", "#20232c", cap="#1878d8", width=0.68)
            k.text("intel", 0.0085, (0, 0.0004, 0.0057), "#ffffff", depth=0.0001)


def stock_amd(k):
    with k.node("body"):
        with k.case(), k.place((S.SX, S.SY, 0)):
            k.slab(-0.0215, 0.0215, -0.0215, 0.0215, FACE, FACE + 0.007, NICKEL, "alu", r=0.0006)
            k.disc(0.019, 0.016, (0, 0, FACE + 0.013), "#c3cad6", "alu", seg=24)
            fins = []
            for i in range(19):
                y = -0.0378 + i * 0.0042
                half = math.sqrt(max(0.0001, 0.046 ** 2 - y ** 2))
                half = min(half, 0.040)
                fins.append(((0, y, FACE + 0.0135), (half * 2, 0.0011, 0.017)))
            k.boxes(fins, "#c9d0db", "alu")
            k.ring(0.0462, 0.0425, 0.014, (0, 0, FACE + 0.0295), "#1b1e26", "satin", seg=44, bevel=0.0008)
            k.torus(0.0444, 0.0007, (0, 0, FACE + 0.0368), "#ff7a1a", "gloss", seg=44, rseg=6)
            for a in (45, 135, 225, 315):
                k.box((0.03, 0.0026, 0.0016), (math.cos(math.radians(a)) * 0.029, math.sin(math.radians(a)) * 0.029,
                                               FACE + 0.0232), "#1b1e26", r=0.0, rot=(0, 0, a), smooth=False,
                      wn=False)
            screws(k, spring=True)
    with k.case():
        with k.spinner("FAN_1", (S.SX, S.SY, FACE + 0.0305), "z"):
            k.rotor(0.0170, 0.0412, 7, 0.011, "#2a2e39", "#1d2029", cap="#111318", width=0.70)
            k.text("AMD", 0.0080, (0, 0.0002, 0.0057), "#ff8a2a", depth=0.0001)


def u_pipe(k, pts, r=0.0031):
    k.tube(pts, r, COPPER, "alu", seg=8, samples=5)


def base_block(k):
    k.slab(-0.022, 0.022, -0.022, 0.022, FACE, FACE + 0.0055, COPPER, "alu", r=0.0004)
    k.slab(-0.020, 0.020, -0.024, 0.024, FACE + 0.0055, FACE + 0.012, NICKEL, "alu", r=0.0012, seg=2)


def mount_bars(k):
    o = S.SCREW_OFF
    for sy in (-o, o):
        k.slab(-0.042, 0.042, sy - 0.005, sy + 0.005, FACE + 0.009, FACE + 0.0125, "#9aa2b0", "alu", r=0.001)
    k.slab(-0.007, 0.007, -o, o, FACE + 0.012, FACE + 0.0145, "#9aa2b0", "alu", r=0.0008)
    screws(k)


def fin_stack(k, x0, x1, hy, z0, z1, color, cap, accent, pitch=0.0043):
    n = int((z1 - z0) / pitch)
    fins = []
    for i in range(n):
        z = z0 + (i + 0.5) * pitch
        fins.append((((x0 + x1) / 2, 0, z), (x1 - x0, hy * 2, 0.0007)))
    k.boxes(fins, color, "alu")
    k.slab(x0 - 0.001, x1 + 0.001, -hy - 0.001, hy + 0.001, z1, z1 + 0.0032, cap, "satin", r=0.0014, seg=2)
    k.slab(x0 + 0.006, x1 - 0.006, -0.028, 0.028, z1 + 0.0032, z1 + 0.0040, accent, "gloss", r=0.0004)


def clips(k, x, hy, zs, color="#cfd5de"):
    for sy in (-1, 1):
        for z in zs:
            k.tube([(x - 0.012, sy * (hy - 0.008), z), (x, sy * (hy + 0.0015), z),
                    (x + 0.014, sy * (hy + 0.0005), z)], 0.0007, color, "alu", seg=5, samples=4)


def tower(k, v):
    z0, z1 = FACE + 0.028, FACE + 0.133
    with k.node("body"):
        with k.case(), k.place((S.SX, S.SY, 0)):
            base_block(k)
            mount_bars(k)
            tops = []
            for i, x in enumerate((-0.006, 0.0055, 0.017, 0.0285)):
                bx = -0.012 + i * 0.008
                u_pipe(k, [(x, -0.046, z1 + 0.003), (x, -0.046, FACE + 0.030), (bx, -0.028, FACE + 0.008),
                           (bx, 0.028, FACE + 0.008), (x, 0.046, FACE + 0.030), (x, 0.046, z1 + 0.003)])
                tops += [(x, -0.046), (x, 0.046)]
            fin_stack(k, -0.013, 0.037, 0.0615, z0, z1, v["fins"], v["cap"], v["accent"])
            for x, y in tops:
                k.sphere(0.0034, (x, y, z1 + 0.0032), NICKEL, "alu", scale=(1, 1, 0.8), seg=10, rings=6)
            k.text("PC MASTER", 0.0062, (0.012, 0.0, z1 + 0.0043), "#ffffff", rot=(0, 0, 90), depth=0.0002,
                   max_w=0.05)
            clips(k, -0.015, 0.0615, (z0 + 0.012, z1 - 0.012))
        with k.case():
            zc = (z0 + z1) / 2 + 0.001
            k.fan_frame(0.120, 0.024, v["frame"], (S.SX - 0.0265, S.SY, zc), "-x", accent=v["accent"])
            k.slab(S.SX - 0.0330, S.SX - 0.0200, S.SY - 0.042, S.SY + 0.042, zc + 0.0598, zc + 0.0610, v["accent"],
                   "gloss", r=0.0)
    with k.case():
        with k.spinner("FAN_1", (S.SX - 0.0265, S.SY, (z0 + z1) / 2 + 0.001), "-x"):
            k.rotor(0.021, 0.0535, 9, 0.017, v["blade"], v["frame"], cap=v["accent"], width=0.72)


def dual(k, v):
    z0, z1 = FACE + 0.034, FACE + 0.138
    fans = [(S.SX + 0.0038, 0.015, 0.130, 0.0150), (S.SX - 0.0575, 0.037, 0.130, 0.0245)]
    with k.node("body"):
        with k.case(), k.place((S.SX, S.SY, 0)):
            base_block(k)
            mount_bars(k)
            tops = []
            for i, y in enumerate((-0.050, -0.030, -0.010, 0.010, 0.030, 0.050)):
                xa = 0.022 + (i % 2) * 0.018
                xb = -0.036 + (i % 2) * 0.018
                by = y * 0.36
                u_pipe(k, [(xb, y, z1 + 0.003), (xb, y, FACE + 0.038), (-0.014, by, FACE + 0.008),
                           (0.014, by, FACE + 0.008), (xa, y, FACE + 0.038), (xa, y, z1 + 0.003)], 0.0029)
                tops += [(xa, y), (xb, y)]
            fin_stack(k, 0.0122, 0.0525, 0.0700, z0, z1, v["fins"], v["cap"], v["accent"])
            fin_stack(k, -0.0445, -0.0045, 0.0700, z0, z1, v["fins"], v["cap"], v["accent"])
            for x, y in tops:
                k.sphere(0.0031, (x, y, z1 + 0.0032), NICKEL, "alu", scale=(1, 1, 0.8), seg=8, rings=5)
            clips(k, -0.047, 0.0700, (z0 + 0.02, z1 - 0.012))
        with k.case():
            for x, zc, size, th in fans:
                k.fan_frame(size, th, v["frame"], (x, S.SY, zc), "-x", accent=v["accent"])
                k.slab(x - th * 0.27, x + th * 0.27, S.SY - size * 0.35, S.SY + size * 0.35, zc + size / 2 - 0.0002,
                       zc + size / 2 + 0.001, v["accent"], "gloss", r=0.0)
    for n, (x, zc, size, th) in enumerate(fans):
        with k.case():
            with k.spinner("FAN_%d" % (n + 1), (x, S.SY, zc), "-x"):
                k.rotor(0.022, size * 0.448, 9, th * 0.7, v["blade"], v["accent"], cap=v["frame"], width=0.74)


def aio(k, v):
    glow = v["glow"]
    with k.node("PUMP"):
        with k.case(), k.place((S.SX, S.SY, 0)):
            k.disc(0.0225, 0.006, (0, 0, FACE + 0.003), COPPER, "alu", seg=28, bevel=0.0005)
            k.rbox(0.066, 0.066, 0.030, (0, 0, FACE + 0.021), v["body"], "satin", corner=0.016, r=0.004, seg=2,
                   n=5)
            k.disc(0.0305, 0.007, (0, 0, FACE + 0.039), "#12141a", "gloss", seg=36, bevel=0.0016)
            k.torus(0.0262, 0.0016, (0, 0, FACE + 0.0428), glow, "led", seg=40, rseg=6)
            k.text("PC", 0.012, (0, 0.0062, FACE + 0.0428), "#ffffff", depth=0.0002)
            k.text("MASTER", 0.0075, (0, -0.0062, FACE + 0.0428), "#ffffff", depth=0.0002, max_w=0.04)
            o = S.SCREW_OFF
            for sy in (-o, o):
                k.slab(-0.042, 0.042, sy - 0.0048, sy + 0.0048, FACE + 0.008, FACE + 0.012, "#3b4150", "alu",
                       r=0.001)
            screws(k, head="#2b2f3a", slot=True)
            for sy in (-0.012, 0.012):
                k.disc(0.0085, 0.009, (0.0355, sy, FACE + 0.026), "#2b2f3a", "satin", axis="x", seg=16,
                       bevel=0.001)
                k.disc(0.0072, 0.004, (0.0415, sy, FACE + 0.026), "#aab1bd", "alu", axis="x", seg=16)
    rx0, rx1 = (-0.120, 0.155) if v["rad"] == 240 else (-0.207, 0.187)
    fan_x = [(rx0 + 0.0175) + 0.060 + i * 0.120 for i in range(2 if v["rad"] == 240 else 3)]
    with k.node("TUBES"):
        with k.case():
            # from the pump's rear side up into the radiator's rear end tank (past the last fan)
            tx = rx1 - 0.009
            x_out = S.SX + 0.044
            for sy, zt in ((0.012, 0.012), (-0.012, 0.050)):
                y0 = S.SY + sy
                pts = [(x_out, y0, FACE + 0.026), (x_out + 0.008, y0, FACE + 0.031),
                       (tx + (x_out + 0.016 - tx) * 0.5, y0 + 0.016, zt * 0.5 - 0.016),
                       (tx, 0.414, zt), (tx, 0.442, zt)]
                k.tube(pts, 0.0056, "#171920", "rubber", seg=10, samples=7)
                k.disc(0.0072, 0.006, (tx, 0.4385, zt), "#aab1bd", "alu", axis="y", seg=14)
    with k.node("RAD"):
        with k.case():
            y0, y1, z0, z1 = 0.4415, 0.468, -0.025, 0.095
            k.slab(rx0, rx0 + 0.0175, y0, y1, z0, z1, v["body"], "satin", r=0.004, seg=2)
            k.slab(rx1 - 0.0175, rx1, y0, y1, z0, z1, v["body"], "satin", r=0.004, seg=2)
            for za, zb in ((z0, z0 + 0.008), (z1 - 0.008, z1)):
                k.slab(rx0 + 0.016, rx1 - 0.016, y0, y1, za, zb, v["body"], "satin", r=0.0015)
            k.slab(rx0 + 0.016, rx1 - 0.016, y0 + 0.004, y1 - 0.004, z0 + 0.008, z1 - 0.008, "#3a3f4b", "alu",
                   r=0.0)
            slats = []
            x = rx0 + 0.022
            while x < rx1 - 0.022:
                slats.append(((x, (y0 + y1) / 2, (z0 + z1) / 2), (0.0012, y1 - y0 - 0.004, z1 - z0 - 0.018)))
                x += 0.0062
            k.boxes(slats, "#596073", "alu")
            k.slab(rx0 + 0.04, rx1 - 0.04, y0 + 0.011, y0 + 0.0135, z1, z1 + 0.0008, glow, "gloss", r=0.0)
            k.text("PC MASTER", 0.010, ((rx0 + rx1) / 2, y0 + 0.020, z1 + 0.0008), "#c9ced8", depth=0.0002)
            for x in fan_x:
                k.fan_frame(0.1195, 0.0245, v["frame"], (x, 0.4288, 0.035), "-y", glow=None)
    for n, x in enumerate(fan_x):
        with k.case():
            with k.spinner("FAN_%d" % (n + 1), (x, 0.4283, 0.035), "-y"):
                k.rotor(0.020, 0.0528, 9, 0.016, v["blade"], v["body"], cap=glow, width=0.72)


def build(k, v):
    kind = v["kind"]
    if kind == "intel":
        stock_intel(k)
    elif kind == "amd":
        stock_amd(k)
    elif kind == "tower":
        tower(k, v)
    elif kind == "dual":
        dual(k, v)
    else:
        aio(k, v)
