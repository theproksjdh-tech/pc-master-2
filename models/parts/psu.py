"""ATX power supplies in the bottom-rear bay (box = the world's PSU_MIN..PSU_MAX). Label on +Z, fan
underneath, modular sockets or a cable bundle on the -X face. Nodes: body, grille, FAN_1, SEAL."""
import math

import spec as S

VARIANTS = {}
for w in (400, 450, 500, 550, 600, 650):
    VARIANTS["psu_basic_%d" % w] = {"watt": w, "modular": False, "body": "#c9ced8", "label": "#2f6fe0",
                                    "badge": "80+"}
for w, lab, badge in ((550, "#f2b72e", "GOLD"), (650, "#f2b72e", "GOLD"), (750, "#f2b72e", "GOLD"),
                      (850, "#e8453c", "GOLD"), (1000, "#9a6bff", "PLAT")):
    VARIANTS["psu_modular_%d" % w] = {"watt": w, "modular": True, "body": "#262a35", "label": lab,
                                      "badge": badge}
VARIANTS["psu_modular_white_750"] = {"watt": 750, "modular": True, "body": "#e8ebf2", "label": "#3fc7ff",
                                     "badge": "GOLD"}

X0, X1, Y0, Y1, Z0, Z1 = S.PSU_X0, S.PSU_X1, S.PSU_Y0, S.PSU_Y1, S.PSU_Z0, S.PSU_Z1
XC, YC, ZC = (X0 + X1) / 2, (Y0 + Y1) / 2, (Z0 + Z1) / 2


def label(k, v, z):
    """The sticker on the open side."""
    with k.place((XC, YC, z)):
        dark = v["modular"]
        base = "#14161d" if dark else "#f4f6fa"
        ink = "#ffffff" if dark else "#22252e"
        k.slab(-0.060, 0.060, -0.033, 0.033, -0.0002, 0.0008, base, "satin", r=0.0)
        z1 = 0.0009
        k.plate([(-0.060, -0.033), (-0.024, -0.033), (-0.006, 0.033), (-0.060, 0.033)], z1 - 0.0002, z1,
                v["label"], "gloss", r=0.0)
        k.text("%dW" % v["watt"], 0.0215, (0.026, 0.006, z1 + 0.0002), ink, depth=0.0003, max_w=0.062)
        k.text("POWER SUPPLY", 0.0062, (0.026, -0.0120, z1 + 0.0002), ink, depth=0.0003, max_w=0.062)
        k.text("MODULAR" if v["modular"] else "ATX 12V", 0.0050, (0.026, -0.0215, z1 + 0.0002),
               v["label"], depth=0.0003)
        k.disc(0.0125, 0.0006, (-0.037, 0.002, z1), "#ffd54a" if v["badge"] != "PLAT" else "#dfe4ee",
               "alu", seg=28)
        k.text("80+", 0.0082, (-0.037, 0.0055, z1 + 0.0005), "#22252e", depth=0.0002)
        k.text(v["badge"] if v["badge"] != "80+" else "230V", 0.0052, (-0.037, -0.0045, z1 + 0.0005),
               "#22252e", depth=0.0002)


