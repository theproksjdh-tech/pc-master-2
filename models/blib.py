"""blib: a small modelling kit on top of Blender's bpy for the PC Master props.

Units are metres at real size. Blender is Z-up and a prop's front faces -Y, so after glTF export
(export_yup) Godot sees +Y up and the front facing +Z. The origin is the centre of the base: the prop
stands on z = 0 (y = 0 in Godot).

Colours are "#rrggbb" (sRGB). The vertex coloured material "kinds" share one material each, so a prop
has only a few surfaces (= draw calls) no matter how many colours it uses:
    matte  gloss  rubber  metal  chrome     colour comes from the vertex colour
    glow:#rrggbb[:strength]                 emissive (LEDs, screens)
    glass:#rrggbb:alpha[:roughness]         alpha blended (lenses, tanks, bottles)

Spinning parts (fans, a platter) are made inside `with k.group("spin_z_fan1", pivot=...)`: the viewer
turns nodes named spin_<axis>_<name> around their own origin.  <axis> is the Blender axis (x y z).
"""
import math
import os
import random
from array import array
from contextlib import contextmanager

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

VC_KINDS = {
    "matte": {"metallic": 0.0, "roughness": 0.55},
    "gloss": {"metallic": 0.0, "roughness": 0.24},
    "rubber": {"metallic": 0.0, "roughness": 0.82},
    "metal": {"metallic": 0.8, "roughness": 0.4},
    "chrome": {"metallic": 1.0, "roughness": 0.17},
}

FONT_PATHS = [
    "/usr/share/fonts/opentype/inter/Inter-Bold.otf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
]


def rgb(h):
    """'#rrggbb' -> (r, g, b) floats in sRGB."""
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def lin(c):
    """sRGB component -> linear."""
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def lin_rgb(h):
    return tuple(lin(c) for c in rgb(h))


def shade(h, f):
    """Lighten (f > 0) or darken (f < 0) a '#rrggbb' colour."""
    c = rgb(h)
    if f >= 0:
        c = [x + (1 - x) * f for x in c]
    else:
        c = [x * (1 + f) for x in c]
    return "#" + "".join("%02x" % max(0, min(255, round(x * 255))) for x in c)


def rad(a):
    return math.radians(a)


def seg_cap(seg, r):
    """Small round things do not need many sides (a phone never sees them): fewer segments for small radii."""
    return min(seg, max(8, int(9 + 650 * r)))


def circle_pts(r, n, z=None, phase=0.0, cx=0.0, cy=0.0):
    out = []
    for i in range(n):
        a = phase + i * 2 * math.pi / n
        p = (cx + r * math.cos(a), cy + r * math.sin(a))
        out.append(p if z is None else (p[0], p[1], z))
    return out


def arc(cx, cy, r, a0, a1, n):
    """2D arc points from angle a0 to a1 (degrees), inclusive."""
    return [(cx + r * math.cos(rad(a0 + (a1 - a0) * i / n)), cy + r * math.sin(rad(a0 + (a1 - a0) * i / n)))
            for i in range(n + 1)]


def round_rect(w, d, r, n=4, cx=0.0, cy=0.0):
    """CCW polygon of a w x d rectangle with rounded corners."""
    r = max(0.0, min(r, min(w, d) * 0.5 - 1e-6))
    hw, hd = w * 0.5, d * 0.5
    if r <= 0:
        return [(cx - hw, cy - hd), (cx + hw, cy - hd), (cx + hw, cy + hd), (cx - hw, cy + hd)]
    pts = []
    pts += arc(cx + hw - r, cy - hd + r, r, -90, 0, n)
    pts += arc(cx + hw - r, cy + hd - r, r, 0, 90, n)
    pts += arc(cx - hw + r, cy + hd - r, r, 90, 180, n)
    pts += arc(cx - hw + r, cy - hd + r, r, 180, 270, n)
    return pts


