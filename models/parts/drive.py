"""Storage: 3.5\" HDD or 2.5\" SSD lying in the drive tray (connectors toward the rear, where the
game plugs the SATA cables), M.2 NVMe on the board under its heatsink."""
import spec as S

VARIANTS = {
    "sto_hdd_blue": {"kind": "hdd", "band": "#2f7ce8"},
    "sto_hdd_black": {"kind": "hdd", "band": "#23252d"},
    "sto_hdd_green": {"kind": "hdd", "band": "#38b764"},
    "sto_hdd_red": {"kind": "hdd", "band": "#e0372e"},
    "sto_ssd_black": {"kind": "ssd", "body": "#262a35", "band": "#e8453c"},
    "sto_ssd_silver": {"kind": "ssd", "body": "#c9ced8", "band": "#2f7ce8"},
    "sto_ssd_blue": {"kind": "ssd", "body": "#2455c8", "band": "#ffffff"},
    "sto_ssd_red": {"kind": "ssd", "body": "#c8302a", "band": "#ffffff"},
    "sto_nvme_basic": {"kind": "nvme", "band": "#2f7ce8", "sink": None},
    "sto_nvme_black": {"kind": "nvme", "band": "#e8453c", "sink": None},
    "sto_nvme_sink": {"kind": "nvme", "band": "#35d6ff", "sink": "#3a404e"},
}

TY = S.DRIVE_TRAY_Y


def hdd(k, v):
    x0, x1, z0, z1 = -0.2030, -0.0570, -0.0505, 0.0505
    y0, y1 = TY + 0.0002, TY + 0.0260
    k.slab(x0, x1, y0 + 0.004, y1, z0, z1, "#c4cad4", "alu", r=0.0028, seg=2)
    k.slab(x0 + 0.003, x1 - 0.003, y0, y0 + 0.0045, z0 + 0.003, z1 - 0.003, "#1f7d4d", "gloss", r=0.0005)
    # top lid details and label
    k.disc(0.036, 0.0008, ((x0 + x1) / 2 - 0.018, y1, 0.0), "#aab2bf", "alu", axis="y", seg=40)
    k.slab(x0 + 0.016, x1 - 0.022, y1, y1 + 0.0008, z0 + 0.012, z1 - 0.012, "#f4f6fa", "satin", r=0.0)
    k.slab(x0 + 0.016, x1 - 0.022, y1 + 0.0006, y1 + 0.0011, z1 - 0.030, z1 - 0.012, v["band"], "gloss", r=0.0)
    k.text("HARD DISK", 0.011, ((x0 + x1) / 2 - 0.006, y1 + 0.0013, z1 - 0.021), "#ffffff", rot=(-90, 0, 0),
           depth=0.0002, max_w=0.085)
    k.text("3.5\" 7200 RPM  SATA", 0.0065, ((x0 + x1) / 2 - 0.006, y1 + 0.001, -0.010), "#2b2f3a",
           rot=(-90, 0, 0), depth=0.0002, max_w=0.09)
    k.boxes([((x0 + 0.03 + i * 0.0028, y1 + 0.0009, -0.028), (0.0012 if i % 3 else 0.002, 0.0002, 0.010))
             for i in range(20)], "#2b2f3a")
    k.discs([(x, y1, z) for x in (x0 + 0.008, x1 - 0.008) for z in (z0 + 0.008, z1 - 0.008)], 0.0032, 0.0012,
            "#6c7482", "alu", axis="y")
    # side label facing the camera and screw holes
    k.slab(x0 + 0.020, x1 - 0.040, y0 + 0.007, y1 - 0.004, z1 - 0.0004, z1 + 0.0007, v["band"], "gloss", r=0.0)
    k.text("HDD", 0.011, ((x0 + x1) / 2 - 0.022, (y0 + y1) / 2 + 0.0015, z1 + 0.001), "#ffffff", depth=0.0003)
    k.discs([(x, y0 + 0.0095, z1) for x in (x0 + 0.010, x1 - 0.030, x1 - 0.010)], 0.0028, 0.0012, "#4a5060",
            "alu")
    # SATA connectors facing the rear
    k.slab(x1 - 0.001, x1 + 0.0040, y0 + 0.008, y0 + 0.016, -0.022, 0.026, "#14161d", "satin", r=0.0006)


