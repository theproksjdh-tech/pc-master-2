"""Motherboards: ATX / micro-ATX, LGA / AM4 / AM5 sockets, black, blue, white and old green boards.
The layout follows scripts/world_geo.gd (spec.py). Nodes: body, lever, plate (not AM4), latch_t0..3,
latch_b0..3, pcie_latch, m2sink (not on the old green boards) - each pivoted on its hinge."""
import math

import spec as S

STYLES = {
    "black": {"pcb": "#1d2230", "trace": "#2f3950", "sink": "#343b4f", "accent": "#ff4455",
              "slot": "#14161e", "slot2": "#8b93a6", "silk": "#aab3c5"},
    "blue": {"pcb": "#1a2236", "trace": "#2b3a5c", "sink": "#2f3a55", "accent": "#2fa8ff",
             "slot": "#141826", "slot2": "#2fa8ff", "silk": "#aab3c5"},
    "white": {"pcb": "#dfe4ee", "trace": "#c3cbdb", "sink": "#f4f6fa", "accent": "#2fc4ff",
              "slot": "#c9d0dd", "slot2": "#8a93a8", "silk": "#4a5266"},
    "green": {"pcb": "#2a7a4c", "trace": "#3d9363", "sink": "#b7bfcc", "accent": "#f2b72e",
              "slot": "#1d2028", "slot2": "#f2f2f2", "silk": "#e3f2e8"},
}

VARIANTS = {}
for sock, form, style in (
        ("lga", "atx", "black"), ("lga", "atx", "blue"), ("lga", "atx", "white"), ("lga", "atx", "green"),
        ("lga", "matx", "black"), ("lga", "matx", "white"), ("lga", "matx", "green"),
        ("am4", "atx", "black"), ("am4", "atx", "blue"), ("am4", "atx", "white"),
        ("am4", "matx", "black"), ("am4", "matx", "white"), ("am4", "matx", "green"),
        ("am4", "matx", "blue"), ("lga", "matx", "blue"),
        ("am5", "atx", "black"), ("am5", "atx", "white"), ("am5", "matx", "black"), ("am5", "matx", "white")):
    VARIANTS["mb_%s_%s_%s" % (sock, form, style)] = {"socket": sock, "form": form, "style": style}

Z = S.MB_Z
SX, SY = S.SX, S.SY


def socket(k, v, st):
    fam = v["socket"]
    with k.place((SX, SY, 0)):
        if fam == "am4":
            top = S.CPU_Z0_PGA - 0.00005
            k.slab(-0.023, 0.023, -0.024, 0.024, Z, top, "#efe9dc", "gloss", r=0.0012)
            holes = []
            for i in range(10):
                for j in range(10):
                    x, y = (i - 4.5) * 0.0036, (j - 4.5) * 0.0036
                    if abs(x) > 0.005 or abs(y) > 0.005:
                        holes.append(((x, y, top), (0.0011, 0.0011, 0.0003)))
            k.boxes(holes, "#8d8574")
            for sy in (-1, 1):
                k.slab(-0.027, 0.027, sy * 0.029 - 0.005, sy * 0.029 + 0.005, Z, Z + 0.007, "#20232c", "satin",
                       r=0.0012)
            key_z = top
        else:
            base = S.CPU_Z0_LGA - 0.0002
            k.slab(-0.0188, 0.0188, -0.0188, 0.0188, Z, base, "#1b1d24", "matte", r=0.0)
            dots = [((i * 0.0038 - 0.0152, j * 0.0038 - 0.0152, base), (0.0017, 0.0017, 0.0003))
                    for i in range(9) for j in range(9) if abs(i - 4) > 0 or abs(j - 4) > 0]
            k.boxes(dots, "#f4c150", "alu")
            for a, b, c, d in ((-0.0232, 0.0232, 0.0192, 0.0232), (-0.0232, 0.0232, -0.0232, -0.0192),
                               (-0.0232, -0.0192, -0.0192, 0.0192), (0.0192, 0.0232, -0.0192, 0.0192)):
                k.slab(a, b, c, d, Z, S.CPU_Z0_LGA + 0.0008, "#22252e", "satin", r=0.0007)
            frame = "#cfd4de" if fam == "lga" else "#8b93a3"
            zf = S.CPU_Z0_LGA + 0.0013
            for a, b, c, d in ((-0.026, 0.026, 0.0196, 0.0262), (-0.026, 0.026, -0.0262, -0.0196),
                               (-0.026, -0.0196, -0.0196, 0.0196), (0.0196, 0.026, -0.0196, 0.0196)):
                k.slab(a, b, c, d, zf - 0.0006, zf + 0.0006, frame, "alu", r=0.0004)
            k.discs([(sx * 0.0228, -0.023, zf + 0.0008) for sx in (-1, 1)], 0.0022, 0.0012, "#8d95a3", "alu")
            key_z = zf + 0.0006
        # corner triangle: the key the CPU has to match
        k.plate([(-0.0232, -0.0236), (-0.0180, -0.0236), (-0.0232, -0.0184)], key_z, key_z + 0.0005,
                "#ffd23f", "gloss", r=0.0)
        # cooler mounting holes
        for sx in (-1, 1):
            for sy in (-1, 1):
                at = (sx * S.SCREW_OFF, sy * S.SCREW_OFF, Z + 0.0002)
                k.disc(0.0040, 0.0004, at, "#d5d9e0", "alu")
                k.disc(0.0022, 0.0004, (at[0], at[1], Z + 0.0003), "#07080b")


