"""PC cases: glass or solid side panel, mesh or RGB front, several paint colours. The layout follows
scripts/world_geo.gd (spec.py). Nodes: body, wall_top, wall_front, cover0, cover1, filter, panel (side
panel; GLASS_side is its child), FAN_f1, FAN_f2, FAN_r."""
import spec as S

PAINTS = {
    "black": {"paint": "#2b2f3b", "inner": "#1d2029", "tray": "#3a4152", "trim": "#4a5266", "mesh": "#3a4050",
              "accent": "#ff8a2a"},
    "white": {"paint": "#e9ecf3", "inner": "#cfd5e0", "tray": "#c3cad8", "trim": "#aab3c4", "mesh": "#c3cad8",
              "accent": "#35b7ff"},
    "red": {"paint": "#d93a33", "inner": "#2a1f26", "tray": "#463741", "trim": "#8e2422", "mesh": "#3a2a30",
            "accent": "#ffffff"},
    "blue": {"paint": "#2f66e0", "inner": "#1c2233", "tray": "#36405c", "trim": "#1f459c", "mesh": "#2a3148",
             "accent": "#7fe0ff"},
    "beige": {"paint": "#d9cfae", "inner": "#c2b897", "tray": "#b7ad8d", "trim": "#9c9274", "mesh": "#a89e80",
              "accent": "#4f8f62"},
}

VARIANTS = {}
for c in ("black", "white", "red", "blue"):
    VARIANTS["case_%s" % c] = {"paint": c, "glass": False, "rgb": False}
    VARIANTS["case_%s_glass" % c] = {"paint": c, "glass": True, "rgb": False}
VARIANTS["case_beige"] = {"paint": "beige", "glass": False, "rgb": False}
VARIANTS["case_rgb_black"] = {"paint": "black", "glass": True, "rgb": True}
VARIANTS["case_rgb_white"] = {"paint": "white", "glass": True, "rgb": True}

X0, X1, Y0, Y1, Z0, Z1 = S.CASE_X0, S.CASE_X1, S.CASE_Y0, S.CASE_Y1, S.CASE_Z0, S.CASE_Z1
FLOOR = S.FLOOR
WALL = 0.008          # rear wall thickness
RGB = ("#ff3d7f", "#ff9b2f", "#f6e02f", "#45e86b", "#2fd5ff", "#8b6bff")
FANS = {"FAN_f1": ((-0.198, 0.200, 0.0), "x"), "FAN_f2": ((-0.198, 0.335, 0.0), "x"),
        "FAN_r": ((0.2005, 0.392, 0.036), "-x")}


def cells(a0, a1, b0, b1, holes):
    """Rectangles covering [a0,a1] x [b0,b1] minus the holes (a0, a1, b0, b1)."""
    cuts = sorted({a0, a1} | {v for h in holes for v in h[:2] if a0 < v < a1})
    out = []
    for p, q in zip(cuts[:-1], cuts[1:]):
        mid = (p + q) / 2
        spans = sorted((h[2], h[3]) for h in holes if h[0] <= mid <= h[1])
        lo = b0
        for s0, s1 in spans:
            if s0 > lo + 1e-6:
                out.append((p, q, lo, min(s0, b1)))
            lo = max(lo, s1)
        if lo < b1 - 1e-6:
            out.append((p, q, lo, b1))
    return out


