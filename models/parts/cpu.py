"""CPUs: Intel LGA (stepped lid), AMD AM4/AM3+ (square lid, gold pins underneath), AM5 (notched lid)."""
import spec as S

VARIANTS = {
    "cpu_intel_celeron": {"family": "intel", "lines": ("intel", "CELERON")},
    "cpu_intel_pentium": {"family": "intel", "lines": ("intel", "PENTIUM")},
    "cpu_intel_core2": {"family": "intel", "lines": ("intel", "CORE 2")},
    "cpu_intel_i3": {"family": "intel", "lines": ("intel", "CORE i3")},
    "cpu_intel_i5": {"family": "intel", "lines": ("intel", "CORE i5")},
    "cpu_intel_i7": {"family": "intel", "lines": ("intel", "CORE i7")},
    "cpu_intel_i9": {"family": "intel", "lines": ("intel", "CORE i9")},
    "cpu_intel_ultra": {"family": "intel", "lines": ("intel", "CORE ULTRA")},
    "cpu_intel_xeon": {"family": "intel", "lines": ("intel", "XEON")},
    "cpu_amd_fx": {"family": "am3", "lines": ("AMD", "FX")},
    "cpu_am4_athlon": {"family": "am4", "lines": ("AMD", "ATHLON")},
    "cpu_am4_r3": {"family": "am4", "lines": ("AMD", "RYZEN 3")},
    "cpu_am4_r5": {"family": "am4", "lines": ("AMD", "RYZEN 5")},
    "cpu_am4_r7": {"family": "am4", "lines": ("AMD", "RYZEN 7")},
    "cpu_am4_r9": {"family": "am4", "lines": ("AMD", "RYZEN 9")},
    "cpu_am5_r5": {"family": "am5", "lines": ("AMD", "RYZEN 5")},
    "cpu_am5_r7": {"family": "am5", "lines": ("AMD", "RYZEN 7")},
    "cpu_am5_r9": {"family": "am5", "lines": ("AMD", "RYZEN 9")},
}

PLAIN = "/usr/share/fonts/opentype/inter/Inter-Bold.otf"
SILVER = "#d7dbe3"
GOLD = "#f4c150"
INK = "#4b5160"


def notched(a, nw, nd, pos, c):
    """Outline of the AM5 lid: a square (half size a) with two notches on every side."""
    side = [(-a + c, -a)]
    for p in (-pos, pos):
        side += [(p - nw / 2, -a), (p - nw / 2, -a + nd), (p + nw / 2, -a + nd), (p + nw / 2, -a)]
    side += [(a - c, -a)]
    pts = []
    for r in range(4):
        for x, y in side:
            for _ in range(r):
                x, y = -y, x
            pts.append((x, y))
    return pts


def build(k, v):
    fam = v["family"]
    pga = fam in ("am3", "am4")
    z0 = S.CPU_Z0_PGA if pga else S.CPU_Z0_LGA
    zs = z0 + 0.0012
    top = S.COOL_FACE - 0.00005 if pga else z0 + 0.0042
    green = {"intel": "#2f9a5c", "am3": "#2c8450", "am4": "#2a8a57", "am5": "#1f6e4e"}[fam]
    with k.case():
        with k.place((S.SX, S.SY, 0)):
            k.rbox(0.0375, 0.0375, zs - z0, (0, 0, (z0 + zs) / 2), green, "gloss", corner=0.0009, r=0.00025,
                   seg=1)
            # pin 1 triangle
            k.plate([(-0.0176, -0.0176), (-0.0136, -0.0176), (-0.0176, -0.0136)], zs, zs + 0.00015, GOLD,
                    "alu", r=0.0)
            if fam == "intel":
                for sx in (-1, 1):
                    k.disc(0.0008, 0.0002, (sx * 0.0182, 0.0065, zs), "#123d28", seg=10)
                k.boxes([((x, -0.0170, zs + 0.0002), (0.0011, 0.0007, 0.0005))
                         for x in (-0.006, -0.0036, -0.0012, 0.0012, 0.0036, 0.006)], "#c89b63")
                k.rbox(0.0322, 0.0322, 0.0010, (0, 0, zs + 0.0005), SILVER, "alu", corner=0.0022, r=0.0003,
                       seg=1)
                k.rbox(0.0286, 0.0286, top - zs - 0.0008, (0, 0, (top + zs + 0.0008) / 2), SILVER, "alu",
                       corner=0.0026, r=0.0006, seg=2)
                lid_text = (0.0, 0.0285)
            elif fam == "am5":
                k.plate(notched(0.0162, 0.0046, 0.0030, 0.0063, 0.0012), zs, top, SILVER, "alu", r=0.0005,
                        seg=2)
                caps = []
                for r in range(4):
                    for p in (-0.0063, 0.0063):
                        x, y = p, -0.0150
                        for _ in range(r):
                            x, y = -y, x
                        caps.append(((x, y, zs + 0.00035), (0.0016, 0.0009, 0.0007) if r % 2 == 0
                                     else (0.0009, 0.0016, 0.0007)))
                k.boxes(caps, "#d0a26a")
                lid_text = (0.0, 0.024)
            else:
                k.rbox(0.0322, 0.0322, top - zs, (0, 0, (top + zs) / 2), SILVER, "alu", corner=0.0030,
                       r=0.0007, seg=2)
                lid_text = (0.0, 0.028)
            brand, model = v["lines"]
            zt = top + 0.00006
            w = lid_text[1]
            k.text(brand, 0.0062, (-0.0005, 0.0062, zt), INK, depth=0.00012, max_w=w * 0.7, res=2, font=PLAIN)
            k.text(model, 0.0052, (0, -0.0012, zt), INK, depth=0.00012, max_w=w * 0.86, res=2, font=PLAIN)
            k.text("%s 3.70GHz" % ("SRL4W" if fam == "intel" else "100-000000"), 0.0022, (0, -0.0072, zt),
                   "#6a7182", depth=0.0001, max_w=w * 0.8)
            # 2D code corner
            dots = []
            for i in range(5):
                for j in range(5):
                    if (i * 7 + j * 3 + i * j) % 3 != 1:
                        dots.append(((0.0085 + i * 0.0007, -0.0105 + j * 0.0007, zt), (0.0006, 0.0006,
                                                                                       0.0001)))
            k.boxes(dots, INK)
            if pga:
                pins = []
                n = 15
                for i in range(n):
                    for j in range(n):
                        x = (i - (n - 1) / 2) * 0.0022
                        y = (j - (n - 1) / 2) * 0.0022
                        if abs(x) < 0.005 and abs(y) < 0.005:
                            continue
                        pins.append(((x, y, z0 - 0.0018), (0.0004, 0.0004, 0.0036)))
                k.boxes(pins, GOLD, "alu")
