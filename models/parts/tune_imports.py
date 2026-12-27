#!/usr/bin/env python3
"""Lighter Godot import for the part models: no LODs, no shadow meshes (halves the imported size).
Run after Godot has created the .import files, then import again:  python3 tune_imports.py <game dir>"""
import glob
import os
import sys

game = sys.argv[1]
n = 0
for path in glob.glob(os.path.join(game, "models", "parts", "*.glb.import")) + \
        glob.glob(os.path.join(game, "models", "room", "*.glb.import")):
    s = open(path).read()
    new = s
    for key in ("meshes/generate_lods", "meshes/create_shadow_meshes", "meshes/ensure_tangents"):
        new = new.replace(key + "=true", key + "=false")
    if new != s:
        open(path, "w").write(new)
        n += 1
print("tuned", n)