def lever(k):
    """Socket lever, hinged at the bottom; the game swings it open around X."""
    px, py, pz = S.LEVER_PIVOT
    with k.group("lever", pivot=S.LEVER_PIVOT):
        k.tube([(px, py, pz + 0.002), (px, py + 0.047, pz + 0.002), (px + 0.0025, py + 0.050, pz + 0.002),
                (px + 0.010, py + 0.050, pz + 0.002)], 0.0013, "#d5dbe4", "chrome", seg=8, samples=3)
        k.disc(0.0028, 0.008, (px - 0.002, py, pz), "#aab1bd", "alu", axis="x", seg=10)


def load_plate(k):
    """LGA / AM5 load plate, hinged at the top."""
    px, py, pz = S.PLATE_PIVOT
    z0, z1 = pz + 0.0008, pz + 0.0022
    steel = "#b9c0cb"
    with k.group("plate", pivot=S.PLATE_PIVOT):
        for cx, cy, w, h in ((0.0, -0.002, 0.050, 0.006), (0.0, -0.052, 0.050, 0.006),
                             (-0.023, -0.027, 0.0055, 0.044), (0.023, -0.027, 0.0055, 0.044)):
            k.slab(px + cx - w / 2, px + cx + w / 2, py + cy - h / 2, py + cy + h / 2, z0, z1, steel, "alu",
                   r=0.0005)
        k.slab(px - 0.006, px + 0.006, py - 0.059, py - 0.054, z0, z1, "#8d95a3", "alu", r=0.0005)
        k.disc(0.0022, 0.040, (px, py + 0.001, pz + 0.001), "#8d95a3", "alu", axis="x", seg=10)


