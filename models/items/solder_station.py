"""Soldering station: control box with a temperature display, iron in a coil stand, brass wool, solder spool."""
import math

from mathutils import Vector

VIEW = dict(az=25.0, el=30.0, fill=0.86)

ORANGE = "#ff9a1f"
PANEL = "#222a40"
DARK = "#161b29"
BLUE = "#2f8cff"
STEEL = "#cfd6e2"


def build(k):
    station(k)
    jack = k.world((-0.098, -0.052, 0.025))
    end = stand(k)
    solder_spool(k)
    # iron cable: from the back of the iron down to the table and into the station's jack
    k.tube([end, end + Vector((0.003, 0.016, -0.012)), (0.062, 0.084, 0.035), (0.03, 0.093, 0.006),
            (-0.012, 0.06, 0.006), (-0.022, -0.035, 0.006), (-0.052, -0.088, 0.01),
            (jack.x, jack.y - 0.035, 0.024), jack], 0.0037, "#2b3040", "rubber", seg=8, samples=10)


def station(k):
    with k.place((-0.076, 0.012, 0)):
        for sx in (-1, 1):
            for sy in (-1, 1):
                k.cyl(0.009, 0.007, (sx * 0.048, sy * 0.042, 0.0035), DARK, "rubber", seg=16)
        k.rbox(0.128, 0.114, 0.082, (0, 0, 0.047), ORANGE, "gloss", corner=0.016, r=0.008, seg=2)
        # front panel
        k.box((0.114, 0.006, 0.066), (0, -0.0575, 0.047), PANEL, "matte", r=0.0028)
        # display
        k.box((0.062, 0.004, 0.032), (-0.02, -0.061, 0.062), DARK, "gloss", r=0.0022)
        k.box((0.056, 0.002, 0.0265), (-0.02, -0.0628, 0.062), "#072b28", "glow:#0b3d38:0.8", r=0.0008)
        k.seg7("350", (-0.0255, -0.0642, 0.062), 0.0185, "#4dffd0", rot=(90, 0, 0), strength=1.9)
        k.text("°C", 0.0085, (-0.0005, -0.0642, 0.057), "#4dffd0", "glow:#4dffd0:1.9", rot=(90, 0, 0))
        # big knob
        k.ring(0.0225, 0.0185, 0.004, (0.033, -0.062, 0.052), STEEL, "chrome", rot=(90, 0, 0), seg=40)
        k.cyl(0.018, 0.018, (0.033, -0.067, 0.052), "#f4f6fb", "gloss", rot=(90, 0, 0), seg=32, bevel=0.0035)
        k.box((0.0028, 0.0015, 0.011), (0.0386, -0.0765, 0.0602), ORANGE, "gloss", r=0.0006,
              rot=(0, 35, 0))
        for i in range(9):
            a = math.radians(210 - i * 30)
            k.cyl(0.0012, 0.0012, (0.033 + 0.0275 * math.cos(a), -0.061, 0.052 + 0.0275 * math.sin(a)),
                  "#e8ecf5", "matte", rot=(90, 0, 0), seg=10, bevel=0.0)
        # power switch and the iron jack
        k.box((0.017, 0.004, 0.012), (-0.042, -0.061, 0.029), DARK, "matte", r=0.0012)
        k.box((0.012, 0.0055, 0.0085), (-0.042, -0.0628, 0.029), "#ef4a52", "gloss", r=0.0016,
              rot=(12, 0, 0))
        k.ring(0.0105, 0.0055, 0.007, (-0.022, -0.0624, 0.022), STEEL, "chrome", rot=(90, 0, 0), seg=28)
        k.cyl(0.0056, 0.004, (-0.022, -0.0604, 0.022), "#05070c", "matte", rot=(90, 0, 0), seg=16, bevel=0.0)
        k.cyl(0.0058, 0.02, (-0.022, -0.074, 0.022), DARK, "rubber", rot=(90, 0, 0), seg=18, bevel=0.0012)
        k.text("PC MASTER", 0.0085, (0.012, -0.0607, 0.0215), "#9fb4e8", rot=(90, 0, 0))
        # vents on the top
        for i in range(6):
            k.box((0.0055, 0.052, 0.0012), (-0.035 + i * 0.014, 0.012, 0.0882), DARK, "matte", r=0.0005, seg=1)
        k.cyl(0.005, 0.004, (0.047, -0.04, 0.089), "#35d07f", "glow:#35d07f:2.0", seg=16, bevel=0.0012)


