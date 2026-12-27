"""Parts kit: models/blib.py plus what the PC part models need.

All part models are authored in CASE coordinates (game.md): inside `with k.case():` every position and
size is x = case rear (+X) / front (-X), y = up, z = toward the open side, i.e. exactly the numbers the
game uses (Godot axes). Placing a part in the game is adding its GLB at the origin.

Node conventions (the world script relies on them):
  FAN_*    a fan rotor; node origin on the hub, spins about its LOCAL +Y axis (rotate_object_local(Vector3.UP, a))
  GLASS_*  transparent things (picking ignores them)
  PANEL    the case side panel (frame + its GLASS_side child) - hide it when the case is open
  SEAL     warranty sticker on GPU / PSU - hide it when the seal is broken
"""
import math
import os
import sys
from contextlib import contextmanager

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import blib  # noqa: E402  (imports bpy before bmesh)
from blib import rad, shade  # noqa: E402,F401
import bpy  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402

# softer metals: they stay readable on phones where there is little to reflect
blib.VC_KINDS.update({
    "alu": {"metallic": 0.55, "roughness": 0.34},
    "satin": {"metallic": 0.25, "roughness": 0.42},
    # unlit vertex colour (LED strips, logos): exported as KHR_materials_unlit, one material for all colours
    "led": {"metallic": 0.0, "roughness": 0.5},
})

FONT_GAME = os.path.join(HERE, "..", "..", "game", "art", "fonts", "RussoOne-Regular.ttf")
if os.path.exists(FONT_GAME):
    blib.FONT_PATHS.insert(0, os.path.abspath(FONT_GAME))

AXIS = {"x": (1, 0, 0), "-x": (-1, 0, 0), "y": (0, 1, 0), "-y": (0, -1, 0), "z": (0, 0, 1),
        "-z": (0, 0, -1)}
# Euler degrees (XYZ) turning local +Z onto the named case axis
AXIS_ROT = {"z": (0, 0, 0), "-z": (180, 0, 0), "x": (0, 90, 0), "-x": (0, -90, 0), "y": (-90, 0, 0),
            "-y": (90, 0, 0)}


