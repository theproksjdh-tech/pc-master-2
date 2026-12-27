"""Hot-air rework station: unit with two displays and knobs, the gun in its holder and spare nozzles."""
import math

from mathutils import Vector

VIEW = dict(az=20.0, el=26.0, fill=0.86)

WHITE = "#e9edf5"
NAVY = "#1d2742"
BLUE = "#2f8cff"
DARK = "#161b29"
STEEL = "#cfd6e2"


def build(k):
    port = unit(k)
    back = gun(k)
    # air hose from the unit to the back of the gun
    k.tube([port, port + Vector((0, -0.04, -0.004)), (0.052, -0.135, 0.012), (0.116, -0.14, 0.012),
            (0.164, -0.085, 0.03), (back.x + 0.004, back.y - 0.01, back.z - 0.055), back],
           0.0086, "#262c3d", "rubber", seg=12, samples=12)


def unit(k):
    with k.place((-0.02, 0.01, 0)):
        for sx in (-1, 1):
            for sy in (-1, 1):
                k.cyl(0.01, 0.008, (sx * 0.064, sy * 0.052, 0.004), DARK, "rubber", seg=16)
        k.rbox(0.17, 0.142, 0.108, (0, 0, 0.062), WHITE, "gloss", corner=0.018, r=0.01, seg=2)
        k.box((0.152, 0.006, 0.09), (0, -0.0712, 0.062), NAVY, "matte", r=0.003)
        k.rbox(0.172, 0.144, 0.014, (0, 0, 0.106), BLUE, "gloss", corner=0.019, r=0.003)
        for x, value, col, label in ((-0.038, "380", "#ff6a4d", "°C"), (0.038, "55", "#4dffd0", "AIR")):
            k.box((0.064, 0.004, 0.032), (x, -0.0752, 0.082), DARK, "gloss", r=0.0022)
            k.box((0.058, 0.002, 0.0265), (x, -0.077, 0.082), "#1a1216", "gloss", r=0.0008)
            k.seg7(value, (x - 0.004, -0.0782, 0.082), 0.0185, col, rot=(90, 0, 0), strength=2.0)
            k.text(label, 0.0062, (x + 0.0215, -0.0784, 0.0745), col, "glow:%s:1.8" % col, rot=(90, 0, 0))
            # knob under each display
            k.ring(0.0172, 0.0138, 0.004, (x, -0.076, 0.044), STEEL, "chrome", rot=(90, 0, 0), seg=36)
            k.cyl(0.0135, 0.016, (x, -0.0805, 0.044), WHITE, "gloss", rot=(90, 0, 0), seg=28, bevel=0.0032)
            k.box((0.0024, 0.0014, 0.0085), (x + 0.0038, -0.089, 0.0495), "#ef4a52", "gloss", r=0.0005,
                  rot=(0, 34, 0))
        k.box((0.016, 0.004, 0.022), (-0.0615, -0.0755, 0.036), DARK, "matte", r=0.0012)
        k.box((0.011, 0.0055, 0.017), (-0.0615, -0.0773, 0.036), "#22b45e", "gloss", r=0.0022,
              rot=(10, 0, 0))
        k.ring(0.0135, 0.0088, 0.008, (0.062, -0.077, 0.032), STEEL, "chrome", rot=(90, 0, 0), seg=32)
        k.cyl(0.0095, 0.012, (0.062, -0.081, 0.032), DARK, "rubber", rot=(90, 0, 0), seg=20, bevel=0.002)
        k.text("PC MASTER  861", 0.0088, (-0.002, -0.0746, 0.0222), "#9fb4e8", rot=(90, 0, 0))
        # spare nozzles on a tray on the lid
        k.rbox(0.09, 0.042, 0.004, (-0.028, 0.026, 0.1145), DARK, "rubber", corner=0.008, r=0.0012)
        for i, (r, r2) in enumerate(((0.0075, 0.0055), (0.0068, 0.0038), (0.0072, 0.0026))):
            x = -0.055 + i * 0.027
            k.cyl(0.0086, 0.007, (x, 0.026, 0.12), STEEL, "chrome", seg=24, bevel=0.001)
            k.cyl(r, 0.02, (x, 0.026, 0.1325), STEEL, "metal", seg=24, bevel=0.0006, r2=r2)
            k.cyl(r2 * 0.62, 0.0006, (x, 0.026, 0.1428), "#0b0e16", "matte", seg=16, bevel=0.0)
        port = k.world((0.062, -0.088, 0.032))
    return port


def gun(k):
    """The hot-air handpiece standing in a holder on the right side. Returns the hose inlet (world)."""
    # holder bracket on the side of the unit
    k.box((0.014, 0.05, 0.028), (0.074, 0.005, 0.066), DARK, "gloss", r=0.004)
    k.ring(0.028, 0.0215, 0.02, (0.097, 0.005, 0.078), DARK, "gloss", seg=40)
    with k.place((0.097, 0.005, 0.074), (4, 0, 0)):
        k.cyl(0.0185, 0.088, (0, 0, -0.004), "#2a3146", "gloss", seg=36, bevel=0.005)
        k.cyl(0.0193, 0.016, (0, 0, -0.018), BLUE, "gloss", seg=36, bevel=0.002)
        for i in range(5):
            k.torus(0.0186, 0.001, (0, 0, -0.04 + i * 0.0042), DARK, "rubber", seg=30, rseg=5)
        k.cyl(0.0215, 0.012, (0, 0, 0.042), DARK, "gloss", seg=36, bevel=0.0028)
        k.cyl(0.0125, 0.056, (0, 0, 0.073), STEEL, "chrome", seg=32, bevel=0.0015)
        for i in range(3):
            k.torus(0.0127, 0.0012, (0, 0, 0.056 + i * 0.006), "#a7b0c0", "metal", seg=28, rseg=5)
        k.cyl(0.0105, 0.018, (0, 0, 0.108), STEEL, "metal", seg=28, bevel=0.001, r2=0.0072)
        k.cyl(0.0046, 0.0008, (0, 0, 0.1174), "#10131c", "matte", seg=18, bevel=0.0)
        k.cyl(0.0122, 0.022, (0, 0, -0.058), DARK, "rubber", seg=24, bevel=0.003, r2=0.0165)
        inlet = k.world((0, 0, -0.068))
    return inlet