def stand(k):
    """The stand with the iron in it. Returns the world position of the iron's cable end."""
    base_x, base_y = 0.055, -0.03
    k.rbox(0.076, 0.102, 0.018, (base_x, base_y, 0.009), "#3c455e", "metal", corner=0.014, r=0.004)
    k.rbox(0.078, 0.104, 0.006, (base_x, base_y, 0.004), DARK, "rubber", corner=0.015, r=0.001)
    # brass wool in its cup
    cx, cy = base_x, base_y - 0.033
    k.ring(0.024, 0.02, 0.017, (cx, cy, 0.0255), "#2a3146", "metal", seg=36)
    k.cyl(0.021, 0.004, (cx, cy, 0.02), "#8a6a1f", "metal", seg=28, bevel=0.0)
    for i in range(12):
        a = k.rng.random() * 6.28
        r = k.rng.random() ** 0.5 * 0.013
        k.torus(0.0062 + k.rng.random() * 0.0022, 0.0011,
                (cx + math.cos(a) * r, cy + math.sin(a) * r, 0.0285 + k.rng.random() * 0.006), "#e8b847",
                "metal", rot=(k.rng.random() * 70 - 35, k.rng.random() * 70 - 35, 0), seg=12, rseg=4)
    # holder: the iron axis goes from the mouth of the coil (low, front) up and back
    low = Vector((base_x, base_y - 0.004, 0.035))
    high = Vector((base_x, base_y + 0.062, 0.105))
    axis = (high - low).normalized()
    tilt = math.degrees(math.atan2(axis.y, axis.z))  # rotation about X that turns +Z onto the axis
    # support bracket under the coil
    k.box((0.016, 0.008, 0.055), (base_x, base_y + 0.026, 0.036), "#3c455e", "metal", r=0.0025,
          rot=(-24, 0, 0))
    with k.place(tuple(low), (-tilt, 0, 0)):
        # coil funnel: wider at the mouth, along the local Z axis
        n, turns = 100, 8.5
        pts = []
        for i in range(n + 1):
            t = i / n
            rr = 0.0145 - 0.0055 * t
            a = t * turns * 2 * math.pi
            pts.append((rr * math.cos(a), rr * math.sin(a), 0.004 + t * 0.06))
        k.tube(pts, 0.0021, "#c4ccd9", "chrome", seg=6, samples=1, smooth_path=False)
        k.ring(0.0185, 0.0125, 0.006, (0, 0, 0.066), DARK, "gloss", seg=32)
        # the iron itself: tip down, handle up
        k.cyl(0.0012, 0.018, (0, 0, 0.003), "#d8a24a", "metal", seg=12, bevel=0.0, r2=0.0032)
        k.cyl(0.0052, 0.043, (0, 0, 0.0325), STEEL, "chrome", seg=20, bevel=0.0012)
        k.cyl(0.0092, 0.006, (0, 0, 0.055), STEEL, "metal", seg=24, bevel=0.0015)
        k.cyl(0.0108, 0.06, (0, 0, 0.088), BLUE, "gloss", seg=28, bevel=0.0028)
        for i in range(4):
            k.torus(0.0108, 0.0014, (0, 0, 0.068 + i * 0.0085), "#1d4f99", "rubber", seg=18, rseg=4)
        k.cyl(0.0095, 0.03, (0, 0, 0.133), DARK, "rubber", seg=24, bevel=0.003)
        k.cyl(0.0062, 0.016, (0, 0, 0.155), DARK, "rubber", seg=18, bevel=0.0015, r2=0.0046)
        end = k.world((0, 0, 0.163))
    return end


def solder_spool(k):
    """A spool of solder lying flat in front of the station with a tail of wire."""
    x, y = -0.012, -0.082
    for z in (0.0028, 0.033):
        k.ring(0.027, 0.0065, 0.0052, (x, y, z), "#232a3d", "gloss", seg=40)
    k.cyl(0.0215, 0.026, (x, y, 0.018), "#c5ccd8", "metal", seg=40, bevel=0.0012)
    for i in range(5):
        k.torus(0.0214, 0.0011, (x, y, 0.0078 + i * 0.0051), "#e6ebf3", "chrome", seg=24, rseg=4)
    k.cyl(0.0068, 0.036, (x, y, 0.018), "#ef4a52", "gloss", seg=20)
    k.tube([(x + 0.0205, y - 0.006, 0.02), (x + 0.032, y - 0.02, 0.012), (x + 0.028, y - 0.036, 0.002),
            (x + 0.006, y - 0.04, 0.0014), (x - 0.014, y - 0.036, 0.0014)], 0.0011, "#e6ebf3", "chrome",
           seg=6, samples=10)