def heatsinks(k, v, st):
    # VRM block between the socket and the IO, with grooves
    k.slab(0.146, 0.163, 0.332, 0.428, Z, Z + 0.021, st["sink"], "satin", r=0.0022, seg=2)
    k.boxes([((0.1495 + i * 0.0052, 0.380, Z + 0.0235), (0.0028, 0.090, 0.006)) for i in range(3)], st["sink"],
            "satin")
    k.slab(0.1475, 0.1615, 0.350, 0.357, Z + 0.0265, Z + 0.0273, st["accent"], "gloss", r=0.0)
    # top VRM block
    k.slab(0.073, 0.130, 0.4135, 0.4335, Z, Z + 0.019, st["sink"], "satin", r=0.0022, seg=2)
    k.boxes([((0.1015, 0.4172 + i * 0.0062, Z + 0.021), (0.052, 0.0030, 0.005)) for i in range(3)], st["sink"],
            "satin")
    # chokes and solid capacitors
    for x, y in [(0.0765 + i * 0.0100, 0.4030) for i in range(5)] + [(0.1385, 0.342 + i * 0.0140)
                                                                     for i in range(6)]:
        k.slab(x - 0.0045, x + 0.0045, y - 0.0045, y + 0.0045, Z, Z + 0.0060, "#59606f", "satin", r=0.001)
    for x, y in [(0.0800 + i * 0.0085, 0.4385) for i in range(7)] + [(0.0690, 0.336 + i * 0.0140) for i in
                                                                     range(3)]:
        k.disc(0.0030, 0.0062, (x, y, Z + 0.0031), "#d5d9e0", "alu", seg=12, bevel=0.0004)
        k.disc(0.0022, 0.0004, (x, y, Z + 0.0064), st["accent"], "gloss", seg=10)


def io_block(k, v, st):
    # armoured cover over the rear IO
    k.plate([(0.168, 0.326), (0.198, 0.326), (0.198, 0.431), (0.1745, 0.431), (0.168, 0.423)], Z, Z + 0.030,
            st["sink"], "satin", r=0.0022, seg=2)
    k.plate([(0.170, 0.334), (0.196, 0.360), (0.196, 0.370), (0.170, 0.344)], Z + 0.030, Z + 0.0308,
            st["accent"], "gloss", r=0.0)
    k.plate([(0.170, 0.348), (0.196, 0.374), (0.196, 0.378), (0.170, 0.352)], Z + 0.030, Z + 0.0308,
            st["accent"], "gloss", r=0.0)
    k.text("PCM", 0.009, (0.183, 0.405, Z + 0.0308), st["silk"], rot=(0, 0, 90), depth=0.0003)
    # ports facing the rear panel
    y = 0.332
    for kind, h in (("usb3", 0.016), ("usb", 0.016), ("video", 0.018), ("lan", 0.019), ("usb3", 0.016),
                    ("usbc", 0.010), ("usb", 0.015)):
        k.slab(0.194, 0.2115, y, y + h - 0.0015, Z, Z + 0.015 if kind != "usbc" else Z + 0.008, "#c9ced8",
               "alu", r=0.001)
        inner = {"usb3": "#2f7ce8", "usb": "#20232c", "video": "#20232c", "lan": "#f4c150", "usbc": "#11131a"}
        k.slab(0.2113, 0.2122, y + 0.002, y + h - 0.0035, Z + 0.003, Z + 0.012 if kind != "usbc" else Z + 0.006,
               inner[kind], "gloss", r=0.0)
        y += h
    # audio jacks below the cover
    for i, c in enumerate(("#4cd964", "#ff77aa", "#4aa8ff", "#f2b72e", "#20232c")):
        yy = 0.2560 + i * 0.0104
        k.slab(0.186, 0.2095, yy - 0.0047, yy + 0.0047, Z, Z + 0.009, "#20232c", "satin", r=0.0008)
        k.disc(0.0042, 0.003, (0.2108, yy, Z + 0.0048), c, "gloss", axis="x", seg=14)
        k.disc(0.0019, 0.0006, (0.2124, yy, Z + 0.0048), "#0b0c10", axis="x", seg=10)


