# Blender-Baukasten für Low-Poly-Gegner (in Blender per exec() laden).
# Konvention: vorne = -Y, links (.L) = +X, oben = +Z, 24 fps.
import bpy, bmesh, math
from mathutils import Vector, Matrix, Quaternion, Euler

MODEL_DIR = "C:/Users/marti/Documents/blockdevense/assets/models/"


def mat(name, col, rough=0.85, emit=None, emit_strength=4.0):
    """col/emit als Bildschirmfarbe (sRGB); glTF braucht lineare Werte."""
    col = tuple(c ** 2.2 for c in col)
    if emit:
        emit = tuple(c ** 2.2 for c in emit)
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m["linear"] = True
    m.use_nodes = True
    m.diffuse_color = (*col, 1)
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = emit_strength
    else:
        b.inputs["Emission Strength"].default_value = 0.0
    return m


def clear(name):
    for suffix in ("_body", "_rig"):
        o = bpy.data.objects.get(name + suffix)
        if o:
            data = o.data
            bpy.data.objects.remove(o, do_unlink=True)
            if data and data.users == 0:
                (bpy.data.meshes if suffix == "_body" else bpy.data.armatures).remove(data)


def make_rig(name, x, bones):
    """bones: [(name, head, tail, parent)] in Figurenkoordinaten."""
    arm = bpy.data.armatures.new(name + "_arm")
    rig = bpy.data.objects.new(name + "_rig", arm)
    bpy.context.scene.collection.objects.link(rig)
    rig.location = (x, 0, 0)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    for bn, h, t, p in bones:
        eb = arm.edit_bones.new(bn)
        eb.head = Vector(h)
        eb.tail = Vector(t)
        eb.roll = 0
        if p:
            eb.parent = arm.edit_bones[p]
            eb.use_connect = False
    bpy.ops.object.mode_set(mode='OBJECT')
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    return rig


class Body:
    """Sammelt Teile in einem bmesh; jedes Teil hängt starr an einem Knochen
    (oder per Funktion an mehreren)."""

    def __init__(self, name, rig):
        self.name = name
        self.rig = rig
        self.bm = bmesh.new()
        self.dl = self.bm.verts.layers.deform.verify()
        self.mats = []
        self.groups = [b.name for b in rig.data.bones]

    def _mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def _finish(self, verts, m, bone):
        mi = self._mi(m)
        for f in set(f for v in verts for f in v.link_faces):
            f.material_index = mi
            f.smooth = False
        for v in verts:
            w = bone(v.co) if callable(bone) else {bone: 1.0}
            for bn, wt in w.items():
                if wt > 0:
                    v[self.dl][self.groups.index(bn)] = wt
        return verts

    def box(self, loc, size, m, bone, rot=(0, 0, 0)):
        M = Matrix.Translation(loc) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1))
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=M)
        return self._finish(r["verts"], m, bone)

    def ball(self, loc, radii, m, bone, rot=(0, 0, 0), seg=10, rings=6):
        M = Matrix.Translation(loc) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4() @ Matrix.Diagonal((*radii, 1))
        r = bmesh.ops.create_uvsphere(self.bm, u_segments=seg, v_segments=rings, radius=1.0, matrix=M)
        return self._finish(r["verts"], m, bone)

    def limb(self, a, b, r1, r2, m, bone, seg=8):
        a, b = Vector(a), Vector(b)
        d = b - a
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        M = Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4()
        r = bmesh.ops.create_cone(self.bm, cap_ends=True, segments=seg, radius1=r1, radius2=r2, depth=d.length, matrix=M)
        return self._finish(r["verts"], m, bone)

    def cone(self, base, tip, r, m, bone, seg=6):
        return self.limb(base, tip, r, 0.0, m, bone, seg)

    def raw(self, verts, faces, m, bone):
        vs = [self.bm.verts.new(v) for v in verts]
        for f in faces:
            self.bm.faces.new([vs[i] for i in f])
        return self._finish(vs, m, bone)

    def build(self):
        me = bpy.data.meshes.new(self.name + "_mesh")
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name + "_body", me)
        bpy.context.scene.collection.objects.link(ob)
        ob.parent = self.rig
        for g in self.groups:
            ob.vertex_groups.new(name=g)
        # Gewichte stehen schon im Deform-Layer; die Gruppen müssen nur existieren
        mod = ob.modifiers.new("Armature", 'ARMATURE')
        mod.object = self.rig
        return ob