def catmull(points, samples):
    """Catmull-Rom spline through the points (Vectors), `samples` segments between two points."""
    p = [Vector(x) for x in points]
    if len(p) < 3 or samples <= 1:
        return p
    out = []
    ext = [p[0] + (p[0] - p[1])] + p + [p[-1] + (p[-1] - p[-2])]
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for s in range(samples):
            t = s / samples
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 +
                              (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(p[-1])
    return out


class Kit:
    """One prop being built. Create it, call the primitives, then finish() / export()."""

    def __init__(self, name, seed=1):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.name = name
        self.scene = bpy.context.scene
        self.col = self.scene.collection
        self.parts = {}
        self.pivots = {}
        self._group = "body"
        self._stack = [Matrix.Identity(4)]
        self._mats = {}
        self._n = 0
        self._font = None
        self.rng = random.Random(seed)

    # ------------------------------------------------------------ structure

    @contextmanager
    def place(self, at=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
        """Everything built inside is moved/rotated(degrees, XYZ)/scaled as one sub-assembly."""
        s = scale if isinstance(scale, (tuple, list)) else (scale, scale, scale)
        m = Matrix.LocRotScale(Vector(at), Euler([rad(a) for a in rot], "XYZ"), Vector(s))
        self._stack.append(self._stack[-1] @ m)
        try:
            yield
        finally:
            self._stack.pop()

    @contextmanager
    def group(self, name, pivot=(0, 0, 0)):
        """Parts built inside form a separate node with its origin at `pivot` (local coordinates)."""
        prev = self._group
        self._group = name
        self.pivots[name] = self._stack[-1] @ Vector(pivot)
        try:
            yield
        finally:
            self._group = prev

    def world(self, p):
        return self._stack[-1] @ Vector(p)

    # ------------------------------------------------------------ materials

    def material(self, spec):
        if spec in self._mats:
            return self._mats[spec]
        m = bpy.data.materials.new(spec.replace(":", "_").replace("#", ""))
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        if spec in VC_KINDS:
            prm = VC_KINDS[spec]
            vc = nt.nodes.new("ShaderNodeVertexColor")
            vc.layer_name = "Col"
            nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
            bsdf.inputs["Metallic"].default_value = prm["metallic"]
            bsdf.inputs["Roughness"].default_value = prm["roughness"]
            m.use_backface_culling = True
        else:
            bits = spec.split(":")
            if bits[0] == "glow":
                c = lin_rgb(bits[1])
                strength = float(bits[2]) if len(bits) > 2 else 1.0
                bsdf.inputs["Base Color"].default_value = (c[0] * 0.25, c[1] * 0.25, c[2] * 0.25, 1)
                bsdf.inputs["Emission Color"].default_value = (c[0], c[1], c[2], 1)
                bsdf.inputs["Emission Strength"].default_value = strength
                bsdf.inputs["Roughness"].default_value = 0.4
                m.use_backface_culling = True
            elif bits[0] == "glass":
                c = lin_rgb(bits[1])
                alpha = float(bits[2])
                rough = float(bits[3]) if len(bits) > 3 else 0.05
                bsdf.inputs["Base Color"].default_value = (c[0], c[1], c[2], 1)
                bsdf.inputs["Alpha"].default_value = alpha
                bsdf.inputs["Roughness"].default_value = rough
                m.use_backface_culling = True
                if hasattr(m, "surface_render_method"):
                    m.surface_render_method = "BLENDED"
            else:
                raise ValueError("unknown material spec " + spec)
        self._mats[spec] = m
        return m

    # ------------------------------------------------------------ core

    def _add(self, bm, color, kind, at=(0, 0, 0), rot=(0, 0, 0), smooth=True, sharp=50, wn=True):
        m = self._stack[-1] @ Matrix.LocRotScale(Vector(at), Euler([rad(a) for a in rot], "XYZ"), None)
        bm.transform(m)
        if m.determinant() < 0:
            bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
        self._n += 1
        me = bpy.data.meshes.new("p%04d" % self._n)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(self.material(kind))
        if kind in VC_KINDS:
            attr = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
            c = rgb(color)
            for d in attr.data:
                d.color_srgb = (c[0], c[1], c[2], 1.0)
            me.color_attributes.active_color_index = 0
            me.color_attributes.render_color_index = 0
        o = bpy.data.objects.new(me.name, me)
        self.col.objects.link(o)
        if smooth:
            me.shade_smooth()
            me.set_sharp_from_angle(angle=rad(sharp))
            if wn:
                mod = o.modifiers.new("wn", "WEIGHTED_NORMAL")
                mod.keep_sharp = True
                mod.weight = 60
        self.parts.setdefault(self._group, []).append(o)
        return o

    @staticmethod
    def _bevel(bm, width, seg, min_angle=40.0, edges=None):
        if width <= 0:
            return
        bm.normal_update()
        if edges is None:
            edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > rad(min_angle)]
        if edges:
            bmesh.ops.bevel(bm, geom=edges, offset=width, offset_type="OFFSET", segments=seg, profile=0.5,
                            affect="EDGES", clamp_overlap=True)

    # ------------------------------------------------------------ primitives

    def box(self, size, at=(0, 0, 0), color="#888888", kind="matte", r=None, seg=2, rot=(0, 0, 0),
            taper=None, **kw):
        """Rounded box centred at `at`. size = (x, y, z). taper=(sx, sy) shrinks the top face."""
        w, d, h = size
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=(w, d, h), verts=bm.verts)
        if taper:
            for v in bm.verts:
                if v.co.z > 0:
                    v.co.x *= taper[0]
                    v.co.y *= taper[1]
        if r is None:
            r = min(w, d, h) * 0.16
        r = min(r, min(w, d, h) * 0.49)
        self._bevel(bm, r, seg, min_angle=30)
        return self._add(bm, color, kind, at, rot, **kw)

    def cyl(self, r, h, at=(0, 0, 0), color="#888888", kind="matte", rot=(0, 0, 0), seg=32, bevel=None,
            bseg=1, r2=None, **kw):
        """Cylinder / cone frustum (radius r at the bottom, r2 at the top), axis = local Z, centred."""
        bm = bmesh.new()
        seg = seg_cap(seg, max(r, r2 or 0.0))
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r,
                              radius2=r if r2 is None else r2, depth=h)
        if bevel is None:
            bevel = min(r, h) * 0.12
        bevel = min(bevel, h * 0.49)
        self._bevel(bm, bevel, bseg, min_angle=45)
        return self._add(bm, color, kind, at, rot, **kw)

    def lathe(self, profile, at=(0, 0, 0), color="#888888", kind="matte", rot=(0, 0, 0), seg=32,
              closed=False, arc_deg=360.0, **kw):
        """Revolve [(radius, z), ...] around local Z. Go up on the outside; closed=True joins the ends."""
        seg = seg_cap(seg, max(p[0] for p in profile))
        bm = bmesh.new()
        full = arc_deg >= 359.9
        n = seg if full else seg + 1
        angs = [rad(arc_deg) * i / seg for i in range(n)]
        rings = []
        for (r, z) in profile:
            if r <= 1e-7:
                rings.append([bm.verts.new((0.0, 0.0, z))])
            else:
                rings.append([bm.verts.new((r * math.cos(a), r * math.sin(a), z)) for a in angs])
        pairs = list(zip(rings[:-1], rings[1:]))
        if closed:
            pairs.append((rings[-1], rings[0]))
        steps = seg if full else n - 1
        for a, b in pairs:
            for i in range(steps):
                j = (i + 1) % n
                if len(a) == 1 and len(b) == 1:
                    continue
                if len(a) == 1:
                    bm.faces.new((a[0], b[j], b[i]))
                elif len(b) == 1:
                    bm.faces.new((a[i], a[j], b[0]))
                else:
                    bm.faces.new((a[i], a[j], b[j], b[i]))
        if not full and closed:
            # close the two open ends of a partial revolution
            start = [ring[0] for ring in rings]
            end = [ring[-1] for ring in rings]
            bm.faces.new(list(reversed(start)))
            bm.faces.new(end)
        bm.normal_update()
        kw.setdefault("sharp", 40)
        return self._add(bm, color, kind, at, rot, **kw)

    def ring(self, r_out, r_in, h, at=(0, 0, 0), color="#888888", kind="matte", rot=(0, 0, 0), seg=32,
             bevel=None, **kw):
        """A washer / short pipe piece."""
        b = min((r_out - r_in), h) * 0.18 if bevel is None else bevel
        hh = h * 0.5
        prof = [(r_in, -hh), (r_out - b, -hh), (r_out, -hh + b), (r_out, hh - b), (r_out - b, hh),
                (r_in, hh)]
        return self.lathe(prof, at, color, kind, rot, seg, closed=True, **kw)

    def sphere(self, r, at=(0, 0, 0), color="#888888", kind="gloss", scale=(1, 1, 1), rot=(0, 0, 0),
               seg=20, rings=10, **kw):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r)
        bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
        kw.setdefault("wn", False)
        kw.setdefault("sharp", 60)
        return self._add(bm, color, kind, at, rot, **kw)

    def torus(self, R, r, at=(0, 0, 0), color="#888888", kind="matte", rot=(0, 0, 0), seg=32, rseg=6,
              arc_deg=360.0, **kw):
        """Torus around local Z (a full ring, or an arc of it)."""
        seg = seg_cap(seg, R)
        rseg = min(rseg, max(4, int(4 + 2000 * r)))
        bm = bmesh.new()
        full = arc_deg >= 359.9
        n = seg if full else seg + 1
        rings = []
        for i in range(n):
            a = rad(arc_deg) * i / seg
            ca, sa = math.cos(a), math.sin(a)
            ring = []
            for j in range(rseg):
                b = 2 * math.pi * j / rseg
                rr = R + r * math.cos(b)
                ring.append(bm.verts.new((rr * ca, rr * sa, r * math.sin(b))))
            rings.append(ring)
        for i in range(seg if full else n - 1):
            a, b = rings[i], rings[(i + 1) % n]
            for j in range(rseg):
                k = (j + 1) % rseg
                bm.faces.new((a[j], b[j], b[k], a[k]))
        if not full:
            bm.faces.new(rings[0])
            bm.faces.new(list(reversed(rings[-1])))
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        kw.setdefault("wn", False)
        kw.setdefault("sharp", 60)
        return self._add(bm, color, kind, at, rot, **kw)

    def tube(self, path, r, color="#222222", kind="rubber", seg=10, samples=8, caps=True, r_end=None,
             smooth_path=True, **kw):
        """A round cable / pipe through the path points (Catmull-Rom smoothed)."""
        seg = seg_cap(seg, r * 2.5)
        samples = max(2, int(round(samples * 0.7)))
        pts = catmull(path, samples) if smooth_path else [Vector(p) for p in path]
        clean = [pts[0]]
        for p in pts[1:]:
            if (p - clean[-1]).length > 1e-6:
                clean.append(p)
        pts = clean
        n = len(pts)
        tang = []
        for i in range(n):
            t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
            tang.append(t.normalized())
        ref = Vector((0, 0, 1)) if abs(tang[0].z) < 0.9 else Vector((1, 0, 0))
        nrm = (ref - tang[0] * ref.dot(tang[0])).normalized()
        bm = bmesh.new()
        rings = []
        for i in range(n):
            t = tang[i]
            nrm = (nrm - t * nrm.dot(t)).normalized()
            bi = t.cross(nrm)
            rr = r if r_end is None else r + (r_end - r) * i / (n - 1)
            rings.append([bm.verts.new(pts[i] + (nrm * math.cos(2 * math.pi * j / seg) +
                                                  bi * math.sin(2 * math.pi * j / seg)) * rr)
                          for j in range(seg)])
        for i in range(n - 1):
            a, b = rings[i], rings[i + 1]
            for j in range(seg):
                k = (j + 1) % seg
                bm.faces.new((a[j], a[k], b[k], b[j]))
        if caps:
            bm.faces.new(list(reversed(rings[0])))
            bm.faces.new(rings[-1])
        bm.normal_update()
        kw.setdefault("wn", False)
        kw.setdefault("sharp", 60)
        return self._add(bm, color, kind, (0, 0, 0), (0, 0, 0), **kw)

    def helix(self, R, r_wire, turns, height, at=(0, 0, 0), color="#999999", kind="metal", rot=(0, 0, 0),
              seg=8, steps_per_turn=12, phase=0.0):
        """A coil spring (or coiled cord) standing along local Z from z=0 to z=height."""
        n = max(3, int(turns * steps_per_turn))
        pts = []
        for i in range(n + 1):
            t = i / n
            a = phase + t * turns * 2 * math.pi
            pts.append((R * math.cos(a), R * math.sin(a), t * height))
        with self.place(at, rot):
            return self.tube(pts, r_wire, color, kind, seg=seg, samples=1, smooth_path=False)

    def coil_cord(self, path, R, r_wire, turns, color="#222222", kind="rubber", seg=6, steps_per_turn=10):
        """A spiral cord wound around a spline through `path` (e.g. a wrist strap lead)."""
        base = catmull(path, 24)
        lens = [0.0]
        for i in range(1, len(base)):
            lens.append(lens[-1] + (base[i] - base[i - 1]).length)
        total = lens[-1]
        n = int(turns * steps_per_turn)
        pts = []
        nrm = Vector((0, 0, 1))
        j = 0
        for s in range(n + 1):
            d = total * s / n
            while j < len(base) - 2 and lens[j + 1] < d:
                j += 1
            seg_len = max(1e-9, lens[j + 1] - lens[j])
            f = (d - lens[j]) / seg_len
            c = base[j].lerp(base[j + 1], f)
            t = (base[j + 1] - base[j]).normalized()
            nrm = (nrm - t * nrm.dot(t)).normalized()
            bi = t.cross(nrm)
            a = 2 * math.pi * turns * s / n
            pts.append(c + (nrm * math.cos(a) + bi * math.sin(a)) * R)
        return self.tube(pts, r_wire, color, kind, seg=seg, samples=1, smooth_path=False)

    def prism(self, pts, h, at=(0, 0, 0), color="#888888", kind="matte", rot=(0, 0, 0), r=0.0, seg=1,
              **kw):
        """Extrude a CCW 2D polygon by h along local Z, centred on z=0; r bevels the top/bottom edges."""
        bm = bmesh.new()
        base = [bm.verts.new((x, y, -h * 0.5)) for x, y in pts]
        f = bm.faces.new(base)
        res = bmesh.ops.extrude_face_region(bm, geom=[f])
        top = [v for v in res["geom"] if isinstance(v, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, vec=(0, 0, h), verts=top)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if r > 0:
            bm.normal_update()
            es = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > rad(75)]
            self._bevel(bm, min(r, h * 0.49), seg, edges=es)
        return self._add(bm, color, kind, at, rot, **kw)

    def rbox(self, w, d, h, at=(0, 0, 0), color="#888888", kind="matte", corner=0.004, r=None, seg=2, n=4,
             rot=(0, 0, 0), **kw):
        """A slab with rounded corners seen from above (and softly bevelled top/bottom)."""
        if r is None:
            r = min(corner, h) * 0.4
        return self.prism(round_rect(w, d, corner, n), h, at, color, kind, rot, r=r, seg=seg, **kw)

    def plate_hole(self, w, d, h, hole_r, at=(0, 0, 0), color="#222222", kind="matte", corner=0.008, n=32,
                   rot=(0, 0, 0), r=None, **kw):
        """A rounded square plate with a round hole (a fan frame)."""
        outer = []
        inner = []
        for i in range(n):
            a = 2 * math.pi * i / n
            ca, sa = math.cos(a), math.sin(a)
            # ray to the rounded square outline
            hw, hd = w * 0.5, d * 0.5
            t = min(hw / abs(ca) if abs(ca) > 1e-9 else 1e9, hd / abs(sa) if abs(sa) > 1e-9 else 1e9)
            x, y = ca * t, sa * t
            if abs(x) > hw - corner and abs(y) > hd - corner:
                cx, cy = math.copysign(hw - corner, x), math.copysign(hd - corner, y)
                lo, hi = 0.0, t
                for _ in range(30):
                    mid = (lo + hi) * 0.5
                    px, py = ca * mid, sa * mid
                    if math.hypot(px - cx, py - cy) > corner and (abs(px) > hw - corner and abs(py) > hd - corner):
                        hi = mid
                    else:
                        lo = mid
                x, y = ca * lo, sa * lo
            outer.append((x, y))
            inner.append((hole_r * ca, hole_r * sa))
        bm = bmesh.new()
        rings = []
        for z, poly in ((-h * 0.5, outer), (-h * 0.5, inner), (h * 0.5, outer), (h * 0.5, inner)):
            rings.append([bm.verts.new((x, y, z)) for x, y in poly])
        ob, ib, ot, it = rings
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((ot[i], ot[j], it[j], it[i]))
            bm.faces.new((ob[j], ob[i], ib[i], ib[j]))
            bm.faces.new((ob[i], ob[j], ot[j], ot[i]))
            bm.faces.new((ib[j], ib[i], it[i], it[j]))
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if r is None:
            r = h * 0.18
        bm.normal_update()
        es = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > rad(70)]
        self._bevel(bm, r, 1, edges=es)
        return self._add(bm, color, kind, at, rot, **kw)

    def quad(self, pts, color="#888888", kind="matte", **kw):
        """One flat polygon from 3D points (labels, thin decals)."""
        bm = bmesh.new()
        vs = [bm.verts.new(p) for p in pts]
        bm.faces.new(vs)
        bm.normal_update()
        kw.setdefault("wn", False)
        kw.setdefault("smooth", False)
        return self._add(bm, color, kind, (0, 0, 0), (0, 0, 0), **kw)

    def text(self, s, size, at, color="#222222", kind="matte", rot=(0, 0, 0), depth=0.00025,
             align="CENTER", max_w=None, wrap_r=None):
        """Flat lettering lying in the local XY plane, reading along +X, facing +Z.

        With wrap_r the lettering is bent around a cylinder of that radius standing on the local Z axis
        through `at`: it reads from the front (-Y), `at` being the centre of the cylinder's axis."""
        if self._font is None:
            for p in FONT_PATHS:
                if os.path.exists(p):
                    self._font = bpy.data.fonts.load(p)
                    break
        cu = bpy.data.curves.new("txt", "FONT")
        cu.body = s
        cu.size = size
        cu.align_x = align
        cu.align_y = "CENTER"
        cu.resolution_u = 2
        cu.extrude = depth * 0.5
        if self._font:
            cu.font = self._font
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
        if wrap_r:
            # subdivide long edges so the letters follow the curve
            for _ in range(2):
                long = [e for e in bm.edges if abs(e.verts[0].co.x - e.verts[1].co.x) > wrap_r * 0.12]
                if long:
                    bmesh.ops.subdivide_edges(bm, edges=long, cuts=1)
                    bmesh.ops.triangulate(bm, faces=list(bm.faces))
            for v in bm.verts:
                x, y, z = v.co
                a = x / wrap_r
                rr = wrap_r + z
                v.co = (rr * math.sin(a), -rr * math.cos(a), y)
        return self._add(bm, color, kind, at, rot, smooth=False, wn=False)

    def mesh(self, verts, faces, color="#888888", kind="matte", at=(0, 0, 0), rot=(0, 0, 0), fix_normals=True,
             **kw):
        """A custom polygon mesh (vertex list and face index lists)."""
        bm = bmesh.new()
        vs = [bm.verts.new(v) for v in verts]
        for f in faces:
            bm.faces.new([vs[i] for i in f])
        if fix_normals:
            bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.normal_update()
        return self._add(bm, color, kind, at, rot, **kw)

    def loft(self, rings, color="#888888", kind="matte", caps=True, **kw):
        """A surface through a series of cross-sections (lists of 3D points, all the same length)."""
        bm = bmesh.new()
        vr = [[bm.verts.new(p) for p in r] for r in rings]
        n = len(rings[0])
        for a, b in zip(vr, vr[1:]):
            for j in range(n):
                j2 = (j + 1) % n
                bm.faces.new((a[j], a[j2], b[j2], b[j]))
        if caps:
            bm.faces.new(list(reversed(vr[0])))
            bm.faces.new(vr[-1])
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.normal_update()
        kw.setdefault("wn", False)
        kw.setdefault("sharp", 40)
        return self._add(bm, color, kind, (0, 0, 0), (0, 0, 0), **kw)

    def ribbon(self, path, width, thick, color="#888888", kind="matte", up=(0, 0, 1), samples=8,
               smooth_path=True, **kw):
        """A flat strip (flex cable, zip tie, strap) along the path; `up` is the side the flat faces."""
        pts = catmull(path, samples) if smooth_path else [Vector(p) for p in path]
        clean = [pts[0]]
        for p in pts[1:]:
            if (p - clean[-1]).length > 1e-6:
                clean.append(p)
        pts = clean
        n = len(pts)
        upv = Vector(up).normalized()
        bm = bmesh.new()
        rings = []
        hw, ht = width * 0.5, thick * 0.5
        for i in range(n):
            t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            side = t.cross(upv)
            if side.length < 1e-6:
                side = t.cross(Vector((0, 1, 0)))
            side.normalize()
            nrm = side.cross(t).normalized()
            rings.append([bm.verts.new(pts[i] + side * a + nrm * b)
                          for a, b in ((-hw, -ht), (hw, -ht), (hw, ht), (-hw, ht))])
        for i in range(n - 1):
            a, b = rings[i], rings[i + 1]
            for j in range(4):
                k = (j + 1) % 4
                bm.faces.new((a[j], a[k], b[k], b[j]))
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.normal_update()
        kw.setdefault("wn", False)
        kw.setdefault("sharp", 40)
        return self._add(bm, color, kind, (0, 0, 0), (0, 0, 0), **kw)

    def screw(self, at, r=0.003, rot=(0, 0, 0), color="#c9ced8", kind="metal", slot="#3a404c"):
        """A screw head lying on a surface (its axis = local Z)."""
        with self.place(at, rot):
            self.cyl(r, r * 0.55, (0, 0, r * 0.27), color, kind, seg=12, bevel=r * 0.18, bseg=1)
            for a in (45, 135):
                self.box((r * 1.35, r * 0.28, r * 0.2), (0, 0, r * 0.56), slot, "matte", r=0.0,
                         rot=(0, 0, a))

    # ------------------------------------------------------------ 7-segment display

    SEG = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc",
           "7": "abc", "8": "abcdefg", "9": "abfgcd", "-": "g", "A": "abcefg", "B": "cdefg", "C": "afed",
           "D": "bcdeg", "E": "afged", "F": "afge", "H": "fgbce", "L": "fed", "P": "abefg", "U": "bcdef",
           "o": "cdeg", "n": "ceg", "r": "eg", "t": "fged", "°": "abfg", " ": ""}

    def seg7_width(self, s, h):
        w = 0.0
        for ch in s:
            w += h * (0.28 if ch in ".:" else 0.72)
        return w - h * 0.14

    def seg7(self, s, at, h, color="#35ffb4", kind=None, rot=(0, 0, 0), strength=1.6):
        """Seven-segment digits in the local XY plane (facing +Z), centred on `at`."""
        if kind is None:
            kind = "glow:%s:%s" % (color, strength)
        t = h * 0.12
        w = h * 0.5
        with self.place(at, rot):
            x = -self.seg7_width(s, h) * 0.5
            for ch in s:
                if ch in ".:":
                    ys = [-h * 0.5 + t * 0.5] if ch == "." else [-h * 0.18, h * 0.18]
                    for y in ys:
                        self.box((t, t, t * 0.35), (x + t * 0.5, y, t * 0.18), color, kind, r=0.0,
                                 smooth=False, wn=False)
                    x += h * 0.28
                    continue
                cx = x + w * 0.5
                segs = {"a": (cx, h * 0.5 - t * 0.5, w, t), "g": (cx, 0, w, t),
                        "d": (cx, -h * 0.5 + t * 0.5, w, t),
                        "f": (x + t * 0.5, h * 0.25, t, h * 0.5 - t * 0.6),
                        "b": (x + w - t * 0.5, h * 0.25, t, h * 0.5 - t * 0.6),
                        "e": (x + t * 0.5, -h * 0.25, t, h * 0.5 - t * 0.6),
                        "c": (x + w - t * 0.5, -h * 0.25, t, h * 0.5 - t * 0.6)}
                for k in self.SEG.get(ch, ""):
                    sx, sy, sw, sh = segs[k]
                    self.box((sw, sh, t * 0.35), (sx, sy, t * 0.18), color, kind, r=0.0, smooth=False,
                             wn=False)
                x += h * 0.72

    # ------------------------------------------------------------ finishing

    def finish(self):
        """Bake modifiers, join each group into one object and set the pivots."""
        dg = bpy.context.evaluated_depsgraph_get()
        out = []
        for gname, objs in self.parts.items():
            for o in objs:
                me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True,
                                                     depsgraph=dg)
                o.modifiers.clear()
                o.data = me
            for o in bpy.context.view_layer.objects:
                o.select_set(False)
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            if len(objs) > 1:
                bpy.ops.object.join()
            j = bpy.context.view_layer.objects.active
            j.name = gname
            j.data.name = gname
            piv = self.pivots.get(gname)
            if piv is not None:
                j.data.transform(Matrix.Translation(-piv))
                j.location = piv
            out.append(j)
        bpy.context.view_layer.update()
        return out

    def mesh_objects(self):
        return [o for o in self.scene.objects if o.type == "MESH"]

    def tris(self):
        n = 0
        for o in self.mesh_objects():
            o.data.calc_loop_triangles()
            n += len(o.data.loop_triangles)
        return n

    def bounds(self):
        lo = Vector((1e9, 1e9, 1e9))
        hi = -lo
        for o in self.mesh_objects():
            for v in o.data.vertices:
                p = o.matrix_world @ v.co
                lo = Vector(map(min, lo, p))
                hi = Vector(map(max, hi, p))
        return lo, hi

    def ground(self):
        """Move the whole prop so that its base sits on z=0 and it is centred on the origin in x/y."""
        lo, hi = self.bounds()
        off = Vector((-(lo.x + hi.x) * 0.5, -(lo.y + hi.y) * 0.5, -lo.z))
        for o in self.mesh_objects():
            o.location += off
        bpy.context.view_layer.update()
        # bake the offset into the body mesh, keep pivots as object locations
        for o in self.mesh_objects():
            if o.name in self.pivots:
                continue
            o.data.transform(Matrix.Translation(o.location))
            o.location = (0, 0, 0)
        bpy.context.view_layer.update()

    def _recode_colors(self, to_export):
        """Vertex colours: sRGB numbers in the file (for Godot), real colours in Blender (for renders)."""
        for o in self.mesh_objects():
            for attr in o.data.color_attributes:
                buf = array("f", [0.0]) * (len(attr.data) * 4)
                attr.data.foreach_get("color_srgb" if to_export else "color", buf)
                attr.data.foreach_set("color" if to_export else "color_srgb", buf)
            o.data.update()

    def export(self, path):
        """Writes the GLB. Godot's gl_compatibility renderer uses COLOR_0 as it is (without converting
        from linear), so the vertex colours are stored sRGB encoded. (In a Forward+ project set
        `vertex_color_is_srgb` on the materials; it does nothing in Compatibility.)"""
        os.makedirs(os.path.dirname(path), exist_ok=True)
        self._recode_colors(True)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True,
                                  export_vertex_color="MATERIAL", export_texcoords=False,
                                  export_normals=True, export_tangents=False, export_cameras=False,
                                  export_lights=False, export_animations=False, use_selection=False,
                                  export_extras=False)
        self._recode_colors(False)
