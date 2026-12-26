"""FROSTBOUND — M1 Blender kit generator (original low-poly assets).

HOW TO RUN: open Blender -> Scripting workspace -> open this file -> Run Script.
It never modifies existing scene objects: it creates meshes from raw vertex data, exports
one .glb per asset into this folder, then removes the temporary objects/materials again.
Exports: Frostbound_Campfire.glb, Frostbound_Spruce.glb, Frostbound_WoodPile.glb
(glTF Y-up, 1 Blender unit = 1 Stud when imported with scale 1).

IMPORT STATUS: exported and verified on disk (M1); import into Roblox Studio is PENDING because
the FROSTBOUND place is still unpublished (no Open Cloud asset permission yet). Import later via
Studio's 3D Importer (Model tab -> Import 3D) or publish the place and use the asset upload flow.
"""

import bpy, math, os
from mathutils import Vector

OUT = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else r"C:\Users\msto0\OneDrive\Desktop\FROSTBOUND_Design_Pack\FROSTBOUND\assets\blender"
os.makedirs(OUT, exist_ok=True)


def make_mat(name, rgb, rough=0.85, emission=None, emit_strength=5.0):
    mat = bpy.data.materials.get("FB_" + name)
    if mat is None:
        mat = bpy.data.materials.new("FB_" + name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_strength
    mat.diffuse_color = (rgb[0], rgb[1], rgb[2], 1.0)
    return mat


class MB:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.mats = []
        self.mat_idx = []

    def add(self, verts, faces, mat):
        base = len(self.verts)
        self.verts.extend(verts)
        if mat not in self.mats:
            self.mats.append(mat)
        mi = self.mats.index(mat)
        for f in faces:
            self.faces.append(tuple(base + i for i in f))
            self.mat_idx.append(mi)

    def build(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        for m in self.mats:
            mesh.materials.append(m)
        for poly, mi in zip(mesh.polygons, self.mat_idx):
            poly.material_index = mi
        mesh.validate(verbose=False)
        mesh.update()
        return bpy.data.objects.new(name, mesh)


def basis(axis):
    a = axis.normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(a.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    u = a.cross(ref).normalized()
    v = a.cross(u).normalized()
    return u, v


def tube(p1, p2, r1, r2, sides, rot=0.0):
    p1 = Vector(p1)
    p2 = Vector(p2)
    axis = p2 - p1
    u, v = basis(axis)
    verts = []
    for i in range(sides):
        ang = rot + 2.0 * math.pi * i / sides
        d = u * math.cos(ang) + v * math.sin(ang)
        verts.append(tuple(p1 + d * r1))
        verts.append(tuple(p2 + d * r2))
    faces = []
    for i in range(sides):
        a = 2 * i
        b = 2 * ((i + 1) % sides)
        faces.append((a, b, b + 1, a + 1))
    faces.append(tuple(range(0, 2 * sides, 2))[::-1])
    faces.append(tuple(range(1, 2 * sides, 2)))
    return verts, faces


def cone(cx, cy, base_z, height, radius, sides, rot=0.0, top_radius=0.0):
    verts = []
    faces = []
    base = []
    top = []
    for i in range(sides):
        ang = rot + 2.0 * math.pi * i / sides
        verts.append((cx + math.cos(ang) * radius, cy + math.sin(ang) * radius, base_z))
        base.append(len(verts) - 1)
    if top_radius > 1e-6:
        for i in range(sides):
            ang = rot + 2.0 * math.pi * i / sides
            verts.append((cx + math.cos(ang) * top_radius, cy + math.sin(ang) * top_radius, base_z + height))
            top.append(len(verts) - 1)
        for i in range(sides):
            faces.append((base[i], base[(i + 1) % sides], top[(i + 1) % sides], top[i]))
        faces.append(tuple(top))
    else:
        apex = len(verts)
        verts.append((cx, cy, base_z + height))
        for i in range(sides):
            faces.append((base[i], base[(i + 1) % sides], apex))
    faces.append(tuple(base)[::-1])
    return verts, faces


PHI = (1.0 + math.sqrt(5.0)) / 2.0
ICO_V = [(-1, PHI, 0), (1, PHI, 0), (-1, -PHI, 0), (1, -PHI, 0), (0, -1, PHI), (0, 1, PHI), (0, -1, -PHI), (0, 1, -PHI), (PHI, 0, -1), (PHI, 0, 1), (-PHI, 0, -1), (-PHI, 0, 1)]
ICO_F = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]


def rock(cx, cy, cz, sx, sy, sz, rot=0.0):
    verts = []
    c, s = math.cos(rot), math.sin(rot)
    for (x, y, z) in ICO_V:
        l = math.sqrt(x * x + y * y + z * z)
        x, y, z = x / l, y / l, z / l
        x, y = x * sx, y * sy
        rx, ry = x * c - y * s, x * s + y * c
        verts.append((cx + rx, cy + ry, cz + z * sz))
    return verts, list(ICO_F)


M_STONE_A = make_mat("StoneA", (0.34, 0.37, 0.43), 0.9)
M_STONE_B = make_mat("StoneB", (0.25, 0.28, 0.33), 0.9)
M_LOG_A = make_mat("LogA", (0.36, 0.26, 0.19), 0.9)
M_LOG_B = make_mat("LogB", (0.47, 0.35, 0.25), 0.9)
M_LOG_END = make_mat("LogEnd", (0.62, 0.49, 0.34), 0.9)
M_EMBER = make_mat("Ember", (0.9, 0.25, 0.05), 0.7, emission=(1.0, 0.32, 0.06), emit_strength=6.0)
M_FLAME = make_mat("Flame", (1.0, 0.55, 0.15), 0.6, emission=(1.0, 0.52, 0.12), emit_strength=9.0)
M_FLAME_CORE = make_mat("FlameCore", (1.0, 0.82, 0.4), 0.6, emission=(1.0, 0.8, 0.4), emit_strength=12.0)
M_BARK = make_mat("Bark", (0.24, 0.17, 0.13), 0.95)
M_PINE_DARK = make_mat("PineDark", (0.10, 0.24, 0.21), 0.9)
M_PINE = make_mat("Pine", (0.15, 0.31, 0.26), 0.9)
M_SNOW = make_mat("Snow", (0.86, 0.91, 0.95), 0.8)
M_SNOW_CAP = make_mat("SnowCap", (0.80, 0.87, 0.93), 0.8)


def build_campfire():
    mb = MB()
    for i in range(8):
        a = i / 8.0 * math.pi * 2.0
        r = 3.25 + (0.12 if i % 2 == 0 else -0.08)
        v, f = rock(math.cos(a) * r, math.sin(a) * r, 0.38, 0.68, 0.58, 0.44 + 0.08 * ((i * 37) % 3), rot=a * 1.7)
        mb.add(v, f, M_STONE_A if i % 2 == 0 else M_STONE_B)
    for i, ang_deg in enumerate([8, 62, 118, 172]):
        ang = math.radians(ang_deg)
        L = 2.35 - 0.12 * (i % 2)
        z = 0.52 + 0.14 * (i % 2)
        dx, dy = math.cos(ang), math.sin(ang)
        ux, uy = -dy * (0.25 if i == 1 else 0.0), dx * (0.25 if i == 1 else 0.0)
        p1 = (-dx * L + ux, -dy * L + uy, z)
        p2 = (dx * L + ux, dy * L + uy, z + 0.10)
        v, f = tube(p1, p2, 0.42, 0.36, 8, rot=ang)
        mb.add(v, f, M_LOG_A if i % 2 == 0 else M_LOG_B)
        for p, rr in ((p1, 0.42), (p2, 0.36)):
            v2, f2 = tube((p[0] + dx * 0.02, p[1] + dy * 0.02, p[2]), (p[0] + dx * 0.07, p[1] + dy * 0.07, p[2] + 0.005), rr * 0.72, rr * 0.6, 8)
            mb.add(v2, f2, M_EMBER)
    v, f = cone(0, 0, 0.0, 0.55, 1.05, 10, top_radius=0.78)
    mb.add(v, f, M_EMBER)
    for (dx, dy, base, h, r, sides, mat) in [(0.0, 0.0, 0.55, 2.55, 0.95, 6, M_FLAME), (0.42, 0.18, 0.55, 1.55, 0.52, 5, M_FLAME), (-0.38, -0.22, 0.55, 1.35, 0.46, 5, M_FLAME), (0.05, 0.05, 0.75, 1.35, 0.42, 5, M_FLAME_CORE)]:
        v, f = cone(dx, dy, base, h, r, sides, rot=0.3 * dx)
        mb.add(v, f, mat)
    return mb.build("Frostbound_Campfire")


def build_spruce():
    mb = MB()
    v, f = tube((0, 0, 0.0), (0, 0, 5.8), 1.0, 0.62, 6, rot=0.2)
    mb.add(v, f, M_BARK)
    v, f = cone(0, 0, 0.0, 1.1, 1.35, 6, top_radius=0.9)
    mb.add(v, f, M_BARK)
    tiers = [(4.4, 4.9, 4.7, M_PINE_DARK), (7.9, 4.4, 3.45, M_PINE), (11.3, 3.9, 2.35, M_PINE_DARK)]
    for i, (base, h, r, mat) in enumerate(tiers):
        v, f = cone(0, 0, base, h, r, 8, rot=0.2 + i * 0.28)
        mb.add(v, f, mat)
    v, f = cone(0, 0, 14.45, 1.75, 1.62, 8, rot=0.48, top_radius=0.16)
    mb.add(v, f, M_SNOW)
    v, f = cone(0, 0, 10.9, 0.85, 1.9, 8, rot=0.2 + 2 * 0.28, top_radius=0.9)
    mb.add(v, f, M_SNOW_CAP)
    return mb.build("Frostbound_Spruce")


def build_woodpyle():
    mb = MB()
    rows = [(-0.72, 0.55, 5.4, 0.0, M_LOG_B), (0.72, 0.55, 5.6, 0.12, M_LOG_A), (-0.68, 1.63, 5.1, -0.2, M_LOG_A), (0.68, 1.63, 5.2, 0.08, M_LOG_B), (0.02, 2.7, 4.5, 0.04, M_LOG_A)]
    for (y, z, length, xoff, mat) in rows:
        p1 = (-length / 2 + xoff, y, z)
        p2 = (length / 2 + xoff, y, z)
        v, f = tube(p1, p2, 0.55, 0.55, 8, rot=0.2)
        mb.add(v, f, mat)
        for (px, sgn) in ((p1[0], -1.0), (p2[0], 1.0)):
            v2, f2 = tube((px + sgn * 0.01, y, z), (px + sgn * 0.035, y, z), 0.42, 0.40, 8)
            mb.add(v2, f2, M_LOG_END)
    v, f = rock(0.05, 0.0, 3.36, 2.1, 1.05, 0.22, rot=0.0)
    mb.add(v, f, M_SNOW)
    return mb.build("Frostbound_WoodPile")


def main():
    builders = [build_campfire, build_spruce, build_woodpyle]
    created_objs = []
    created_meshes = []
    report = []
    scn_coll = bpy.context.scene.collection
    props = list(bpy.ops.export_scene.gltf.get_rna_type().properties.keys())
    sel_key = 'use_selection' if 'use_selection' in props else ('export_selected' if 'export_selected' in props else None)
    try:
        for fn in builders:
            obj = fn()
            scn_coll.objects.link(obj)
            created_objs.append(obj)
            created_meshes.append(obj.data)
        for obj in created_objs:
            bpy.ops.object.select_all(action='DESELECT')
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            path = os.path.join(OUT, obj.name + ".glb")
            kwargs = dict(filepath=path, export_format='GLB', export_apply=True, export_yup=True)
            if sel_key:
                kwargs[sel_key] = True
            res = bpy.ops.export_scene.gltf(**kwargs)
            tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
            report.append(f"{obj.name}: export={res} size={os.path.getsize(path) if os.path.exists(path) else -1} bytes verts={len(obj.data.vertices)} tris={tris} mats={len(obj.data.materials)}")
    finally:
        for obj in created_objs:
            try:
                bpy.data.objects.remove(obj, do_unlink=True)
            except Exception as e:
                report.append("cleanup obj error: " + str(e))
        for mesh in created_meshes:
            try:
                if mesh.users == 0:
                    bpy.data.meshes.remove(mesh)
            except Exception:
                pass
        for m in list(bpy.data.materials):
            if m.name.startswith("FB_") and m.users == 0:
                try:
                    bpy.data.materials.remove(m)
                except Exception:
                    pass
    print("\n".join(report))


main()
