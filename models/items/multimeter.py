"""Digital multimeter in a yellow holster, leaning on its kickstand, with red and black probes."""
import math

from blib import arc, round_rect

VIEW = dict(az=30.0, el=30.0)

YELLOW = "#ffbe1a"
PANEL = "#2a3248"
DARK = "#141a27"
RED = "#ef4a52"
BLACK = "#262b38"


def probe(k, color, at, yaw):
    """A probe lying flat: handle, finger guard and steel tip. Returns the back end (world)."""
    with k.place(at, (0, 0, yaw)):
        k.cyl(0.0064, 0.058, (0, 0, 0), color, "gloss", rot=(0, 90, 0), seg=20, bevel=0.0016)
        k.cyl(0.0068, 0.016, (-0.022, 0, 0), color, "rubber", rot=(0, 90, 0), seg=20, bevel=0.0012)
        k.cyl(0.0105, 0.004, (0.031, 0, 0), color, "gloss", rot=(0, 90, 0), seg=24, bevel=0.001)
        k.cyl(0.0042, 0.012, (0.038, 0, 0), "#b9c0cc", "metal", rot=(0, 90, 0), seg=14, bevel=0.0008)
        k.cyl(0.0022, 0.03, (0.058, 0, 0), "#d5dae3", "chrome", rot=(0, 90, 0), seg=12, bevel=0.0002)
        k.cyl(0.0022, 0.012, (0.079, 0, 0), "#d5dae3", "chrome", rot=(0, 90, 0), seg=12, bevel=0.0,
              r2=0.0002)
        return k.world((-0.029, 0, 0))


def build(k):
    pivot = (0.0, 0.022, 0.004)
    with k.place(pivot):
        with k.place(rot=(-19, 0, 0)):
            with k.place((-pivot[0], -pivot[1], -pivot[2])):
                jacks = body(k)
    # kickstand: from the back of the case down to the table
    k.box((0.044, 0.0045, 0.108), (0, 0.078, 0.0465), PANEL, "matte", r=0.0018, rot=(31, 0, 0))
    k.box((0.05, 0.012, 0.006), (0, 0.107, 0.003), DARK, "rubber", r=0.002)

    red_end = probe(k, RED, (0.055, -0.082, 0.0105), 28.0)
    black_end = probe(k, BLACK, (-0.068, -0.07, 0.0105), 150.0)
    k.tube([jacks[0], (jacks[0].x * 1.3 + 0.01, jacks[0].y - 0.035, 0.02), (0.075, -0.06, 0.004),
            (0.05, -0.102, 0.004), red_end], 0.0026, RED, "gloss", seg=8, samples=10)
    k.tube([jacks[1], (jacks[1].x - 0.004, jacks[1].y - 0.035, 0.02), (-0.05, -0.052, 0.004),
            (-0.085, -0.04, 0.004), black_end], 0.0026, BLACK, "gloss", seg=8, samples=10)


def body(k):
    # holster and face plate
    k.prism(round_rect(0.092, 0.188, 0.02, 5), 0.046, (0, 0, 0.098), YELLOW, "gloss", rot=(90, 0, 0),
            r=0.007, seg=2)
    k.prism(round_rect(0.078, 0.172, 0.012, 4), 0.01, (0, -0.0195, 0.098), PANEL, "matte", rot=(90, 0, 0),
            r=0.0015)
    # screen
    k.box((0.068, 0.004, 0.046), (0, -0.0254, 0.15), DARK, "gloss", r=0.003)
    k.box((0.06, 0.002, 0.037), (0, -0.028, 0.15), "#b4d3b0", "gloss", r=0.001)
    k.seg7("12.04", (0, -0.0292, 0.1475), 0.019, "#1b2b20", "matte", rot=(90, 0, 0))
    k.text("DC V", 0.0062, (0.019, -0.0292, 0.163), "#1b2b20", rot=(90, 0, 0))
    k.text("AUTO", 0.005, (-0.02, -0.0292, 0.163), "#1b2b20", rot=(90, 0, 0))
    # function buttons
    for i, col in enumerate(["#2f8cff", "#2f8cff", "#8b93a7"]):
        k.box((0.015, 0.005, 0.0085), (-0.021 + i * 0.021, -0.0252, 0.1185), col, "gloss", r=0.0022)
    # rotary dial
    cz = 0.077
    k.cyl(0.027, 0.005, (0, -0.0262, cz), "#4a5470", "matte", rot=(90, 0, 0), seg=40, bevel=0.0014)
    k.cyl(0.0185, 0.014, (0, -0.0325, cz), "#1c2233", "gloss", rot=(90, 0, 0), seg=32, bevel=0.003)
    k.box((0.009, 0.0032, 0.0295), (0, -0.0395, cz), "#394262", "gloss", r=0.0012, rot=(0, -38, 0))
    k.box((0.0026, 0.0012, 0.011), (-0.0056, -0.0418, cz + 0.0072), "#ffffff", "gloss", r=0.0005,
          rot=(0, -38, 0))
    for label, ang in (("OFF", 100), ("V~", 62), ("V=", 24), ("Ω", -16), ("mA", 140), ("A", 180), ("°C", -52)):
        a = math.radians(ang)
        k.text(label, 0.0058, (0.0332 * math.cos(a), -0.0248, cz + 0.0332 * math.sin(a)), "#e8ecf5",
               rot=(90, 0, 0))
    # jacks
    jacks = []
    for i, (x, col) in enumerate(((0.022, RED), (-0.022, "#3a4054"), (0.0, "#e8b019"))):
        k.ring(0.0078, 0.0042, 0.006, (x, -0.0262, 0.032), col, "gloss", rot=(90, 0, 0), seg=24)
        k.cyl(0.0042, 0.003, (x, -0.0238, 0.032), "#07090f", "matte", rot=(90, 0, 0), seg=16, bevel=0.0)
        if i < 2:
            # a plug in the jack
            k.cyl(0.0052, 0.017, (x, -0.0348, 0.032), col if i == 0 else BLACK, "gloss", rot=(90, 0, 0),
                  seg=20, bevel=0.0016)
            jacks.append(k.world((x, -0.043, 0.032)))
    k.text("COM", 0.0048, (-0.022, -0.0248, 0.0185), "#e8ecf5", rot=(90, 0, 0))
    k.text("VΩmA", 0.0048, (0.022, -0.0248, 0.0185), "#e8ecf5", rot=(90, 0, 0))
    k.text("10A", 0.0048, (0.0, -0.0248, 0.0185), "#e8ecf5", rot=(90, 0, 0))
    k.text("PC MASTER", 0.0072, (0, -0.0248, 0.1775), "#9fb4e8", rot=(90, 0, 0))
    return jacks