def memory(k, v, st):
    y0, y1 = S.RAM_Y0 + 0.0005, S.RAM_Y1 - 0.0005
    for i, x in enumerate(S.RAM_X):
        c = st["slot2"] if i in (1, 3) else st["slot"]
        k.slab(x - 0.0038, x + 0.0038, y0, y1, Z, Z + 0.0030, c, "satin", r=0.0006)
        low = 0.318 if i == 0 else y0
        for s in (-1, 1):
            k.slab(x + s * 0.0033 - 0.0005, x + s * 0.0033 + 0.0005, low, y1, Z, Z + 0.0068, c, "satin", r=0.0)
            if i == 0:
                k.slab(x + s * 0.0033 - 0.0005, x + s * 0.0033 + 0.0005, y0, low, Z, Z + 0.0040, c, "satin", r=0.0)
        for a, b in ((y0 - 0.0001, y0 + 0.0014), (y1 - 0.0014, y1 + 0.0001)):
            k.slab(x - 0.0038, x + 0.0038, a, b, Z, Z + (0.0040 if i == 0 and a < 0.35 else 0.0069), c, "satin",
                   r=0.0)


def ram_latches(k, v, st):
    """latch_t0..3 / latch_b0..3, hinged at the slot ends (the game tilts them around X)."""
    col = "#e8ebf0" if v["style"] != "white" else "#8a93a8"
    for i, x in enumerate(S.RAM_X):
        for top in (True, False):
            d = 1.0 if top else -1.0
            y = S.RAM_Y1 if top else S.RAM_Y0
            with k.group("latch_%s%d" % ("t" if top else "b", i), pivot=(x, y, Z + 0.006)):
                lo, hi = sorted((y - d * 0.0004, y + d * 0.0044))
                k.slab(x - 0.0030, x + 0.0030, lo, hi, Z + 0.001, Z + 0.0135, col, "satin", r=0.0009)
                lo, hi = sorted((y + d * 0.0010, y + d * 0.0095))
                k.slab(x - 0.0030, x + 0.0030, lo, hi, Z + 0.0125, Z + 0.0175, col, "satin", r=0.0012)


def pcie_slot(k, st, y, x0, x1, armour, latch=True):
    body = "#c9ced8" if armour else st["slot"]
    kind = "alu" if armour else "satin"
    k.slab(x0, x1, y - 0.0040, y + 0.0040, Z, Z + 0.0042, st["slot"], "satin", r=0.0006)
    for s in (-1, 1):
        k.slab(x0, x1, y + s * 0.0032 - 0.0008, y + s * 0.0032 + 0.0008, Z, Z + 0.0108, body, kind, r=0.0)
    k.slab(x1 - 0.003, x1, y - 0.0040, y + 0.0040, Z, Z + 0.0108, body, kind, r=0.0005)
    if latch:
        k.slab(x0 - 0.007, x0 - 0.001, y - 0.0044, y + 0.0044, Z, Z + 0.010, st["slot"], "satin", r=0.0014)


def pcie_latch(k, st):
    px, py, pz = S.PCIE_LATCH
    with k.group("pcie_latch", pivot=S.PCIE_LATCH):
        k.slab(px - 0.0050, px + 0.0050, py - 0.0040, py + 0.0040, pz - 0.0010, pz + 0.0042, st["accent"],
               "satin", r=0.0014)
        k.slab(px - 0.0068, px - 0.0012, py - 0.0118, py - 0.0020, pz + 0.0030, pz + 0.0068, st["accent"],
               "satin", r=0.0012)


def m2sink(k, st):
    mx, my = S.M2
    with k.group("m2sink", pivot=(mx, my, Z + 0.010)):
        k.plate([(mx - 0.036, my - 0.0112), (mx + 0.041, my - 0.0112), (mx + 0.041, my + 0.0112),
                 (mx - 0.040, my + 0.0112), (mx - 0.040, my - 0.0022), (mx - 0.036, my - 0.0022)],
                Z + 0.0081, Z + 0.0120, st["sink"], "satin", r=0.0012, seg=2)
        k.boxes([((mx + 0.001, my - 0.0072 + i * 0.0048, Z + 0.0126), (0.064, 0.0022, 0.0018)) for i in range(4)],
                st["sink"], "satin")
        k.slab(mx - 0.020, mx + 0.012, my - 0.0016, my + 0.0016, Z + 0.0134, Z + 0.0139, st["accent"], "gloss",
               r=0.0)
        k.disc(0.0032, 0.0022, (mx - 0.036, my, Z + 0.0128), "#d5d9e0", "alu", seg=14, bevel=0.0004)
        k.boxes([((mx - 0.036, my, Z + 0.0140), (0.0042, 0.0008, 0.0004)),
                 ((mx - 0.036, my, Z + 0.0140), (0.0008, 0.0042, 0.0004))], "#4a5060")


