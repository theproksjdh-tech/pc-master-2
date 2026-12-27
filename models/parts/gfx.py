"""Graphics cards, horizontal in the top PCIe x16 slot: backplate up, fans down, bracket at the rear.
Nodes: body, FAN_1..3, SEAL."""
import spec as S

BRANDS = {
    "nv": {"shroud": "#2a2e38", "accent": "#78d63c", "text": "GEFORCE RTX", "plate": "#3a404e"},
    "gtx": {"shroud": "#262a33", "accent": "#b7e04a", "text": "GEFORCE GTX", "plate": "#3a404e"},
    "amd": {"shroud": "#262329", "accent": "#f0393a", "text": "RADEON", "plate": "#38343c"},
    "intel": {"shroud": "#232a38", "accent": "#2f9bff", "text": "INTEL ARC", "plate": "#333c4e"},
    "white": {"shroud": "#e8ebf2", "accent": "#3fc7ff", "text": "GEFORCE RTX", "plate": "#dfe3ec"},
}

VARIANTS = {"gpu_%d_%s" % (f, b): {"fans": f, "brand": b}
            for f, b in ((1, "nv"), (1, "gtx"), (1, "amd"), (2, "nv"), (2, "gtx"), (2, "amd"), (2, "intel"),
                         (2, "white"), (3, "nv"), (3, "amd"), (3, "white"))}

LENGTH = {1: 0.178, 2: 0.240, 3: 0.310}
X1 = 0.206


def fan_layout(fans):
    x0 = X1 - LENGTH[fans]
    if fans == 1:
        return x0, [(x0 + 0.098, 0.0455)]
    if fans == 2:
        return x0, [(x0 + 0.064, 0.045), (x0 + 0.166, 0.045)]
    return x0, [(x0 + 0.056, 0.0455), (x0 + 0.153, 0.0455), (x0 + 0.250, 0.0455)]