def ssd(k, v):
    x0, x1, z0, z1 = -0.180, -0.080, -0.035, 0.035
    y0, y1 = TY + 0.0002, TY + 0.0078
    k.slab(x0, x1, y0, y1, z0, z1, v["body"], "satin", r=0.0022, seg=2)
    dark = v["body"] != "#c9ced8"
    k.slab(x0 + 0.005, x1 - 0.008, y1 - 0.0002, y1 + 0.0006, z0 + 0.005, z1 - 0.005,
           "#f4f6fa" if dark else "#262a35", "satin", r=0.0)
    ink = "#22252e" if dark else "#ffffff"
    top = y1 + 0.0008
    stripe = v["band"] if v["band"] != "#ffffff" else v["body"]
    k.slab(x0 + 0.005, x0 + 0.026, top - 0.0003, top, z0 + 0.005, z1 - 0.005, stripe, "gloss", r=0.0)
    k.text("SSD", 0.026, ((x0 + x1) / 2 + 0.008, top + 0.0002, -0.006), ink, rot=(-90, 0, 0), depth=0.0003,
           max_w=0.055)
    k.text("2.5\"  SATA III", 0.0090, ((x0 + x1) / 2 + 0.008, top + 0.0002, 0.018), ink, rot=(-90, 0, 0),
           depth=0.0002, max_w=0.06)
    k.discs([(x, y1, z) for x in (x0 + 0.0035, x1 - 0.0035) for z in (z0 + 0.0035, z1 - 0.0035)], 0.0018,
            0.0010, "#8d95a3", "alu", axis="y")
    # SATA connectors facing the rear
    k.slab(x1 - 0.0005, x1 + 0.0030, y0 + 0.0015, y1 + 0.0024, -0.022, 0.022, "#14161d", "satin", r=0.0006)


def nvme(k, v):
    mx, my = S.M2
    x0, x1 = mx - 0.040, mx + 0.040
    y0, y1 = my - 0.0108, my + 0.0108
    zb, zt = S.MB_Z + 0.0044, S.MB_Z + 0.0056
    k.plate([(x0 + 0.004, y0), (x1 + 0.002, y0), (x1 + 0.002, y1), (x0, y1), (x0, my - 0.0022),
             (x0 + 0.004, my - 0.0022)], zb, zt, "#1f7d4d" if v["band"] == "#2f7ce8" else "#15171e", "gloss", r=0.0)
    k.boxes([((x1 + 0.0035, y0 + 0.002 + i * 0.0018, (zb + zt) / 2), (0.004, 0.0009, 0.0010))
             for i in range(10) if i != 6], "#f4c150", "alu")
    chips = [((x0 + 0.020, my, zt + 0.0007), (0.016, 0.017, 0.0014)),
             ((x0 + 0.040, my, zt + 0.0007), (0.016, 0.017, 0.0014)),
             ((x0 + 0.062, my, zt + 0.0006), (0.012, 0.012, 0.0012))]
    if v["sink"] is None:
        k.boxes(chips, "#1a1d27")
        k.slab(x0 + 0.010, x0 + 0.054, y0 + 0.002, y1 - 0.002, zt + 0.0014, zt + 0.0017, "#f4f6fa", "satin",
               r=0.0)
        k.slab(x0 + 0.010, x0 + 0.022, y0 + 0.002, y1 - 0.002, zt + 0.0015, zt + 0.0018, v["band"], "gloss",
               r=0.0)
        k.text("NVMe", 0.0095, (x0 + 0.039, my, zt + 0.00185), "#22252e", depth=0.0001, max_w=0.028)
    else:
        # a flat heat spreader (it has to fit under the board's M.2 heatsink)
        k.slab(x0 + 0.005, x1 - 0.004, y0, y1, zt + 0.0002, zt + 0.0019, v["sink"], "alu", r=0.0006)
        k.boxes([((mx - 0.001, y0 + 0.0030 + i * 0.0039, zt + 0.0020), (0.066, 0.0018, 0.0003))
                 for i in range(5)], v["sink"], "alu")
        k.slab(x0 + 0.012, x0 + 0.052, my - 0.0042, my + 0.0042, zt + 0.0020, zt + 0.0022, v["band"], "gloss",
               r=0.0)
        k.text("NVMe", 0.0072, (x0 + 0.032, my, zt + 0.00225), "#14161d", depth=0.0001)
    # hold-down screw
    k.disc(0.0028, 0.0016, (x0 + 0.002, my, zt + 0.0008), "#d5d9e0", "alu", seg=14, bevel=0.0004)
    k.boxes([((x0 + 0.002, my, zt + 0.0017), (0.0044, 0.0008, 0.0003)),
             ((x0 + 0.002, my, zt + 0.0017), (0.0008, 0.0044, 0.0003))], "#4a5060")


def build(k, v):
    with k.node("body"):
        with k.case():
            {"hdd": hdd, "ssd": ssd, "nvme": nvme}[v["kind"]](k, v)