def shell(k, p, v):
    paint, inner, trim, tray = p["paint"], p["inner"], p["trim"], p["tray"]
    under = FLOOR - 0.0045
    # feet (the bench mat is a little below y = 0)
    for x in (-0.182, 0.182):
        for z in (-0.078, 0.078):
            k.disc(0.017, under - S.FEET_Y, (x, (under + S.FEET_Y) / 2, z), "#171920", "rubber", axis="y",
                   seg=20, bevel=0.0025)
    # floor and the corner posts
    k.slab(X0, X1, under, FLOOR, Z0, Z1, paint, "satin", r=0.0015)
    for x in (X0 + 0.006, X1 - 0.006):
        for z in (Z0 + 0.006, Z1 - 0.006):
            k.slab(x - 0.006, x + 0.006, under + 0.0005, Y1 - 0.009, z - 0.006, z + 0.006, paint, "satin",
                   r=0.0045, seg=2)
    # back side panel
    k.slab(X0 + 0.008, X1 - 0.008, FLOOR, Y1 - 0.009, Z0, Z0 + 0.0022, paint, "satin", r=0.0)
    # rear wall with openings: IO, graphics card, rear fan, PSU sockets, lower slots
    holes = [(0.325, 0.448, -0.084, -0.048), (0.196, 0.274, -0.075, 0.040), (0.333, 0.458, -0.022, 0.097),
             (0.028, 0.088, -0.052, 0.056), (0.135, 0.1865, -0.072, 0.036)]
    for a, b, c, d in cells(FLOOR, Y1 - 0.009, Z0 + 0.010, Z1 - 0.010, holes):
        k.slab(X1 - WALL, X1, a, b, c, d, paint, "satin", r=0.0)
    # the fixed slot covers above and below the graphics card
    for y in (0.246, 0.266):
        k.slab(X1 - WALL, X1 - WALL + 0.003, y - 0.0082, y + 0.0082, -0.073, 0.036, "#aab1bd", "alu", r=0.0008)
    for y in (0.1445, 0.1610, 0.1775):
        k.slab(X1 - 0.006, X1 - 0.002, y - 0.0072, y + 0.0072, -0.070, 0.034, "#aab1bd", "alu", r=0.0008)
        k.disc(0.0026, 0.002, (X1 - 0.001, y, 0.028), "#6c7482", "alu", axis="x", seg=10)
    # grille of the rear fan
    cy, cz = 0.392, 0.036
    for r in (0.022, 0.040, 0.058):
        k.torus(r, 0.0012, (X1 - 0.002, cy, cz), trim, "satin", rot=(0, 90, 0), seg=36, rseg=5)
    for a in (45, 135):
        k.box((0.0022, 0.158, 0.0022), (X1 - 0.002, cy, cz), trim, "satin", r=0.0, rot=(a, 0, 0),
              smooth=False, wn=False)
    # motherboard tray with rubber grommets and standoffs
    k.slab(-0.104, X1 - WALL, 0.112, Y1 - 0.010, S.TRAY_Z - 0.0018, S.TRAY_Z, tray, "satin", r=0.0)
    k.slab(-0.108, -0.103, 0.112, Y1 - 0.010, S.TRAY_Z - 0.0018, S.TRAY_Z + 0.006, tray, "satin", r=0.0012)
    for gx, gy, w, h in ((-0.062, 0.330, 0.014, 0.070), (-0.062, 0.180, 0.014, 0.070),
                         (0.155, 0.4605, 0.040, 0.014)):
        k.rbox(w, h, 0.0022, (gx, gy, S.TRAY_Z + 0.0011), "#101217", "rubber", corner=0.0065, r=0.0005, seg=1)
        k.flat((max(0.0028, w - 0.012), max(0.0028, h - 0.012), 0.0003), (gx, gy, S.TRAY_Z + 0.0024), "#020204")
    back = S.MB_Z - S.PCB_T
    for x, y in sorted(set(S.standoffs("atx") + S.standoffs("matx"))):
        k.disc(0.0036, back - S.TRAY_Z, (x, y, (back + S.TRAY_Z) / 2), "#e2ab45", "alu", seg=6)
    # drive tray at the bottom front
    ty = S.DRIVE_TRAY_Y
    k.slab(-0.208, -0.048, ty - 0.0035, ty, -0.056, 0.056, trim, "satin", r=0.0012)
    for x in (-0.200, -0.056):
        for z in (-0.050, 0.048):
            k.slab(x - 0.004, x + 0.004, FLOOR - 0.001, ty - 0.003, z - 0.004, z + 0.004, inner, "satin", r=0.0)
    k.slab(-0.2095, -0.2055, ty - 0.003, ty + 0.012, -0.050, 0.050, trim, "satin", r=0.0012)
    # PSU rails and the floor vent under it
    for z in (-0.069, 0.064):
        k.slab(0.062, 0.210, FLOOR - 0.0002, S.PSU_Y0, z - 0.005, z + 0.005, "#15171c", "rubber", r=0.0)
    k.boxes([((x, FLOOR, 0.0), (0.004, 0.0006, 0.100)) for x in [0.082 + i * 0.011 for i in range(11)]],
            "#090a0e")


