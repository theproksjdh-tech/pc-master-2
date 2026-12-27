"""ATX power supply tester: screen with the rails, status LEDs and a 24-pin plug with its coloured wires."""

VIEW = dict(az=28.0, el=44.0, fill=0.86)

BODY = "#2752c9"
PANEL = "#e6ebf5"
DARK = "#151a28"
NAVY = "#1d2742"
YELLOW = "#ffc629"
RED = "#ef4a52"
ORANGE = "#ff8a1f"
BLACK = "#232836"
GRAY = "#9aa3b5"
PURPLE = "#8b5cf6"
BLUE = "#2f8cff"
GREEN = "#22b45e"

WIRES = [ORANGE, BLACK, RED, BLACK, RED, GRAY, PURPLE, YELLOW, YELLOW, BLUE, GREEN, BLACK, RED, ORANGE]


def build(k):
    k.rbox(0.112, 0.142, 0.032, (0, 0, 0.016), BODY, "gloss", corner=0.016, r=0.006, seg=2)
    top = 0.032
    k.rbox(0.098, 0.102, 0.0025, (0, -0.012, top + 0.0009), PANEL, "gloss", corner=0.01, r=0.0008)
    p = top + 0.0022
    # screen with the three rails
    k.box((0.084, 0.06, 0.003), (0, -0.01, p + 0.0012), DARK, "gloss", r=0.0012)
    s = p + 0.0028
    k.box((0.078, 0.054, 0.0006), (0, -0.01, s - 0.0002), "#0b2233", "glow:#10324a:0.9", r=0.0)
    z = s + 0.0003
    for i, (label, value, col) in enumerate((("+12V", "12.1", "#ffd84d"), ("+5V", "5.02", "#ff7a6b"),
                                              ("+3.3V", "3.31", "#ffab4d"))):
        y = 0.0075 - i * 0.0175
        k.text(label, 0.0092, (-0.021, y, z), col, "glow:%s:1.4" % col)
        k.seg7(value, (0.016, y, z - 0.0002), 0.0125, "#7ff6ff", strength=1.8)
    # status LEDs
    for i, (label, col) in enumerate((("PG", "#35ff8a"), ("-12V", "#35ff8a"), ("5VSB", "#35ff8a"),
                                      ("ATX", "#ffd84d"))):
        x = -0.033 + i * 0.022
        k.cyl(0.0038, 0.0025, (x, -0.05, p + 0.001), col, "glow:%s:1.8" % col, seg=16, bevel=0.001)
        k.text(label, 0.0058, (x, -0.0585, p + 0.0004), NAVY)
    k.text("PSU TESTER", 0.0105, (0, -0.0745, top + 0.0003), "#ffffff", "matte")
    # side connectors: Molex on the right, SATA on the left
    k.box((0.006, 0.032, 0.012), (0.0575, -0.03, 0.017), "#f1f3f8", "matte", r=0.0016)
    for i in range(4):
        k.box((0.0014, 0.0045, 0.0045), (0.0607, -0.0405 + i * 0.007, 0.017), DARK, "matte", r=0.0006, seg=1)
    k.box((0.006, 0.04, 0.008), (-0.0575, -0.025, 0.017), DARK, "gloss", r=0.0012)
    k.box((0.0014, 0.034, 0.002), (-0.0608, -0.025, 0.0172), "#f2c14e", "metal", r=0.0, smooth=False, wn=False)
    # 24-pin socket with the plug and its wires
    y0 = 0.053
    k.box((0.064, 0.02, 0.014), (0, y0, top + 0.006), "#dfe4ee", "matte", r=0.002)
    k.box((0.06, 0.017, 0.022), (0, y0, top + 0.022), "#f4f6fa", "gloss", r=0.0022)
    k.box((0.018, 0.0045, 0.02), (0, y0 - 0.0105, top + 0.022), "#e3e8f2", "gloss", r=0.0012)
    zt = top + 0.033
    for i, col in enumerate(WIRES):
        x = -0.0245 + (i % 7) * 0.0082
        yy = y0 - 0.0038 if i < 7 else y0 + 0.0038
        k.box((0.0055, 0.0055, 0.0032), (x, yy, zt + 0.0008), "#dfe4ee", "matte", r=0.0008, seg=1)
        bend = 0.004 * (i % 3 - 1)
        k.tube([(x, yy, zt), (x, yy + 0.008, zt + 0.02 + (yy - y0)), (x * 0.95, y0 + 0.042, zt + 0.014),
                (x * 0.55 + bend, y0 + 0.074, 0.018), (x * 0.28, y0 + 0.092, 0.0085),
                (x * 0.24, y0 + 0.11, 0.0085)], 0.0019, col, "gloss", seg=6, samples=8)
    k.cyl(0.0105, 0.034, (0, y0 + 0.124, 0.0105), "#242a3b", "rubber", rot=(90, 0, 0), seg=24, bevel=0.003)
    k.torus(0.0107, 0.0016, (0, y0 + 0.11, 0.0105), ORANGE, "gloss", rot=(90, 0, 0), seg=24)
