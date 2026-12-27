"""CH341A programmer with a ZIF socket, a ribbon cable and a SOIC clip biting a BIOS chip on a board."""
import math

from mathutils import Vector

from items._parts import BLACK_IC, GOLD, SILVER, board, chip, electrolytic, header, smd, traces

VIEW = dict(az=16.0, el=40.0, fill=0.86)

PCB = "#22306e"
ZIF = "#22a36a"
RED = "#ef4a52"
DARK = "#151a28"
GRAY = "#aab3c4"


def build(k):
    zif_top, adapter = programmer(k)
    clip_top = target(k)
    # ribbon cable: 8 wires, pin 1 red, from the adapter to the clip
    for i in range(8):
        col = RED if i == 0 else ("#8d97ab" if i % 2 else GRAY)
        o = (i - 3.5) * 0.0021
        a = adapter + Vector((o, 0, 0))
        b = clip_top + Vector((o * 0.95, 0, 0))
        k.ribbon([a, a + Vector((0, 0.008, 0.022)), Vector((0.004 + o, 0.014, 0.062 - i * 0.0003)),
                  b + Vector((0, -0.012, 0.028)), b + Vector((0, 0.0, 0.008)), b], 0.0018, 0.0009, col,
                 "gloss", samples=8)


def programmer(k):
    """The programmer board on the left. Returns (top of the ZIF socket, cable start)."""
    with k.place((-0.034, -0.016, 0), (0, 0, 8)):
        top = board(k, 0.072, 0.033, (0, 0, 0.0035), color=PCB, corner=0.0025)
        for x in (-0.03, 0.03):
            k.cyl(0.0022, 0.0035, (x, 0, 0.00175), DARK, "rubber", seg=12)
        traces(k, (0, 0, top), 0.072, 0.033, n=10, color="#4a63c9")
        # USB plug
        k.box((0.016, 0.0125, 0.0046), (-0.0425, 0, top + 0.0007), SILVER, "chrome", r=0.0005)
        for y in (-0.003, 0.003):
            k.box((0.004, 0.0022, 0.0006), (-0.046, y, top + 0.0031), DARK, "matte", r=0.0, smooth=False,
                  wn=False)
        k.box((0.006, 0.013, 0.005), (-0.032, 0, top + 0.001), "#d9dfea", "matte", r=0.001)
        # controller, crystal, passives
        chip(k, 0.0175, 0.0078, (-0.0125, -0.001, top), h=0.0024, pins=14, sides="y", label="CH341A",
             label_size=0.0038)
        k.box((0.0088, 0.004, 0.0032), (-0.0125, 0.0105, top + 0.0016), SILVER, "chrome", r=0.0016)
        for i in range(5):
            smd(k, (-0.022 + i * 0.0045, -0.0115, top), "c" if i % 2 else "r", rot=90, size=0.0032)
        electrolytic(k, (-0.0225, 0.008, top), r=0.0027, h=0.0052)
        k.cyl(0.0017, 0.0014, (-0.004, 0.0115, top + 0.0007), "#ff5a4d", "glow:#ff5a4d:2.5", seg=12,
              bevel=0.0005)
        header(k, (0.0035, 0.0105, top), 3, pitch=0.0028, h=0.005)
        k.box((0.0055, 0.0034, 0.0058), (0.0021, 0.0105, top + 0.0062), "#ffc629", "gloss", r=0.0008)
        k.text("CH341A PRO", 0.0041, (-0.011, -0.0067, top + 0.0002), "#e8ecf8")
        # ZIF socket with its lever
        k.box((0.028, 0.02, 0.0075), (0.021, -0.001, top + 0.0038), ZIF, "gloss", r=0.0014)
        zt = top + 0.0075
        for i in range(8):
            for y in (-0.0058, 0.0038):
                k.box((0.0016, 0.0036, 0.0006), (0.0115 + i * 0.0027, y, zt + 0.0001), "#0a4a2d", "matte",
                      r=0.0, smooth=False, wn=False)
        k.tube([(0.0365, -0.005, top + 0.005), (0.04, -0.012, top + 0.011), (0.043, -0.02, top + 0.021)],
               0.0011, SILVER, "chrome", seg=8, samples=4)
        k.sphere(0.0028, (0.0432, -0.0205, top + 0.022), RED, "gloss", seg=14, rings=8)
        # little adapter board standing in the socket
        k.box((0.022, 0.0115, 0.0018), (0.018, 0.0, zt + 0.0035), "#1a1f2b", "gloss", r=0.0005)
        for i in range(8):
            k.box((0.0009, 0.009, 0.0052), (0.0095 + i * 0.0024, 0.0, zt + 0.0012), GOLD, "metal", r=0.0,
                  smooth=False, wn=False)
        k.box((0.0215, 0.004, 0.0045), (0.018, 0.0025, zt + 0.0062), "#232a3d", "matte", r=0.0008)
        return k.world((0.018, 0.0, zt)), k.world((0.018, 0.0025, zt + 0.0085))


def target(k):
    """A corner of a motherboard with the BIOS chip in the clip's jaws. Returns where the cable ends."""
    with k.place((0.042, 0.036, 0), (0, 0, -6)):
        top = board(k, 0.07, 0.056, (0, 0, 0), color="#1d7a50", corner=0.003)
        traces(k, (0, 0, top), 0.07, 0.056, n=18)
        chip(k, 0.015, 0.015, (0.019, 0.012, top), pins=9)
        chip(k, 0.008, 0.01, (-0.022, 0.012, top), pins=5, sides="y")
        for i in range(6):
            smd(k, (-0.028 + i * 0.0052, -0.018, top), "r" if i % 3 else "c", rot=90)
        for i in range(2):
            electrolytic(k, (0.022 + i * 0.008, -0.016, top), r=0.0032, h=0.008, sleeve="#20305c")
        k.text("BIOS", 0.0055, (-0.0145, -0.0035, top + 0.0002), "#e8ecf8")
        chip(k, 0.0085, 0.0085, (0, -0.001, top), h=0.0024, pins=4, sides="x", label="25Q64",
             label_size=0.0023)
        # the clip: two red plastic jaws around the chip with a spring between them
        for s in (-1, 1):
            with k.place((s * 0.0068, -0.001, top), (0, s * 9, 0)):
                k.box((0.0036, 0.0125, 0.017), (s * 0.0004, 0, 0.0095), RED, "gloss", r=0.0012)
                k.box((0.0032, 0.0105, 0.016), (s * 0.0022, 0, 0.0235), RED, "gloss", r=0.0011)
                k.box((0.0048, 0.0128, 0.004), (s * 0.0031, 0, 0.031), "#c23640", "gloss", r=0.0014)
                for i in range(4):
                    k.box((0.0014, 0.0014, 0.0058), (-s * 0.0018, -0.0041 + i * 0.0027, 0.0028), GOLD, "metal",
                          r=0.0, smooth=False, wn=False)
        k.torus(0.0034, 0.001, (0, -0.001, top + 0.016), SILVER, "chrome", rot=(90, 0, 0), seg=18)
        k.box((0.0135, 0.0075, 0.006), (0, -0.001, top + 0.026), DARK, "matte", r=0.0014)
        k.box((0.0028, 0.0028, 0.0012), (-0.0045, -0.0045, top + 0.0295), RED, "gloss", r=0.0005)
        return k.world((0, -0.001, top + 0.029))