def front(k, p, v):
    paint = p["paint"]
    with k.node("wall_front"):
        with k.case():
            k.slab(X0, X0 + 0.0075, FLOOR - 0.002, 0.052, Z0 + 0.006, Z1 - 0.006, paint, "satin", r=0.0022)
            k.slab(X0, X0 + 0.0075, 0.444, Y1 - 0.004, Z0 + 0.006, Z1 - 0.006, paint, "satin", r=0.0022)
            k.slab(X0, X0 + 0.0075, 0.050, 0.446, Z0 + 0.006, Z0 + 0.022, paint, "satin", r=0.0018)
            k.slab(X0, X0 + 0.0075, 0.050, 0.446, Z1 - 0.022, Z1 - 0.006, paint, "satin", r=0.0018)
            if v["rgb"]:
                k.slab(X0 + 0.001, X0 + 0.005, 0.050, 0.446, -0.088, 0.088, "#14161d", "gloss", r=0.0)
                h = 0.380 / len(RGB)
                for i, c in enumerate(RGB):
                    a = 0.058 + i * h
                    k.slab(X0 - 0.0006, X0 + 0.002, a, a + h, 0.050, 0.058, c, "led", r=0.0)
            else:
                bars = [((X0 + 0.0035, 0.050 + i * 0.0105, 0.0), (0.003, 0.0022, 0.176)) for i in range(38)]
                bars += [((X0 + 0.0030, 0.248, -0.070 + i * 0.020), (0.0022, 0.396, 0.0022)) for i in range(8)]
                k.boxes(bars, p["mesh"], "satin")
                k.slab(X0 - 0.0008, X0 + 0.0015, 0.450, 0.456, -0.030, 0.030, p["accent"], "gloss", r=0.0005)


def top(k, p, v):
    paint = p["paint"]
    with k.node("wall_top"):
        with k.case():
            for a, b, c, d in ((X0, -0.165, Z0, Z1), (0.185, X1, Z0, Z1), (-0.165, 0.185, Z1 - 0.022, Z1),
                               (-0.165, 0.185, Z0, Z0 + 0.022)):
                k.slab(a, b, Y1 - 0.009, Y1, c, d, paint, "satin", r=0.0022)
            k.boxes([((x, Y1 - 0.0045, 0.0), (0.0045, 0.0022, Z1 - Z0 - 0.040))
                     for x in [-0.152 + i * 0.0225 for i in range(15)]], paint, "satin")
            # power button, USB ports and audio jacks
            k.disc(0.012, 0.0035, (-0.193, Y1 + 0.0007, 0.040), "#c9ced8", "chrome", axis="y", seg=28,
                   bevel=0.0012)
            k.torus(0.0078, 0.0011, (-0.193, Y1 + 0.0027, 0.040), "#35d6ff", "led", rot=(90, 0, 0), seg=28,
                    rseg=5)
            for z in (0.006, -0.018):
                k.slab(-0.2005, -0.1855, Y1 - 0.001, Y1 + 0.0009, z - 0.0038, z + 0.0038, "#0c0e13", "matte",
                       r=0.0006)
                k.slab(-0.1985, -0.1875, Y1 + 0.0006, Y1 + 0.0014, z - 0.0016, z + 0.0006, "#2f7ce8", "gloss",
                       r=0.0)
            k.discs([(-0.193, Y1 + 0.001, -0.040), (-0.193, Y1 + 0.001, -0.052)], 0.0032, 0.0022, "#20232c",
                    "satin", axis="y")
    # RGB strip along the bottom edge of the open side
    if v["rgb"]:
        with k.node("body"):
            with k.case():
                seg = (X1 - X0 - 0.03) / len(RGB)
                for i, c in enumerate(RGB):
                    k.slab(X0 + 0.015 + i * seg, X0 + 0.015 + (i + 1) * seg, FLOOR - 0.0045, FLOOR - 0.0008,
                           Z1 - 0.0015, Z1 + 0.0012, c, "led", r=0.0)