def _local_q(rig, bone, axis_angles):
    """Drehung im Figurenraum (Liste von (Achse, Grad)) -> lokale Knochendrehung."""
    q = Quaternion()
    for ax, deg in axis_angles:
        q = Quaternion(Vector(ax).normalized(), math.radians(deg)) @ q
    R = rig.data.bones[bone].matrix_local.to_quaternion()
    return R.inverted() @ q @ R


X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def action(rig, name, keys, length):
    """keys: {frame: {bone: [(achse, grad), ...] oder {"rot": [...], "loc": (x,y,z)}}}.
    Fehlende Knochen in einem Frame = Ruhelage. Legt eine NLA-Spur 'name' an."""
    rig.animation_data_create()
    act = bpy.data.actions.new(name)
    rig.animation_data.action = act
    bones = set(b for f in keys.values() for b in f)
    for frame in sorted(keys):
        for bn in bones:
            pb = rig.pose.bones[bn]
            spec = keys[frame].get(bn, [])
            rot = spec.get("rot", []) if isinstance(spec, dict) else spec
            loc = spec.get("loc", (0, 0, 0)) if isinstance(spec, dict) else (0, 0, 0)
            pb.rotation_quaternion = _local_q(rig, bn, rot)
            R = rig.data.bones[bn].matrix_local.to_3x3()
            pb.location = R.inverted() @ Vector(loc)
            pb.keyframe_insert("rotation_quaternion", frame=frame)
            pb.keyframe_insert("location", frame=frame)
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = (0, 0, 0)
    tr = rig.animation_data.nla_tracks.new()
    tr.name = name
    st = tr.strips.new(name, 1, act)
    if hasattr(st, "action_slot") and len(act.slots):
        st.action_slot = act.slots[0]
    st.frame_end = length
    rig.animation_data.action = None
    return act


def export(name, file):
    rig = bpy.data.objects[name + "_rig"]
    body = bpy.data.objects[name + "_body"]
    old = rig.location.copy()
    rig.location = (0, 0, 0)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=MODEL_DIR + file, export_format='GLB', use_selection=True,
                              export_animation_mode='NLA_TRACKS', export_apply=False, export_yup=True,
                              use_active_scene=True)   # nur die aktuelle Szene, nicht Figuren aus anderen
    rig.location = old


def render(name, path, frame=1, track=None, view="front", h=1.0, dist=3.2):
    """Testbild einer Figur (mit gewählter NLA-Spur)."""
    sc = bpy.context.scene
    rig = bpy.data.objects[name + "_rig"]
    if track:
        for t in rig.animation_data.nla_tracks:
            t.mute = t.name != track
    sc.frame_set(frame)
    cd = bpy.data.cameras.new("KitCam")
    cam = bpy.data.objects.new("KitCam", cd)
    sc.collection.objects.link(cam)
    c = rig.location + Vector((0, 0, h))
    off = {"front": Vector((0.35, -1, 0.25)), "side": Vector((1, 0, 0.15)), "top": Vector((0.3, -0.6, 1))}[view]
    cam.location = c + off.normalized() * dist
    cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
    old = sc.camera
    sc.camera = cam
    sc.render.resolution_x = 420
    sc.render.resolution_y = 420
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    sc.camera = old
    bpy.data.objects.remove(cam)
    bpy.data.cameras.remove(cd)
    if track:
        for t in rig.animation_data.nla_tracks:
            t.mute = False
