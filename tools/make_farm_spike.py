# Bauernhof.glb -> Bauernhof_lod.glb (vereinfacht), Spike.glb -> spike_stake.glb (Steine, Stake/Lower, Stake/Upper, Fallen).
# Aufruf: blender --background --factory-startup --python tools/make_farm_spike.py -- <Modellordner> <Zielordner>
# Beim Spieß bricht die obere Hälfte ab (scripts/spikes.gd): darum wird der Pfahl quer geteilt und die Schnitte geschlossen.
import bpy, bmesh, sys
from mathutils import Vector, Matrix
SRC, OUT = sys.argv[sys.argv.index("--") + 1:][:2]
FARM_TRIS, STAKE_TRIS, STONE_TRIS, SPIKE_WIDTH = 24000, 600, 1100, 1.08


def load(name, tex):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC + "/" + name + ".glb", merge_vertices=True)
    for i in bpy.data.images:
        if i.size[0] > tex:
            i.scale(tex, tex)
            i.pack()
    ob = [o for o in bpy.context.scene.objects if o.type == 'MESH'][0]
    ob.data.transform(ob.matrix_world)
    ob.parent = None
    ob.matrix_world = Matrix.Identity(4)
    for o in list(bpy.context.scene.objects):
        if o != ob:
            bpy.data.objects.remove(o)
    return ob


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def decimate(ob, target):
    n = tris(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    m = ob.modifiers.new("Dec", 'DECIMATE')
    m.ratio = min(1.0, target / n)
    m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="Dec")
    print("MODEL", ob.name, n, "->", tris(ob))


def export(path):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_yup=True, export_image_format='JPEG', export_animations=False)


farm = load("Bauernhof", 1024)
decimate(farm, FARM_TRIS)
export(OUT + "/Bauernhof_lod.glb")

ob = load("Spike", 512)
ob.data.transform(Matrix.Rotation(-1.5707963, 4, 'Z'))   # Spitze nach +Y (im Spiel -z, zum Gegner)
v = ob.data.vertices
lo = Vector([min(p.co[i] for p in v) for i in range(3)]); hi = Vector([max(p.co[i] for p in v) for i in range(3)])
k = SPIKE_WIDTH / (hi.y - lo.y)
ob.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation(-Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + 0.05))))
bpy.context.view_layer.objects.active = ob
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.separate(type='LOOSE'); bpy.ops.object.mode_set(mode='OBJECT')
parts = [o for o in bpy.context.scene.objects if o.type == 'MESH']
stake = max(parts, key=lambda o: max(p.co.z for p in o.data.vertices))
stones = [o for o in parts if o != stake]
print("MODEL parts", len(parts), "stake tris", tris(stake))
bpy.ops.object.select_all(action='DESELECT')
for o in stones: o.select_set(True)
bpy.context.view_layer.objects.active = stones[0]
bpy.ops.object.join()
bpy.context.object.name = "Stones"
decimate(bpy.context.object, STONE_TRIS)
bpy.ops.object.select_all(action='DESELECT')
decimate(stake, STAKE_TRIS)
vs = sorted((p.co.copy() for p in stake.data.vertices), key=lambda c: c.z)
foot = sum(vs[:12], Vector()) / 12; tip = vs[-1]; axis = (tip - foot).normalized()
cut = foot + (tip - foot) * 0.5


def half(name, keep_upper):
    o = stake.copy(); o.data = stake.data.copy(); o.name = name
    bpy.context.scene.collection.objects.link(o)
    bm = bmesh.new(); bm.from_mesh(o.data)
    r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=cut, plane_no=axis, clear_outer=not keep_upper, clear_inner=keep_upper)
    bmesh.ops.holes_fill(bm, edges=[e for e in r['geom_cut'] if isinstance(e, bmesh.types.BMEdge)], sides=0)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(o.data); bm.free()
    return o


empty = bpy.data.objects.new("Stake", None)
bpy.context.scene.collection.objects.link(empty)
empty.location = foot
for nm, up in (("Lower", False), ("Upper", True)):
    o = half(nm, up)
    o.data.transform(Matrix.Translation(-foot))
    o.parent = empty
fallen = half("Fallen", True)   # abgebrochene Spitze liegt daneben
fallen.data.transform(Matrix.Translation(-(cut + tip) / 2))
fallen.data.transform(axis.rotation_difference(Vector((0.8, 0.6, 0)).normalized()).to_matrix().to_4x4())
fallen.location = Vector((0.3, 0.25, 0.1))
bpy.data.objects.remove(stake)
export(OUT + "/spike_stake.glb")
print("MODEL DONE")