def header_pins(k, x, y, nx, ny, base="#14161e", pitch=0.0028):
    k.slab(x - nx * pitch / 2, x + nx * pitch / 2, y - ny * pitch / 2, y + ny * pitch / 2, Z, Z + 0.003, base,
           "satin", r=0.0004)
    k.boxes([((x + (i - (nx - 1) / 2) * pitch, y + (j - (ny - 1) / 2) * pitch, Z + 0.0062),
              (0.0007, 0.0007, 0.0064)) for i in range(nx) for j in range(ny)], "#f4c150", "alu")


def connectors(k, v, st):
    atx = v["form"] == "atx"
    y0 = S.board_outline(v["form"])[2]
    # 24 pin
    ax, ay = S.ATX_PLUG
    k.slab(ax - 0.0078, ax + 0.0062, ay - 0.028, ay + 0.028, Z, Z + 0.014, st["slot"], "satin", r=0.0008)
    k.boxes([((ax - 0.0040 + i * 0.0052, ay - 0.0243 + j * 0.0044, Z + 0.0141), (0.0030, 0.0030, 0.0004))
             for i in range(2) for j in range(12)], "#050609")
    # CPU 8 pin
    ex, ey = S.EPS_PLUG
    k.slab(ex - 0.012, ex + 0.012, ey - 0.006, ey + 0.006, Z, Z + 0.014, st["slot"], "satin", r=0.0008)
    k.boxes([((ex - 0.0076 + i * 0.0050, ey - 0.0028 + j * 0.0056, Z + 0.0141), (0.0034, 0.0040, 0.0004))
             for i in range(4) for j in range(2)], "#050609")
    # fan headers
    for name, (hx, hy), label in (("CPU_FAN", S.FAN_CPU, (0.060, 0.4478)),
                                  ("SYS_FAN", (S.FAN_SYS[0], S.FAN_SYS[1] + 0.0035), (-0.004, 0.4455))):
        k.slab(hx - 0.0058, hx + 0.0058, hy - 0.0023, hy + 0.0023, Z, Z + 0.004, "#f4f6fa", "satin", r=0.0)
        k.boxes([((hx - 0.0042 + i * 0.0028, hy, Z + 0.0055), (0.0008, 0.0008, 0.006)) for i in range(4)],
                "#f4c150", "alu")
        k.text(name, 0.0042, (label[0], label[1], Z + 0.0001), st["silk"], depth=0.0002, max_w=0.02)
    header_pins(k, -0.037, 0.2850, 4, 1)
    # front panel header
    fy = S.FRONT_Y if atx else S.FRONT_Y_MATX
    header_pins(k, S.FRONT_X, fy, 5, 2)
    k.text("F_PANEL", 0.0040, (S.FRONT_X, fy + 0.0080, Z + 0.0001), st["silk"], depth=0.0002)
    header_pins(k, 0.040, y0 + 0.007, 5, 2)
    header_pins(k, 0.140, y0 + 0.007, 5, 2)
    # SATA ports near the front edge
    sx, sy = S.SATA
    for yy in ([sy - 0.0115, sy, sy + 0.0115] if atx else [sy - 0.0035, sy + 0.0085]):
        k.slab(sx - 0.0100, sx + 0.0050, yy - 0.0052, yy + 0.0052, Z, Z + 0.010, st["slot"], "satin", r=0.0008)
        k.slab(sx - 0.0106, sx - 0.0098, yy - 0.0038, yy + 0.0038, Z + 0.0025, Z + 0.0080, "#050609", r=0.0)
        k.slab(sx - 0.0010, sx + 0.0025, yy - 0.0042, yy + 0.0042, Z + 0.010, Z + 0.0106, st["accent"], "gloss",
               r=0.0)