def build(k, v):
    br = BRANDS[v["brand"]]
    fans = v["fans"]
    x0, rotors = fan_layout(fans)
    yb = 0.201 if fans == 3 else 0.209
    yp = S.PCIE_Y
    z_lo, z_hi = -0.064, 0.034
    zc = (z_lo + z_hi) / 2
    white = v["brand"] == "white"
    dark = "#c9ced8" if white else "#161922"
    ink = "#262a35" if white else "#ffffff"
    with k.node("body"):
        with k.case():
            # board (clear of the slot latch) and the edge connector down into the slot
            k.slab(x0 + 0.005, 0.2080, yp - 0.0007, yp + 0.0007, S.MB_Z + 0.0135, 0.030, "#1d2b26", "gloss", r=0.0)
            k.slab(0.031, 0.117, yp - 0.0007, yp + 0.0007, S.MB_Z + 0.0044, S.MB_Z + 0.0136, "#1d2b26", "gloss",
                   r=0.0)
            k.boxes([((0.0325 + i * 0.0025, yp + s * 0.00072, S.MB_Z + 0.0070), (0.0015, 0.0001, 0.0048))
                     for i in range(34) if i != 6 for s in (-1, 1)], "#f4c150", "alu")
            # slot bracket with ports, its top tab takes the screw
            k.slab(0.2080, 0.2103, 0.1985, 0.2655, -0.068, 0.034, "#c6ccd6", "alu", r=0.0004)
            k.slab(0.2015, 0.2103, 0.2650, 0.2680, -0.002, 0.024, "#c6ccd6", "alu", r=0.0004)
            k.disc(0.0032, 0.0006, (0.2050, 0.2682, 0.012), "#3a404e", "alu", axis="y", seg=12)
            for z, w in ((-0.052, 0.015), (-0.031, 0.017), (-0.009, 0.017), (0.013, 0.017)):
                k.slab(0.2102, 0.2112, 0.2130, 0.2220, z - w / 2, z + w / 2, "#2b2f3a", "satin", r=0.0)
                k.slab(0.2110, 0.2114, 0.2155, 0.2195, z - w / 2 + 0.002, z + w / 2 - 0.002, "#11131a",
                       "matte", r=0.0)
            k.boxes([((0.2104, 0.243, -0.058 + i * 0.008), (0.0008, 0.020, 0.0028)) for i in range(12)],
                    "#4a5060")
            # heatsink fins between the shroud and the board
            fins = []
            x = x0 + 0.010
            while x < 0.198:
                fins.append(((x, (yb + 0.0095 + yp - 0.002) / 2, -0.016), (0.0008, yp - 0.002 - yb - 0.0095, 0.088)))
                x += 0.0042
            k.boxes(fins, "#c3cad6", "alu")
            for z in (-0.045, -0.012, 0.022):
                k.disc(0.0031, 0.19 if fans > 1 else 0.14, ((x0 + 0.198) / 2, yb + 0.022, z), "#d9854f",
                       "alu", axis="x", seg=10)
            # shroud: fan face with round openings
            edges = [x0]
            for (a, _), (b, _) in zip(rotors[:-1], rotors[1:]):
                edges.append((a + b) / 2)
            edges.append(min(0.204, rotors[-1][0] + rotors[-1][1] + 0.008))
            for i, (fx, r) in enumerate(rotors):
                a, b = edges[i], edges[i + 1]
                with k.place(((a + b) / 2, yb + 0.0022, zc), (90, 0, 0)):
                    off = fx - (a + b) / 2
                    if abs(off) < 0.001:
                        k.plate_hole(b - a, z_hi - z_lo, 0.0044, r + 0.0012, (0, 0, 0), br["shroud"], "satin",
                                     corner=0.008, n=36)
                    else:
                        w = 2 * min(fx - a, b - fx)
                        k.plate_hole(w, z_hi - z_lo, 0.0044, r + 0.0012, (off, 0, 0), br["shroud"], "satin",
                                     corner=0.004, n=36)
                        ea = (a, fx - w / 2) if fx - w / 2 > a + 0.001 else (fx + w / 2, b)
                        k.slab(ea[0] - (a + b) / 2, ea[1] - (a + b) / 2, -(z_hi - z_lo) / 2,
                               (z_hi - z_lo) / 2, -0.0022, 0.0022, br["shroud"], "satin", r=0.001)
                k.torus(r + 0.002, 0.0012, (fx, yb + 0.0006, zc), br["accent"], "gloss", rot=(90, 0, 0), seg=36,
                        rseg=6)
            if edges[-1] < 0.203:
                k.slab(edges[-1], 0.204, yb, yb + 0.0044, z_lo, z_hi, br["shroud"], "satin", r=0.001)
            # end cap and side walls
            k.slab(x0, x0 + 0.008, yb, yp - 0.0015, z_lo, z_hi, br["shroud"], "satin", r=0.0028, seg=2)
            k.slab(0.198, 0.204, yb, yp - 0.0015, z_lo, z_hi, br["shroud"], "satin", r=0.0015)
            for za, zb in ((z_hi - 0.004, z_hi), (z_lo, z_lo + 0.004)):
                k.slab(x0 + 0.004, 0.201, yb, yb + 0.0165, za, zb, br["shroud"], "satin", r=0.0014)
            # top rail with cut corners over the fin gap
            k.plate([(x0 + 0.004, yp - 0.009), (x0 + 0.055, yp - 0.009), (x0 + 0.064, yp - 0.0025),
                     (x0 + 0.004, yp - 0.0025)], z_hi - 0.004, z_hi, br["shroud"], "satin", r=0.0008)
            k.plate([(0.150, yp - 0.0025), (0.158, yp - 0.009), (0.201, yp - 0.009), (0.201, yp - 0.0025)],
                    z_hi - 0.004, z_hi, br["shroud"], "satin", r=0.0008)
            # accent slashes and name on the side facing the camera
            for dx in (0.0, 0.009, 0.018):
                xa = x0 + 0.014 + dx
                k.plate([(xa, yb + 0.003), (xa + 0.0045, yb + 0.003), (xa + 0.0105, yb + 0.0135),
                         (xa + 0.006, yb + 0.0135)], z_hi, z_hi + 0.0008, br["accent"], "gloss", r=0.0)
            tx = (x0 + 0.050 + 0.170) / 2 if fans > 1 else (x0 + 0.045 + 0.198) / 2
            k.text(br["text"], 0.0105, (tx, yb + 0.0082, z_hi + 0.0002), ink, depth=0.0004,
                   max_w=0.10 if fans > 1 else 0.09)
            k.slab(x0 + 0.050 if fans > 1 else x0 + 0.045, 0.190, yb + 0.0006, yb + 0.0022, z_hi, z_hi + 0.0009,
                   br["accent"], "led", r=0.0)
            # backplate
            py0, py1 = yp + 0.0009, yp + 0.0036
            k.slab(x0 + 0.001, 0.2075, py0, py1, -0.064, 0.032, br["plate"], "satin", r=0.0012)
            k.boxes([((x0 + 0.016 + i * 0.0062, py1, -0.017), (0.0026, 0.0005, 0.062)) for i in range(5)], dark)
            k.slab(x0 + 0.060, min(0.196, x0 + 0.20), py1, py1 + 0.0005, 0.016, 0.0185, br["accent"], "gloss", r=0.0)
            k.text(br["text"], 0.014, ((x0 + 0.055 + 0.197) / 2, py1 + 0.0004, -0.012), ink, rot=(-90, 0, 0),
                   depth=0.0004, max_w=min(0.11, LENGTH[fans] - 0.07))
            k.discs([(x, py1, z) for x in (x0 + 0.008, 0.200) for z in (-0.058, 0.025)], 0.0024, 0.0012,
                    "#8d95a3", "alu", axis="y")
            # power socket on the top edge, where the game plugs the cable (world_geo.gpu_power_at)
            cx = max(0.0, 0.242 - LENGTH[fans])
            k.slab(cx - 0.0105, cx + 0.0105, py1 - 0.001, py1 + 0.0085, 0.017, 0.031, "#1a1d26", "satin",
                   r=0.0008)
            k.boxes([((cx - 0.0075 + i * 0.005, py1 + 0.0086, 0.0207 + j * 0.0065), (0.0032, 0.0006, 0.004))
                     for i in range(4) for j in range(2)], "#07080c")
    with k.node("SEAL"):
        with k.case():
            sx, sz, y = 0.185, 0.006, yp + 0.0038
            k.slab(sx - 0.009, sx + 0.009, y - 0.0002, y + 0.0001, sz - 0.005, sz + 0.005, "#ffd23a", "gloss",
                   r=0.0)
            k.text("VOID", 0.0052, (sx, y + 0.0002, sz), "#c02a1e", rot=(-90, 0, 0), depth=0.0001)
    for i, (fx, r) in enumerate(rotors):
        with k.case():
            with k.spinner("FAN_%d" % (i + 1), (fx, yb + 0.0052, zc), "-y"):
                k.rotor(0.0135, r - 0.0030, 11, 0.0078, "#333844" if not white else "#f2f4f8", br["shroud"],
                        ring="#20232c" if not white else "#dfe3ec", cap=br["accent"], width=0.74)
