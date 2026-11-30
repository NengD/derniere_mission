"""Vignette + mesures d'un modèle (glTF/glb) : dimensions, triangles, objets, matériaux.
blender -b --factory-startup -P tools/blender/apercu_modele.py -- <modele.gltf> <vignette.png> [azimut_deg]
"""
import bpy, sys, math
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
import os
src, out = os.path.abspath(a[0]), os.path.abspath(a[1])
az = math.radians(float(a[2])) if len(a) > 2 else math.radians(35)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
dg = bpy.context.evaluated_depsgraph_get()
mn = Vector((1e9,) * 3); mx = Vector((-1e9,) * 3); tris = 0
for o in bpy.context.scene.objects:
    if o.type != "MESH":
        continue
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
    m = o.evaluated_get(dg).to_mesh()
    tris += sum(len(p.vertices) - 2 for p in m.polygons)
    print("OBJ", o.name, [s.name for s in o.material_slots], tuple(round(x, 2) for x in o.dimensions))
size = mx - mn
print("TAILLE", tuple(round(x, 3) for x in size), "MIN", tuple(round(x, 3) for x in mn), "TRIS", tris)
for im in bpy.data.images:
    print("IMG", im.name, tuple(im.size))
import hashlib
for m in bpy.data.materials:
    if m.node_tree and not any(n.type == "TEX_IMAGE" for n in m.node_tree.nodes):
        h = hashlib.md5(m.name.encode()).digest()
        bsdf = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.2 + h[0] / 400, 0.2 + h[1] / 400, 0.2 + h[2] / 400, 1)
c = (mn + mx) / 2
r = size.length * 0.9
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
bpy.context.scene.collection.objects.link(cam)
cam.location = c + Vector((math.sin(az) * r, -math.cos(az) * r, r * 0.45))
cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.lens = 40
bpy.context.scene.camera = cam
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.5
sun.rotation_euler = (math.radians(50), 0, math.radians(30))
bpy.context.scene.collection.objects.link(sun)
w = bpy.data.worlds.new("w"); w.use_nodes = True
w.node_tree.nodes["Background"].inputs[1].default_value = 0.6
bpy.context.scene.world = w
s = bpy.context.scene
s.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE_NEXT"
s.render.resolution_x = 640; s.render.resolution_y = 480
s.view_settings.view_transform = "Standard"
s.render.filepath = out
bpy.ops.render.render(write_still=True)