def lower(k, v, st):
    atx = v["form"] == "atx"
    y0 = S.board_outline(v["form"])[2]
    pcie_slot(k, st, S.SLOT_Y, S.PCIE_X0, S.PCIE_X1, v["style"] != "green", latch=False)
    pcie_latch(k, st)
    if atx:
        pcie_slot(k, st, 0.172, S.PCIE_X0, S.PCIE_X1 - 0.012, False)
        for yy in (0.2135, 0.1935):
            pcie_slot(k, st, yy, S.PCIE_X1 - 0.026, S.PCIE_X1, False)
    else:
        pcie_slot(k, st, 0.1935, S.PCIE_X1 - 0.026, S.PCIE_X1, False)
    k.text("PCIE_X16", 0.0042, (0.052, S.SLOT_Y - 0.010, Z + 0.0001), st["silk"], depth=0.0002)
    # M.2 socket and standoff
    mx, my = S.M2
    k.slab(mx + 0.0385, mx + 0.0465, my - 0.0118, my + 0.0118, Z, Z + 0.0064, st["slot"], "satin", r=0.0006)
    k.disc(0.0038, 0.0028, (mx - 0.039, my, Z + 0.0014), "#d5d9e0", "alu", seg=6)
    k.text("M.2_1", 0.0042, (mx - 0.010, my - 0.0170, Z + 0.0001), st["silk"], depth=0.0002)
    # chipset heatsink
    cy0, cy1, ct = (0.190, 0.222, 0.012) if atx else (0.197, 0.229, 0.0105)
    xa, xb = 0.012, 0.070
    k.plate([(xa, cy0), (xb - 0.012, cy0), (xb, cy0 + 0.012), (xb, cy1), (xa + 0.012, cy1), (xa, cy1 - 0.012)],
            Z, Z + ct, st["sink"], "satin", r=0.0022, seg=2)
    k.plate([(xa + 0.008, cy0 + 0.005), (xa + 0.022, cy0 + 0.005), (xa + 0.046, cy1 - 0.005),
             (xa + 0.032, cy1 - 0.005)], Z + ct, Z + ct + 0.0007, st["accent"], "gloss", r=0.0)
    # CMOS battery
    bx, by = S.BATTERY
    k.disc(0.0112, 0.0022, (bx, by, Z + 0.0011), st["slot"], "satin", seg=24, bevel=0.0004)
    k.disc(0.0096, 0.0030, (bx, by, Z + 0.0030), "#d9dde5", "chrome", seg=24, bevel=0.0007)
    k.text("CR2032", 0.0036, (bx, by, Z + 0.0046), "#5a6070", depth=0.0002)
    # audio: separating line and gold capacitors
    for i in range(6):
        x, y = 0.150 + (i % 3) * 0.0105, 0.215 + (i // 3) * 0.0150
        k.disc(0.0038, 0.0085, (x, y, Z + 0.0043), "#e0b64a", "alu", seg=14, bevel=0.0008)
        k.disc(0.0030, 0.0004, (x, y, Z + 0.0087), "#f6dd8f", "alu", seg=12)
    k.flat((0.060, 0.0012, 0.0002), (0.164, 0.190, Z + 0.0001), st["accent"], "gloss", rot=(0, 0, -38))
    # controller chips
    for x, y, w in ((0.132, 0.232, 0.011), (-0.004, 0.262, 0.009), (-0.022, 0.415, 0.008)):
        k.slab(x - w / 2, x + w / 2, y - w / 2, y + w / 2, Z, Z + 0.0022, "#14161d", "satin", r=0.0004)


def pcb(k, v, st):
    x0, x1, y0, y1 = S.board_outline(v["form"])
    k.rbox(x1 - x0, y1 - y0, S.PCB_T, ((x0 + x1) / 2, (y0 + y1) / 2, Z - S.PCB_T / 2), st["pcb"], "gloss",
           corner=0.0035, r=0.0004, seg=1)
    # trace bundles
    traces = []
    for i in range(7):
        traces.append(((0.062, 0.3455 + i * 0.0045, Z + 0.0001), (0.015, 0.0009, 0.0002)))
        traces.append(((0.078 + i * 0.0045, 0.276, Z + 0.0001), (0.0009, 0.040 if i % 2 else 0.032, 0.0002)))
    for i in range(5):
        traces.append(((-0.012, 0.335 + i * 0.004, Z + 0.0001), (0.036, 0.0008, 0.0002)))
        traces.append(((-0.016 + i * 0.004, y0 + 0.034, Z + 0.0001), (0.0008, 0.034, 0.0002)))
        traces.append(((0.088 + i * 0.004, y0 + 0.026, Z + 0.0001), (0.0008, 0.030, 0.0002)))
    k.boxes(traces, st["trace"])
    for i, (dx, dy) in enumerate(((0.035, 0.265), (-0.012, 0.280), (0.012, 0.283), (0.152, 0.272))):
        k.flat((0.026, 0.0009, 0.0002), (dx, dy, Z + 0.0001), st["trace"], rot=(0, 0, 45 if i % 2 else -45))
    # screw holes
    for hx, hy in S.standoffs(v["form"]):
        k.disc(0.0045, 0.0004, (hx, hy, Z + 0.0002), "#f4c150" if v["style"] != "white" else "#c9ced8", "alu")
        k.disc(0.0028, 0.0016, (hx, hy, Z + 0.0008), "#aab1bd", "alu")
    # little parts scattered in the free areas
    free = [(-0.024, 0.010, 0.248, 0.292), (-0.026, 0.010, 0.358, 0.425), (0.062, 0.135, 0.258, 0.288),
            (0.150, 0.180, 0.248, 0.318), (-0.022, 0.006, 0.202, 0.240), (0.122, 0.180, y0 + 0.016, 0.200)]
    parts, ends = [], []
    for (ax, bx, ay, by) in free:
        for i in range(9):
            x, y = k.rng.uniform(ax, bx), k.rng.uniform(ay, by)
            if i % 2:
                parts.append(((x, y, Z + 0.0005), (0.0030, 0.0015, 0.0010)))
                ends += [((x + s * 0.0017, y, Z + 0.0005), (0.0007, 0.0016, 0.0011)) for s in (-1, 1)]
            else:
                parts.append(((x, y, Z + 0.0005), (0.0015, 0.0030, 0.0010)))
                ends += [((x, y + s * 0.0017, Z + 0.0005), (0.0016, 0.0007, 0.0011)) for s in (-1, 1)]
    k.boxes(parts, "#c89b63")
    k.boxes(ends, "#d5d9e0", "alu")
    k.text("PC MASTER", 0.0095, (0.090, y0 + 0.022, Z + 0.0001), st["silk"], depth=0.0002)
    k.text({"lga": "LGA", "am4": "AM4", "am5": "AM5"}[v["socket"]] + " SERIES", 0.0048,
           (0.090, y0 + 0.0125, Z + 0.0001), st["silk"], depth=0.0002)
    k.text("A1 A2 B1 B2", 0.0052, (0.035, 0.291, Z + 0.0001), st["silk"], depth=0.0002, max_w=0.038)


def build(k, v):
    st = STYLES[v["style"]]
    with k.node("body"):
        with k.case():
            pcb(k, v, st)
            socket(k, v, st)
            heatsinks(k, v, st)
            io_block(k, v, st)
            memory(k, v, st)
            connectors(k, v, st)
            lower(k, v, st)
    with k.case():
        lever(k)
        if v["socket"] != "am4":
            load_plate(k)
        ram_latches(k, v, st)
        if v["style"] != "green":
            m2sink(k, st)