class PK(blib.Kit):
    def __init__(self, name, seed=1):
        super().__init__(name, seed)
        self.spinners = {}
        self.parents = {}

    def material(self, spec):
        if spec == "led" and spec not in self._mats:
            m = bpy.data.materials.new("led")
            m.use_nodes = True
            nt = m.node_tree
            nt.nodes.remove(nt.nodes["Principled BSDF"])
            vc = nt.nodes.new("ShaderNodeVertexColor")
            vc.layer_name = "Col"
            nt.links.new(vc.outputs["Color"], nt.nodes["Material Output"].inputs["Surface"])
            m.use_backface_culling = True
            self._mats[spec] = m
        return super().material(spec)

    # ------------------------------------------------------------ structure

    @contextmanager
    def case(self):
        """Case coordinates: (x, y, z) here is (x, y, z) in Godot."""
        with self.place(rot=(90, 0, 0)):
            yield

    @contextmanager
    def node(self, name, parent=None):
        """Parts built inside become a separate node `name` (optionally a child of node `parent`)."""
        if parent:
            self.parents[name] = parent
        with self.group(name):
            yield

    @contextmanager
    def spinner(self, name, center, axis):
        """A FAN_* rotor at `center` spinning about case `axis`. Build it inside around the local origin
        with local +Z as the axis."""
        m = self._stack[-1]
        center_w = m @ Vector(center)
        axis_w = (m.to_3x3() @ Vector(AXIS[axis])).normalized()
        with self.group(name):
            self._stack.append(Matrix.Identity(4))
            try:
                yield
            finally:
                self._stack.pop()
        self.spinners[name] = (center_w, axis_w)

    # ------------------------------------------------------------ cheap primitives

    def flat(self, size, at, color, kind="matte", rot=(0, 0, 0)):
        """A 12-triangle box (tiny details)."""
        return self.box(size, at, color, kind, r=0.0, rot=rot, smooth=False, wn=False)

    def boxes(self, items, color, kind="matte"):
        """Many tiny boxes as one mesh: items = [(centre, size), ...] in the current frame."""
        bm = bmesh.new()
        for at, size in items:
            res = bmesh.ops.create_cube(bm, size=1.0)
            bmesh.ops.scale(bm, vec=size, verts=res["verts"])
            bmesh.ops.translate(bm, vec=at, verts=res["verts"])
        return self._add(bm, color, kind, smooth=False, wn=False)

    def discs(self, items, r, h, color, kind="matte", axis="z", seg=10):
        """Many small cylinders (pins, holes, lenses) as one mesh: items = [centre, ...]."""
        bm = bmesh.new()
        q = Euler([rad(a) for a in AXIS_ROT[axis]], "XYZ").to_matrix().to_4x4()
        for at in items:
            res = bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=h)
            bmesh.ops.transform(bm, matrix=Matrix.Translation(at) @ q, verts=res["verts"])
        return self._add(bm, color, kind, smooth=False, wn=False)

    def disc(self, r, h, at, color, kind="matte", axis="z", seg=20, bevel=0.0):
        if r < 0.0055:
            seg, bevel = min(seg, 10), 0.0
        return self.cyl(r, h, at, color, kind, rot=AXIS_ROT[axis], seg=seg, bevel=bevel, bseg=1)

    def plate(self, pts, z0, z1, color, kind="matte", r=0.0006, seg=1):
        """A polygon outline in x/y extruded from z0 to z1."""
        return self.prism(pts, z1 - z0, (0, 0, (z0 + z1) * 0.5), color, kind, r=r, seg=seg)

    def slab(self, x0, x1, y0, y1, z0, z1, color, kind="matte", r=None, seg=1, **kw):
        """A box given by its ranges (handy for layout numbers). Bevels too small to see are dropped."""
        size = (x1 - x0, y1 - y0, z1 - z0)
        if r is None:
            r = min(size) * 0.16 if min(size) > 0.006 else 0.0
        elif seg == 1 and r < 0.0009:
            r = 0.0
        if r <= 0:
            kw.setdefault("smooth", False)
            kw.setdefault("wn", False)
        return self.box(size, ((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5), color, kind, r=r, seg=seg,
                        **kw)

    def text(self, s, size, at, color="#222222", kind="matte", rot=(0, 0, 0), depth=0.00025, max_w=None,
             res=1, font=None):
        """Flat lettering in the local XY plane, reading along +X, facing +Z (font: a .ttf/.otf path)."""
        if self._font is None:
            for p in blib.FONT_PATHS:
                if os.path.exists(p):
                    self._font = bpy.data.fonts.load(p)
                    break
        face = bpy.data.fonts.load(font, check_existing=True) if font and os.path.exists(font) else self._font
        cu = bpy.data.curves.new("txt", "FONT")
        cu.body, cu.size, cu.align_x, cu.align_y = s, size, "CENTER", "CENTER"
        cu.resolution_u = res
        cu.extrude = depth * 0.5
        if face:
            cu.font = face
        o = bpy.data.objects.new("txt", cu)
        self.col.objects.link(o)
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg)
        bpy.data.objects.remove(o)
        bpy.data.curves.remove(cu)
        bm = bmesh.new()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        if max_w is not None and bm.verts:
            xs = [v.co.x for v in bm.verts]
            w = max(xs) - min(xs)
            if w > max_w:
                bmesh.ops.scale(bm, vec=(max_w / w, max_w / w, 1), verts=bm.verts)
        bm.transform(Matrix.Translation((0, 0, depth * 0.5)))
        # drop the hidden back faces of the extrusion
        bm.normal_update()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z < -0.5], context="FACES")
        return self._add(bm, color, kind, at, rot, smooth=False, wn=False)

    # ------------------------------------------------------------ fans

    def rotor(self, r_hub, r_tip, blades, depth, color, hub_color, ring=None, cap=None, kind="gloss",
              sweep=0.45, width=0.66):
        """Fan blades + hub around local +Z at the origin (use inside spinner)."""
        step = 2 * math.pi / blades
        nr, na = 4, 3
        th = 0.0011
        bm = bmesh.new()
        for b in range(blades):
            grid_t, grid_b = [], []
            for i in range(nr + 1):
                t = i / nr
                r = r_hub * 0.9 + (r_tip - r_hub * 0.9) * t
                a0 = b * step + sweep * step * t * t
                w = step * width * (0.78 + 0.34 * math.sin(math.pi * min(1.0, t * 0.85 + 0.1)))
                row_t, row_b = [], []
                for j in range(na + 1):
                    s = j / na
                    a = a0 + s * w
                    z = depth * 0.42 * (s - 0.5) * (1.0 - 0.15 * t)
                    row_t.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z + th * 0.5)))
                    row_b.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z - th * 0.5)))
                grid_t.append(row_t)
                grid_b.append(row_b)
            for i in range(nr):
                for j in range(na):
                    bm.faces.new((grid_t[i][j], grid_t[i + 1][j], grid_t[i + 1][j + 1], grid_t[i][j + 1]))
                    bm.faces.new((grid_b[i][j], grid_b[i][j + 1], grid_b[i + 1][j + 1], grid_b[i + 1][j]))
                bm.faces.new((grid_t[i][0], grid_b[i][0], grid_b[i + 1][0], grid_t[i + 1][0]))
                bm.faces.new((grid_t[i][na], grid_t[i + 1][na], grid_b[i + 1][na], grid_b[i][na]))
            for j in range(na):
                bm.faces.new((grid_t[nr][j], grid_b[nr][j], grid_b[nr][j + 1], grid_t[nr][j + 1]))
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        self._add(bm, color, kind, smooth=True, sharp=50, wn=False)
        self.cyl(r_hub, depth * 0.86, (0, 0, 0), hub_color, "gloss", seg=20, bevel=r_hub * 0.18, bseg=1)
        if cap:
            self.cyl(r_hub * 0.62, 0.0006, (0, 0, depth * 0.43 + 0.0003), cap, "satin", seg=20, bevel=0.0)
        if ring:
            self.torus(r_tip + 0.0006, 0.0011, (0, 0, 0), ring, "gloss", seg=28, rseg=6)

    def fan_frame(self, size, thick, color, center, axis, hole=None, screws=True, struts=True, back=1,
                  kind="matte", accent=None, corner=None, glow=None):
        """A square case/cooler fan frame centred at `center`, facing `axis`; `back` = +1 puts the motor
        struts on the far side (away from `axis`)."""
        hole = hole or size * 0.465
        with self.place(center, AXIS_ROT[axis]):
            self.plate_hole(size, size, thick, hole, (0, 0, 0), color, kind,
                            corner=corner or size * 0.085, n=32, r=min(0.0015, thick * 0.12))
            c = size * 0.5 - size * 0.075
            if screws:
                for sx in (-c, c):
                    for sy in (-c, c):
                        self.cyl(size * 0.026, 0.0008, (sx, sy, thick * 0.5), "#10131a", "matte", seg=10,
                                 bevel=0.0)
                        if accent:
                            self.ring(size * 0.047, size * 0.03, 0.001, (sx, sy, thick * 0.5), accent, "satin",
                                      seg=12, bevel=0.0002)
            if struts:
                zz = -back * thick * 0.38
                self.cyl(size * 0.13, 0.002, (0, 0, zz), color, kind, seg=20, bevel=0.0)
                for i in range(3):
                    a = i * 2 * math.pi / 3 + 0.5
                    self.box((hole * 1.02, size * 0.022, 0.0016),
                             (math.cos(a) * hole * 0.5, math.sin(a) * hole * 0.5, zz), color, kind,
                             r=0.0, rot=(0, 0, math.degrees(a)), smooth=False, wn=False)
            if glow:
                self.torus(hole + 0.0012, 0.0014, (0, 0, thick * 0.5), glow, "led", seg=40,
                           rseg=6)

    # ------------------------------------------------------------ finishing

    def finish(self):
        objs = super().finish()
        byname = {o.name: o for o in objs}
        for name, (c, a) in self.spinners.items():
            o = byname[name]
            q = Vector((0, 0, 1)).rotation_difference(a)
            o.rotation_mode = "QUATERNION"
            o.rotation_quaternion = q
            o.location = c
        bpy.context.view_layer.update()
        for child, parent in self.parents.items():
            ch, pa = byname[child], byname[parent]
            mw = ch.matrix_world.copy()
            ch.parent = pa
            ch.matrix_parent_inverse = pa.matrix_world.inverted()
            ch.matrix_world = mw
        bpy.context.view_layer.update()
        return objs
