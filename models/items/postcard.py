"""POST diagnostic card standing in a PCIe slot, showing a code on its red display."""

from items._parts import GOLD, SILVER, board, chip, electrolytic, smd, traces

VIEW = dict(az=24.0, el=19.0, fill=0.86)

CARD = "#2a3f96"
MB = "#1c6f49"
DARK = "#151a28"
WHITE = "#e8ecf8"


def build(k):
    # a strip of motherboard with the slot
    top = board(k, 0.162, 0.056, (0, 0, 0), color=MB, corner=0.004)
    traces(k, (0, 0.016, top), 0.15, 0.02, n=14)
    traces(k, (0, -0.016, top), 0.15, 0.02, n=12)
    k.box((0.108, 0.0115, 0.012), (0.004, 0, top + 0.006), "#242a3a", "gloss", r=0.0022)
    k.box((0.1, 0.0036, 0.001), (0.004, 0, top + 0.0122), "#05070c", "matte", r=0.0, smooth=False, wn=False)
    k.box((0.0085, 0.0125, 0.017), (0.0645, 0, top + 0.009), "#2f8cff", "gloss", r=0.0025)
    for x in (-0.062, 0.072):
        electrolytic(k, (x, -0.015, top), r=0.0038, h=0.009, sleeve="#1c2340")
    for i in range(10):
        smd(k, (-0.05 + i * 0.0095, 0.019, top), "r" if i % 2 else "c", rot=90, size=0.0034)
    # the card itself: built flat, then stood upright (its components face the front)
    with k.place((0.004, 0.0, top + 0.009), (90, 0, 0)):
        with k.place((0, 0.031, -0.0008)):
            face = board(k, 0.12, 0.062, (0, 0, 0), color=CARD, corner=0.0025, holes=False)
            traces(k, (0, 0, face), 0.12, 0.062, n=20, color="#5670d6")
            # gold edge contacts
            for i in range(30):
                x = -0.047 + i * 0.0031
                if 9 <= i <= 10:
                    continue
                k.box((0.0019, 0.0075, 0.0004), (x, -0.0272, face + 0.0001), GOLD, "metal", r=0.0, smooth=False,
                      wn=False)
            # display
            k.box((0.05, 0.033, 0.006), (-0.026, 0.006, face + 0.003), "#101218", "gloss", r=0.0014)
            k.box((0.045, 0.028, 0.0005), (-0.026, 0.006, face + 0.0061), "#1d0c10", "gloss", r=0.0)
            k.seg7("A2", (-0.026, 0.006, face + 0.0066), 0.022, "#ff4a3d", strength=2.6)
            # status LEDs
            for i, lab in enumerate(("12V", "5V", "3V3", "RST")):
                x = 0.0095 + i * 0.0135
                col = "#35ff8a" if i < 3 else "#ffd84d"
                k.box((0.004, 0.0032, 0.0018), (x, 0.022, face + 0.0009), col, "glow:%s:2.2" % col, r=0.0006,
                      seg=1)
                k.text(lab, 0.0038, (x, 0.0165, face + 0.0002), WHITE)
            chip(k, 0.018, 0.018, (0.0215, -0.0015, face), h=0.0024, pins=10)
            chip(k, 0.01, 0.006, (0.046, -0.01, face), pins=4, sides="y")
            electrolytic(k, (0.045, 0.006, face), r=0.0035, h=0.008)
            electrolytic(k, (0.0035, -0.013, face), r=0.0028, h=0.006)
            for i in range(7):
                smd(k, (-0.046 + i * 0.0062, -0.0165, face), "c" if i % 3 == 0 else "r", rot=90, size=0.0032)
            k.text("POST CARD", 0.0062, (0.03, -0.0172, face + 0.0002), WHITE)
            k.text("PCI-E / PCI", 0.0038, (-0.028, -0.0133, face + 0.0002), WHITE)
        # bracket
        k.box((0.0022, 0.074, 0.0125), (-0.0625, 0.034, 0.0015), SILVER, "metal", r=0.0007)
        k.box((0.012, 0.0022, 0.0125), (-0.067, 0.0705, 0.0015), SILVER, "metal", r=0.0007)
        k.cyl(0.0024, 0.0012, (-0.068, 0.072, 0.0015), DARK, "matte", rot=(90, 0, 0), seg=12, bevel=0.0)
        for i in range(4):
            k.box((0.0024, 0.0085, 0.003), (-0.0625, 0.012 + i * 0.014, 0.0015), DARK, "matte", r=0.0008, seg=1)