def build(k, v):
    body = v["body"]
    dark_body = body.startswith("#2")
    with k.node("body"):
        with k.case():
            k.slab(X0, X1, Y0, Y1, Z0, Z1, body, "satin", r=0.004, seg=2)
            # seam lines
            for y in (Y1 - 0.009, Y0 + 0.009):
                k.slab(X0 + 0.003, X1 - 0.003, y - 0.0006, y + 0.0006, Z1 - 0.0004, Z1 + 0.0002,
                       "#4a5060", "matte", r=0.0)
            k.discs([(x, y, Z1) for x in (X0 + 0.006, X1 - 0.006) for y in (Y0 + 0.006, Y1 - 0.006)], 0.0026,
                    0.0012, "#aab1bd", "alu")
            label(k, v, Z1)
            # rear face: socket, switch, vents (the power cord plugs in at z = 0.028)
            k.slab(X1 - 0.001, X1 + 0.0006, YC - 0.027, YC + 0.001, 0.012, 0.044, "#12141a", "satin", r=0.001)
            k.boxes([((X1 + 0.0008, YC - 0.013 + dy, 0.028 + dz), (0.0006, 0.006, 0.0028))
                     for dy, dz in ((0.003, -0.008), (-0.006, 0.0), (0.003, 0.008))], "#c9ced8", "alu")
            k.slab(X1, X1 + 0.0022, YC + 0.012, YC + 0.030, 0.020, 0.032, "#e8453c", "gloss", r=0.001)
            holes = []
            for iy in range(6):
                for iz in range(6):
                    holes.append((X1, Y0 + 0.014 + iy * 0.0112, -0.064 + iz * 0.0108 + (iy % 2) * 0.0054))
            k.discs(holes, 0.0038, 0.0006, "#0c0e13", "matte", axis="x", seg=6)
            # rear mounting screws
            k.discs([(X1, y, z) for y in (Y0 + 0.008, Y1 - 0.008) for z in (Z0 + 0.012, Z1 - 0.008)], 0.0034,
                    0.0012, "#aab1bd", "alu", axis="x")
            if v["modular"]:
                ports = [("MB", 0.074, 0.032, 0.030), ("CPU", 0.074, -0.030, 0.022), ("PCIE", 0.048, 0.038, 0.020),
                         ("PCIE", 0.048, 0.008, 0.020), ("SATA", 0.048, -0.032, 0.016),
                         ("SATA", 0.026, -0.032, 0.016), ("PERIPH", 0.026, 0.020, 0.024)]
                for name, y, z, w in ports:
                    k.slab(X0 - 0.0015, X0 + 0.001, y - 0.0062, y + 0.0062, z - w / 2, z + w / 2, "#0d0f14",
                           "satin", r=0.0006)
                    k.boxes([((X0 - 0.0016, y + dy, z - w / 2 + 0.0035 + i * 0.0048),
                              (0.0005, 0.0028, 0.0028))
                             for dy in (-0.0028, 0.0028) for i in range(int((w - 0.004) / 0.0048))], "#4a5060")
                    k.text(name, 0.0040, (X0 - 0.0006, y + 0.0103, z), "#c9ced8" if dark_body else "#22252e",
                           rot=(0, -90, 0), depth=0.0002)
            else:
                k.disc(0.0125, 0.004, (X0 - 0.001, 0.066, -0.022), "#12141a", "rubber", axis="x", seg=20)
                cols = ("#f2c21e", "#e0372e", "#1a1c22", "#ff8a1e", "#1a1c22", "#f2c21e")
                for i, c in enumerate(cols):
                    a = i * 1.05
                    dy, dz = 0.0045 * math.cos(a), 0.0045 * math.sin(a)
                    k.tube([(X0 + 0.004, 0.066 + dy, -0.022 + dz), (X0 - 0.012, 0.064 + dy, -0.024 + dz),
                            (0.036 + dz * 0.6, 0.046 + dy, -0.050 + dz), (0.030 + dz, 0.024 + dy * 0.5, -0.074),
                            (0.028 + dz, 0.022 + dy * 0.3, -0.092)], 0.0022, c, "rubber", seg=6, samples=6)
    # bottom fan opening + wire grille (PartModels.apply_state moves it and FAN_1 to the top)
    with k.node("grille"):
        with k.case():
            k.disc(0.058, 0.0006, (XC, Y0, ZC), "#0e1015", "matte", axis="y", seg=40)
            for r in (0.020, 0.032, 0.044, 0.056):
                k.torus(r, 0.0008, (XC, Y0 - 0.0006, ZC), "#c9ced8", "alu", rot=(90, 0, 0), seg=24, rseg=4)
            for a in (45, 135):
                k.box((0.116, 0.0012, 0.0012), (XC, Y0 - 0.0008, ZC), "#c9ced8", "alu", r=0.0, rot=(0, a, 0),
                      smooth=False, wn=False)
    with k.node("SEAL"):
        with k.case():
            k.slab(X1 - 0.030, X1 - 0.010, Y0 + 0.004, Y0 + 0.014, Z1 + 0.0006, Z1 + 0.0011, "#ffd23a", "gloss",
                   r=0.0)
            k.text("VOID", 0.0056, (X1 - 0.020, Y0 + 0.009, Z1 + 0.0013), "#c02a1e", depth=0.0001)
    with k.case():
        with k.spinner("FAN_1", (XC, Y0 - 0.0002, ZC), "-y"):
            k.rotor(0.018, 0.055, 9, 0.0022, "#3a404e", "#20232c", cap=v["label"], width=0.72)
