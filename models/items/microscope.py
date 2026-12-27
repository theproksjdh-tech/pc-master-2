"""Stereo inspection microscope: base with a board under the lens, post, focus knobs, two eyepieces."""
import math

from blib import round_rect
from items._parts import board, chip, smd, header

VIEW = dict(az=38.0, el=20.0, fill=0.86)

WHITE = "#e9edf5"
BLUE = "#2f8cff"
DARK = "#1c2233"
RUBBER = "#141822"


def build(k):
    # base
    k.rbox(0.19, 0.235, 0.028, (0, 0, 0.014), WHITE, "gloss", corner=0.028, seg=2)
    k.rbox(0.192, 0.237, 0.009, (0, 0, 0.0075), BLUE, "gloss", corner=0.029, r=0.0015)
    k.text("PC MASTER", 0.0125, (0, -0.119, 0.019), DARK, rot=(90, 0, 0))
    # stage with two clips and a board under the objective
    k.cyl(0.062, 0.006, (0, -0.035, 0.031), "#2a3146", "gloss", seg=56, bevel=0.0018)
    k.cyl(0.047, 0.0016, (0, -0.035, 0.0348), "#dde3ee", "matte", seg=56, bevel=0.0004)
    for sx in (-1, 1):
        k.cyl(0.0052, 0.007, (sx * 0.048, -0.01, 0.0375), "#c8cfdb", "chrome", seg=20, bevel=0.0012)
        k.box((0.028, 0.0055, 0.0013), (sx * 0.034, -0.018, 0.0418), "#c8cfdb", "chrome", r=0.0004,
              rot=(0, 0, sx * -30))
    top = board(k, 0.054, 0.038, (0, -0.037, 0.0356), holes=False)
    chip(k, 0.014, 0.014, (-0.008, -0.036, top), pins=7)
    chip(k, 0.008, 0.008, (0.014, -0.044, top), pins=4, sides="y")
    header(k, (0.012, -0.026, top), 6, axis="x", h=0.004)
    for i in range(7):
        smd(k, (-0.022 + i * 0.0055, -0.052, top), "c" if i % 3 else "r", rot=90)
    for i in range(4):
        smd(k, (0.021, -0.036 + i * 0.0048, top), "r")
    # dimmer knob on the base
    k.cyl(0.011, 0.012, (0.07, -0.085, 0.034), DARK, "gloss", seg=28, bevel=0.0025)
    k.box((0.0018, 0.0075, 0.0012), (0.07, -0.0888, 0.0405), BLUE, "gloss", r=0.0004)
    # post
    k.cyl(0.0135, 0.02, (0, 0.083, 0.037), DARK, "gloss", seg=32, bevel=0.003)
    k.cyl(0.0105, 0.275, (0, 0.083, 0.175), "#cdd4df", "chrome", seg=32, bevel=0.0015)
    k.cyl(0.013, 0.012, (0, 0.083, 0.315), DARK, "gloss", seg=32, bevel=0.0028)
    # focus carriage with its two knurled knobs
    k.box((0.044, 0.046, 0.075), (0, 0.083, 0.232), DARK, "gloss", r=0.007, seg=2)
    for sx in (-1, 1):
        x = sx * 0.031
        k.cyl(0.023, 0.014, (x, 0.083, 0.225), RUBBER, "rubber", rot=(0, 90, 0), seg=36, bevel=0.0022)
        k.cyl(0.0105, 0.004, (x + sx * 0.0085, 0.083, 0.225), "#c8cfdb", "chrome", rot=(0, 90, 0), seg=24,
              bevel=0.0008)
        for i in range(14):
            a = i * 2 * math.pi / 14
            k.box((0.0125, 0.0026, 0.0026), (x, 0.083 + math.cos(a) * 0.0232, 0.225 + math.sin(a) * 0.0232),
                  "#2b3244", "rubber", r=0.0, rot=(math.degrees(a), 0, 0), smooth=False, wn=False)
    # arm towards the head
    k.box((0.038, 0.078, 0.028), (0, 0.043, 0.249), WHITE, "gloss", r=0.009, seg=2)
    # head body
    k.rbox(0.105, 0.074, 0.052, (0, -0.012, 0.249), WHITE, "gloss", corner=0.02, r=0.01, seg=2)
    k.rbox(0.107, 0.076, 0.012, (0, -0.012, 0.236), BLUE, "gloss", corner=0.021, r=0.002)
    # zoom knob on top
    k.cyl(0.02, 0.013, (0, 0.006, 0.2815), DARK, "rubber", seg=36, bevel=0.0028)
    k.cyl(0.0085, 0.002, (0, 0.006, 0.2885), "#c8cfdb", "chrome", seg=20, bevel=0.0005)
    k.box((0.0022, 0.009, 0.0012), (0, -0.0105, 0.2884), BLUE, "gloss", r=0.0004)
    k.text("x45", 0.012, (0, -0.0495, 0.254), DARK, rot=(90, 0, 0))
    # objective and ring light
    k.cyl(0.027, 0.03, (0, -0.033, 0.208), DARK, "gloss", seg=40, bevel=0.0035)
    k.ring(0.043, 0.027, 0.012, (0, -0.033, 0.187), "#dfe4ee", "gloss", seg=48)
    k.ring(0.040, 0.030, 0.0012, (0, -0.033, 0.1806), "#ffffff", "glow:#e6f4ff:1.5", seg=48, bevel=0.0003)
    k.cyl(0.014, 0.004, (0, -0.033, 0.191), "#6fb6ff", "glass:#6fb6ff:0.7", seg=28, bevel=0.001)
    # two eyepieces leaning towards the viewer
    for sx in (-1, 1):
        with k.place((sx * 0.028, -0.03, 0.268), (38, 0, sx * -4)):
            k.cyl(0.0175, 0.042, (0, 0, 0.016), DARK, "gloss", seg=32, bevel=0.002)
            k.ring(0.0195, 0.015, 0.007, (0, 0, 0.04), "#c8cfdb", "chrome", seg=32)
            k.lathe([(0.0165, 0.042), (0.0185, 0.046), (0.0232, 0.063), (0.0235, 0.066), (0.0206, 0.067),
                     (0.0168, 0.058), (0.0145, 0.05)], (0, 0, 0), RUBBER, "rubber", seg=32)
            k.cyl(0.0145, 0.002, (0, 0, 0.05), "#3b82f6", "glass:#5aa2ff:0.75", seg=28, bevel=0.0004)
    # power cable at the back
    k.cyl(0.006, 0.014, (-0.05, 0.119, 0.016), RUBBER, "rubber", rot=(90, 0, 0), seg=16)
    k.tube([(-0.05, 0.125, 0.016), (-0.052, 0.152, 0.008), (-0.085, 0.16, 0.004), (-0.11, 0.13, 0.004)],
           0.0038, RUBBER, "rubber", seg=8, samples=10)
