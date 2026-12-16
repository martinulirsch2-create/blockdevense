# Pfeil aus dem Bogen-Modell entfernen (items/bow.glb) und Federn vom Pfeil abschneiden (Pfeil_ohne_Federn.glb).
# Aufruf: blender --background --factory-startup --python tools/cut_arrow_parts.py -- bow|arrow
import bpy, bmesh, sys
import numpy as np
MD = "C:/Users/marti/Documents/blockdevense/assets/models/"
what = sys.argv[sys.argv.index("--") + 1]


def parts(bm):
    seen, out = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, comp = [v], []
        seen.add(v.index)
        while stack:
            a = stack.pop()
            comp.append(a)
            for e in a.link_edges:
                o = e.other_vert(a)
                if o.index not in seen:
                    seen.add(o.index)
                    stack.append(o)
        out.append(comp)
    return out


def cut(src, dst, drop):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    ob = next(o for o in bpy.data.objects if o.type == 'MESH')
    mw = ob.matrix_world
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    allp = np.array([(mw @ v.co)[:] for v in bm.verts])
    kill = []
    for comp in parts(bm):
        P = np.array([(mw @ v.co)[:] for v in comp])
        if drop(P, allp):
            kill += comp
    if what == "arrow":   # Reste am Schaft: hinten alles, was weiter als der Schaft vom Achsmittelpunkt absteht
        mid = allp[(allp[:, 0] > 0.0) & (allp[:, 0] < 0.4)]
        cy, cz = np.median(mid[:, 1]), np.median(mid[:, 2])
        r = np.percentile(np.hypot(mid[:, 1] - cy, mid[:, 2] - cz), 95) * 1.25
        ks = set(v.index for v in kill)
        for v in bm.verts:
            q = mw @ v.co
            if q.x > 0.47 and np.hypot(q.y - cy, q.z - cz) > r and v.index not in ks:
                kill.append(v)
    print("CUT", dst, "drop verts", len(kill), "of", len(bm.verts))
    bmesh.ops.delete(bm, geom=kill, context='VERTS')
    if what == "arrow":   # Lücke im Schaft (lag unter den Federn) mit einem Stück vom vorderen Schaft füllen
        from mathutils import Vector
        inv = mw.inverted()
        fs = [f for f in bm.faces if all(0.05 < (mw @ v.co).x < 0.42 and np.hypot((mw @ v.co).y - cy, (mw @ v.co).z - cz) < r for v in f.verts)]
        dup = bmesh.ops.duplicate(bm, geom=fs)
        off = inv.to_3x3() @ Vector((0.43, 0, 0))
        bmesh.ops.translate(bm, verts=[g for g in dup["geom"] if isinstance(g, bmesh.types.BMVert)], vec=off)
    bm.to_mesh(ob.data)
    bm.free()
    for o in bpy.data.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', use_selection=False)


if what == "bow":   # Pfeil liegt unter der Sehne: alles deutlich unterhalb der Linie Bogenende unten -> Bogenende oben
    def drop(P, A):
        lo = A[A[:, 0].argmin()]
        hi = A[A[:, 0].argmax()]
        d = hi - lo
        n = np.array([-d[2], 0, d[0]]) / np.hypot(d[0], d[2])   # nach oben zeigende Normale in der x-z-Ebene
        s = (P - lo) @ n
        return s.max() < -0.02
    import shutil
    import os
    if not os.path.exists(MD + "items/bow_mit_pfeil.glb.bak"):
        shutil.copy(MD + "items/bow.glb", MD + "items/bow_mit_pfeil.glb.bak")
    cut(MD + "items/bow_mit_pfeil.glb.bak", MD + "items/bow.glb", drop)
else:   # Federn: Teile hinten (x > 0,46), die seitlich deutlich über den Schaft hinausragen
    def drop(P, A):
        ext = P.max(0) - P.min(0)
        return P[:, 0].min() > 0.44 and (ext[1] > 0.05 or ext[2] > 0.05)
    cut(MD + "Pfeil.glb", MD + "Pfeil_ohne_Federn.glb", drop)