def removable(k, p, v):
    """The two rear slot covers in front of the graphics card and the bottom dust filter."""
    for i, cy in enumerate(S.COVER_Y):
        with k.node("cover%d" % i):
            with k.case():
                k.slab(0.2108, 0.2140, cy - 0.0082, cy + 0.0082, -0.087, 0.031, "#aab1bd", "alu", r=0.0008)
                k.boxes([((0.2107, cy, -0.066 + h * 0.019), (0.0006, 0.006, 0.008)) for h in range(5)], "#3a404e")
                k.disc(0.0045, 0.0022, (0.2099, cy, 0.022), "#d5d9e0", "alu", axis="x", seg=12, bevel=0.0004)
                k.boxes([((0.2087, cy, 0.022), (0.0004, 0.0012, 0.0062)),
                         ((0.2087, cy, 0.022), (0.0004, 0.0062, 0.0012))], "#4a5060")
    with k.node("filter"):
        with k.case():
            k.slab(0.060, 0.210, FLOOR - 0.0075, FLOOR - 0.0048, -0.058, 0.058, "#15171c", "satin", r=0.0)
            k.boxes([((0.072 + i * 0.0126, FLOOR - 0.0077, 0.0), (0.0030, 0.0006, 0.104)) for i in range(11)],
                    "#3a404e")


def side_panel(k, p, v):
    z0, z1 = 0.1102, 0.1155
    paint = p["paint"]
    xa, xb, ya, yb = -0.2195, 0.2195, 0.006, 0.474
    frame = [(xa, xb, yb - 0.018, yb), (xa, xb, ya, ya + 0.022), (xa, xa + 0.015, ya + 0.022, yb - 0.018),
             (xb - 0.015, xb, ya + 0.022, yb - 0.018)]
    with k.node("PANEL"):
        with k.case():
            if v["glass"]:
                for a, b, c, d in frame:
                    k.slab(a, b, c, d, z0, z1, paint, "satin", r=0.0018)
            else:
                holes = [(-0.165 + i * 0.012, -0.160 + i * 0.012, 0.060, 0.190) for i in range(9)]
                holes += [(0.040 + i * 0.012, 0.045 + i * 0.012, 0.300, 0.425) for i in range(10)]
                for a, b, c, d in cells(xa, xb, ya, yb, holes):
                    k.slab(a, b, c, d, z0 + 0.001, z1 - 0.001, paint, "satin", r=0.0)
                for a, b, c, d in frame:
                    k.slab(a, b, c, d, z0, z1, paint, "satin", r=0.0018)
                k.slab(-0.010, 0.170, 0.060, 0.072, z1 - 0.0012, z1 + 0.0004, p["accent"], "gloss", r=0.0)
                k.text("PC MASTER", 0.022, (-0.035, 0.245, z1), p["trim"], depth=0.0006, max_w=0.2)
            # thumb screws on the rear edge
            for y in (0.13, 0.35):
                k.disc(0.0095, 0.006, (0.2250, y, 0.1105), "#c9ced8", "alu", axis="x", seg=18, bevel=0.0014)
                k.box((0.0012, 0.004, 0.013), (0.2284, y, 0.1105), "#59606c", "alu", r=0.0)
    if v["glass"]:
        with k.node("GLASS_side", parent="PANEL"):
            with k.case():
                k.slab(-0.208, 0.208, 0.026, 0.460, 0.1118, 0.1136, "#cfe8ff", "glass:#bfe2ff:0.10:0.03", r=0.0)
                # two soft reflection streaks sell the glass
                for x, w in ((-0.135, 0.016), (-0.108, 0.006)):
                    k.plate([(x, 0.045), (x + w, 0.045), (x + w + 0.130, 0.442), (x + 0.130, 0.442)], 0.11375,
                            0.11385, "#ffffff", "glass:#ffffff:0.05:0.1", r=0.0)


def fans(k, p, v):
    frame = p["inner"] if v["paint"] != "white" else "#dfe3ec"
    blade = "#e9ecf3" if v["paint"] == "white" else "#3b4150"
    if v["paint"] == "beige":
        frame, blade = "#8d8469", "#4a4636"
    if v["rgb"]:
        blade = "#aab1c2" if v["paint"] == "black" else "#e9ecf3"
    for i, (name, (center, axis)) in enumerate(FANS.items()):
        glow = RGB[(i * 2 + 4) % len(RGB)] if v["rgb"] else None
        with k.node("body"):
            with k.case():
                k.fan_frame(0.119, 0.0245, frame, center, axis, glow=glow)
        with k.case():
            with k.spinner(name, center, axis):
                k.rotor(0.019, 0.0525, 9, 0.017, blade, frame, cap=glow or p["accent"], width=0.72)


def build(k, v):
    p = PAINTS[v["paint"]]
    with k.node("body"):
        with k.case():
            shell(k, p, v)
    front(k, p, v)
    top(k, p, v)
    removable(k, p, v)
    fans(k, p, v)
    side_panel(k, p, v)
