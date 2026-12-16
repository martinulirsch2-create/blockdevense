# Wiese aus echten 3D-Halmen als Geometry-Nodes-Setup (Cycles und EEVEE).
# Ausführen: in Blender im Text-Editor öffnen und "Run Script", oder
#   blender --python tools/make_meadow.py
# Legt an (oder baut neu, wenn schon vorhanden):
#   Sammlung "Meadow_Tufts"  4 Büschel-Varianten aus Halmen (3–5 Segmente, spitz, ohne Alpha)
#   Objekt   "Meadow_Ground" 20 x 20 m Boden mit Vertex-Gruppe "density" (Weight Paint = Dichte)
#   Node-Gruppe "MeadowGN"   Verteilung, Variation, Kamera-Culling, Distanz-LOD
#   Material "Meadow_Grass"  Höhe 0..1 entlang des Halms, Wind per scrollendem Noise, Fake-AO,
#                            Boden-Normalen, Subsurface/Transluzenz
# Alle Regler stehen im Modifier "Meadow" am Boden (Dichte, Höhe, Trockenheit, LOD, Viewport-Faktor)
# und im Material (Knoten "Wind Strength", "Wind Speed", "Wind Scale").
import bpy
import bmesh
import math
import random
from mathutils import Vector

GROUND = "Meadow_Ground"
TUFTS = "Meadow_Tufts"
GROUP = "MeadowGN"
MAT = "Meadow_Grass"


# ------------------------------------------------------------------ Hilfen
def sock(sockets, name, nth=0):
    """Sichtbare Buchse nach Namen (manche Knoten haben je Datentyp gleichnamige Buchsen)."""
    hits = [s for s in sockets if s.name == name and getattr(s, "enabled", True) and not getattr(s, "is_unavailable", False)]
    return hits[nth]


def clear_old():
    for name in (GROUND,):
        ob = bpy.data.objects.get(name)
        if ob:
            bpy.data.objects.remove(ob, do_unlink=True)
    col = bpy.data.collections.get(TUFTS)
    if col:
        for ob in list(col.objects):
            bpy.data.objects.remove(ob, do_unlink=True)
        bpy.data.collections.remove(col)
    for coll, name in ((bpy.data.node_groups, GROUP), (bpy.data.materials, MAT)):
        if coll.get(name):
            coll.remove(coll[name])


# ------------------------------------------------------------------ Büschel aus Halmen
def make_tuft(name, rng, blades, h_min, h_max, spread, lean):
    """Ein Büschel: jeder Halm ein schmaler Streifen mit 3–5 Segmenten, oben spitz.
    Attribut 'blade_h' (0 am Boden, 1 an der Spitze) und UV-V tragen die Höhe für Wind und Schattierung."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    hl = bm.verts.layers.float.new("blade_h")
    for _ in range(blades):
        segs = rng.randint(3, 5)
        h = rng.uniform(h_min, h_max)
        w = rng.uniform(0.008, 0.014)
        r = spread * math.sqrt(rng.random())
        a = rng.uniform(0, math.tau)
        base = Vector((math.cos(a) * r, math.sin(a) * r, 0.0))
        yaw = rng.uniform(0, math.tau)
        side = Vector((math.cos(yaw), math.sin(yaw), 0.0))           # Breite des Halms
        out = Vector((math.cos(a), math.sin(a), 0.0)) if r > 1e-4 else side.cross(Vector((0, 0, 1)))
        bend = lean * rng.uniform(0.4, 1.0)                           # Halme neigen sich nach außen
        rows = []
        for i in range(segs + 1):
            t = i / segs
            c = base + Vector((0, 0, h * t)) + out * (bend * h * t * t)
            c.z -= bend * h * 0.25 * t * t                            # gebogen: Spitze etwas tiefer
            if i == segs:
                v = bm.verts.new(c)
                v[hl] = 1.0
                rows.append([v])
            else:
                half = w * (1.0 - t) ** 0.8
                v0 = bm.verts.new(c - side * half)
                v1 = bm.verts.new(c + side * half)
                v0[hl] = v1[hl] = t
                rows.append([v0, v1])
        for i in range(segs):
            lo, hi = rows[i], rows[i + 1]
            f = bm.faces.new(lo + hi[::-1] if len(hi) == 2 else lo + hi)
            for loop in f.loops:
                loop[uv].uv = (0.0 if loop.vert in (lo[0], hi[0]) else 1.0, loop.vert[hl])
    bm.to_mesh(me)
    bm.free()
    # bmesh-Float-Ebene ist ein Punkt-Attribut "blade_h"
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    return ob


def build_tufts():
    col = bpy.data.collections.new(TUFTS)
    bpy.context.scene.collection.children.link(col)
    rng = random.Random(7)
    #        Name               Halme  Höhe min/max   Streuung  Neigung
    specs = [("Tuft_Short",     14,    0.12, 0.22,    0.05,     0.25),
             ("Tuft_Medium",    16,    0.20, 0.36,    0.06,     0.35),
             ("Tuft_Tall",      12,    0.32, 0.55,    0.05,     0.45),
             ("Tuft_Wide",      18,    0.15, 0.30,    0.10,     0.55)]
    for i, (n, b, h0, h1, sp, ln) in enumerate(specs):
        ob = make_tuft(n, rng, b, h0, h1, sp, ln)
        ob.location.x = i * 0.5
        col.objects.link(ob)
    # Vorlagen selbst nicht zeigen/rendern (nur die Instanzen)
    lc = bpy.context.view_layer.layer_collection.children[TUFTS]
    lc.exclude = True
    col.hide_render = True
    return col


# ------------------------------------------------------------------ Material
def build_material():
    mat = bpy.data.materials.new(MAT)
    mat.use_nodes = True
    if hasattr(mat, "displacement_method"):
        mat.displacement_method = 'DISPLACEMENT'      # Wind verschiebt die Halm-Ecken (Cycles und EEVEE)
    elif hasattr(mat, "cycles"):
        mat.cycles.displacement_method = 'DISPLACEMENT'
    nt = mat.node_tree
    N = nt.nodes
    L = nt.links
    N.clear()
    out = N.new("ShaderNodeOutputMaterial"); out.location = (1400, 0)

    h = N.new("ShaderNodeAttribute"); h.attribute_type = 'GEOMETRY'; h.attribute_name = "blade_h"; h.location = (-1200, 300)
    dry = N.new("ShaderNodeAttribute"); dry.attribute_type = 'INSTANCER'; dry.attribute_name = "dry"; dry.location = (-1200, 100)
    gn = N.new("ShaderNodeAttribute"); gn.attribute_type = 'INSTANCER'; gn.attribute_name = "ground_normal"; gn.location = (-1200, -400)

    # Farbe: frisch grün -> trocken strohgelb, am Ansatz dunkler (Fake-AO), Spitze heller
    green = N.new("ShaderNodeRGB"); green.outputs[0].default_value = (0.11, 0.30, 0.035, 1); green.location = (-1000, 500)
    straw = N.new("ShaderNodeRGB"); straw.outputs[0].default_value = (0.42, 0.36, 0.12, 1); straw.location = (-1000, 350)
    mix_dry = N.new("ShaderNodeMix"); mix_dry.data_type = 'RGBA'; mix_dry.location = (-750, 400)
    L.new(dry.outputs["Fac"], sock(mix_dry.inputs, "Factor"))
    L.new(green.outputs[0], sock(mix_dry.inputs, "A"))
    L.new(straw.outputs[0], sock(mix_dry.inputs, "B"))
    ao = N.new("ShaderNodeMapRange"); ao.interpolation_type = 'SMOOTHSTEP'; ao.location = (-750, 200)
    L.new(h.outputs["Fac"], ao.inputs["Value"])
    ao.inputs["From Max"].default_value = 0.45
    ao.inputs["To Min"].default_value = 0.35            # Ansatz: 35 % Helligkeit
    ao.inputs["To Max"].default_value = 1.1
    shade = N.new("ShaderNodeMix"); shade.data_type = 'RGBA'; shade.blend_type = 'MULTIPLY'; shade.location = (-500, 350)
    sock(shade.inputs, "Factor").default_value = 1.0
    L.new(sock(mix_dry.outputs, "Result"), sock(shade.inputs, "A"))
    ao_rgb = N.new("ShaderNodeCombineColor"); ao_rgb.location = (-600, 150)
    for c in ("Red", "Green", "Blue"):
        L.new(ao.outputs["Result"], ao_rgb.inputs[c])
    L.new(ao_rgb.outputs[0], sock(shade.inputs, "B"))

    # Normale: halb Halm, halb Boden -> weiches, ruhiges Licht statt flackernder Einzelhalme
    geo = N.new("ShaderNodeNewGeometry"); geo.location = (-1200, -200)
    nmix = N.new("ShaderNodeMix"); nmix.data_type = 'VECTOR'; nmix.location = (-750, -250); nmix.label = "Ground Normal Share"
    sock(nmix.inputs, "Factor").default_value = 0.6
    L.new(geo.outputs["Normal"], sock(nmix.inputs, "A"))
    L.new(gn.outputs["Vector"], sock(nmix.inputs, "B"))
    nnorm = N.new("ShaderNodeVectorMath"); nnorm.operation = 'NORMALIZE'; nnorm.location = (-500, -250)
    L.new(sock(nmix.outputs, "Result"), nnorm.inputs[0])

    bsdf = N.new("ShaderNodeBsdfPrincipled"); bsdf.location = (-150, 250)
    L.new(sock(shade.outputs, "Result"), bsdf.inputs["Base Color"])
    L.new(nnorm.outputs["Vector"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.55
    if "Subsurface Weight" in bsdf.inputs:
        bsdf.inputs["Subsurface Weight"].default_value = 0.25
        bsdf.inputs["Subsurface Radius"].default_value = (0.02, 0.05, 0.01)
        bsdf.inputs["Subsurface Scale"].default_value = 0.05
    trans = N.new("ShaderNodeBsdfTranslucent"); trans.location = (-150, -150)   # Gegenlicht scheint durch
    L.new(sock(shade.outputs, "Result"), trans.inputs["Color"])
    L.new(nnorm.outputs["Vector"], trans.inputs["Normal"])
    mshader = N.new("ShaderNodeMixShader"); mshader.location = (250, 150); mshader.label = "Translucency"
    mshader.inputs[0].default_value = 0.25
    L.new(bsdf.outputs[0], mshader.inputs[1])
    L.new(trans.outputs[0], mshader.inputs[2])
    L.new(mshader.outputs[0], out.inputs["Surface"])

    # Wind: 3D-Noise über Weltposition, scrollt mit der Zeit; oben stark, am Boden 0 (Höhe²)
    pos = N.new("ShaderNodeNewGeometry"); pos.location = (-1200, -700)
    tval = N.new("ShaderNodeValue"); tval.label = "Time"; tval.name = "Time"; tval.location = (-1200, -900)
    drv = tval.outputs[0].driver_add("default_value").driver
    drv.type = 'SCRIPTED'
    drv.expression = "frame / 24"
    speed = N.new("ShaderNodeValue"); speed.name = speed.label = "Wind Speed"; speed.outputs[0].default_value = 0.8; speed.location = (-1200, -1000)
    wscale = N.new("ShaderNodeValue"); wscale.name = wscale.label = "Wind Scale"; wscale.outputs[0].default_value = 0.35; wscale.location = (-1200, -1100)
    strength = N.new("ShaderNodeValue"); strength.name = strength.label = "Wind Strength"; strength.outputs[0].default_value = 0.08; strength.location = (-1200, -1200)
    tmul = N.new("ShaderNodeMath"); tmul.operation = 'MULTIPLY'; tmul.location = (-1000, -950)
    L.new(tval.outputs[0], tmul.inputs[0]); L.new(speed.outputs[0], tmul.inputs[1])
    shift = N.new("ShaderNodeCombineXYZ"); shift.location = (-850, -950)
    L.new(tmul.outputs[0], shift.inputs["X"]); L.new(tmul.outputs[0], shift.inputs["Y"])
    p2 = N.new("ShaderNodeVectorMath"); p2.operation = 'ADD'; p2.location = (-700, -750)
    L.new(pos.outputs["Position"], p2.inputs[0]); L.new(shift.outputs[0], p2.inputs[1])
    noise = N.new("ShaderNodeTexNoise"); noise.noise_dimensions = '3D'; noise.location = (-500, -750)
    L.new(p2.outputs[0], noise.inputs["Vector"])
    L.new(wscale.outputs[0], noise.inputs["Scale"])
    noise.inputs["Detail"].default_value = 1.0
    centre = N.new("ShaderNodeVectorMath"); centre.operation = 'SUBTRACT'; centre.location = (-300, -750)
    L.new(noise.outputs["Color"], centre.inputs[0]); centre.inputs[1].default_value = (0.5, 0.5, 0.5)
    flat = N.new("ShaderNodeVectorMath"); flat.operation = 'MULTIPLY'; flat.location = (-150, -750)
    L.new(centre.outputs[0], flat.inputs[0]); flat.inputs[1].default_value = (2.0, 2.0, 0.3)   # vor allem seitlich
    h2 = N.new("ShaderNodeMath"); h2.operation = 'POWER'; h2.location = (-500, -500)
    L.new(h.outputs["Fac"], h2.inputs[0]); h2.inputs[1].default_value = 2.0
    hk = N.new("ShaderNodeMath"); hk.operation = 'MULTIPLY'; hk.location = (-300, -500)
    L.new(h2.outputs[0], hk.inputs[0]); L.new(strength.outputs[0], hk.inputs[1])
    wvec = N.new("ShaderNodeVectorMath"); wvec.operation = 'SCALE'; wvec.location = (50, -650)
    L.new(flat.outputs[0], wvec.inputs[0]); L.new(hk.outputs[0], sock(wvec.inputs, "Scale"))
    vdisp = N.new("ShaderNodeVectorDisplacement"); vdisp.space = 'WORLD'; vdisp.location = (300, -650)
    L.new(wvec.outputs[0], vdisp.inputs["Vector"])
    vdisp.inputs["Midlevel"].default_value = 0.0
    vdisp.inputs["Scale"].default_value = 1.0
    L.new(vdisp.outputs[0], out.inputs["Displacement"])
    return mat


# ------------------------------------------------------------------ Geometry Nodes
def build_group(tufts, mat):
    ng = bpy.data.node_groups.new(GROUP, 'GeometryNodeTree')
    it = ng.interface

    def inp(name, typ, default=None, lo=None, hi=None):
        s = it.new_socket(name, in_out='INPUT', socket_type=typ)
        if default is not None:
            s.default_value = default
        if lo is not None:
            s.min_value = lo
        if hi is not None:
            s.max_value = hi
        return s
    inp("Geometry", 'NodeSocketGeometry')
    inp("Tufts", 'NodeSocketCollection')
    inp("Camera", 'NodeSocketObject')
    inp("Density", 'NodeSocketFloat', 60.0, 0.0, 2000.0)             # Büschel pro m² (Render)
    inp("Viewport Factor", 'NodeSocketFloat', 0.15, 0.0, 1.0)        # Anteil davon im Viewport
    inp("Distance Min", 'NodeSocketFloat', 0.06, 0.0, 1.0)           # Poisson: kleinster Abstand
    inp("Mask Noise Scale", 'NodeSocketFloat', 0.35, 0.0, 10.0)      # Größe der Flecken (dicht/licht)
    inp("Mask Contrast", 'NodeSocketFloat', 0.6, 0.0, 1.0)           # 0 überall gleich dicht, 1 kräftige Lücken
    inp("Height Min", 'NodeSocketFloat', 0.7, 0.0, 5.0)
    inp("Height Max", 'NodeSocketFloat', 1.3, 0.0, 5.0)
    inp("Dry Share", 'NodeSocketFloat', 0.25, 0.0, 1.0)              # Anteil trockener Büschel
    inp("Tilt", 'NodeSocketFloat', 0.12, 0.0, 1.0)                   # zufällige Schräglage (rad)
    inp("Cull Camera", 'NodeSocketBool', True)
    inp("Cull Angle", 'NodeSocketFloat', 50.0, 1.0, 180.0)           # halber Öffnungswinkel + Rand (Grad)
    inp("LOD Start", 'NodeSocketFloat', 12.0, 0.0, 1000.0)           # ab hier dünner
    inp("LOD End", 'NodeSocketFloat', 40.0, 0.0, 1000.0)             # ab hier nichts mehr
    inp("LOD Keep", 'NodeSocketFloat', 0.08, 0.0, 1.0)               # Rest-Anteil bei LOD End (0 = weg)
    inp("Seed", 'NodeSocketInt', 0)
    it.new_socket("Geometry", in_out='OUTPUT', socket_type='NodeSocketGeometry')

    N = ng.nodes
    L = ng.links
    gi = N.new("NodeGroupInput"); gi.location = (-2200, 0)
    go = N.new("NodeGroupOutput"); go.location = (1800, 0)

    def node(t, x, y, **kw):
        n = N.new(t)
        n.location = (x, y)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def math_(op, a, b, x, y):
        n = node("ShaderNodeMath", x, y, operation=op)
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                L.new(v, n.inputs[i])
        return n.outputs[0]

    # Dichte: Noise-Maske, mal Weight Paint "density" (falls vorhanden), im Viewport nur ein Bruchteil
    pos = node("GeometryNodeInputPosition", -2000, -400)
    nz = node("ShaderNodeTexNoise", -1800, -400)
    L.new(pos.outputs[0], nz.inputs["Vector"])
    L.new(gi.outputs["Mask Noise Scale"], nz.inputs["Scale"])
    mask = node("ShaderNodeMapRange", -1600, -400)
    L.new(nz.outputs["Fac"], mask.inputs["Value"])
    lo = math_('MULTIPLY', gi.outputs["Mask Contrast"], 0.35, -1800, -650)
    hi = math_('SUBTRACT', 1.0, lo, -1650, -650)
    L.new(lo, mask.inputs["From Min"]); L.new(hi, mask.inputs["From Max"])
    mask.inputs["To Min"].default_value = 0.0
    mask.inputs["To Max"].default_value = 1.0
    soft = math_('SUBTRACT', 1.0, gi.outputs["Mask Contrast"], -1600, -650)
    m2 = node("ShaderNodeMix", -1400, -450, data_type='FLOAT')        # Kontrast 0 -> überall 1
    L.new(gi.outputs["Mask Contrast"], sock(m2.inputs, "Factor"))
    sock(m2.inputs, "A").default_value = 1.0
    L.new(mask.outputs["Result"], sock(m2.inputs, "B"))
    wp = node("GeometryNodeInputNamedAttribute", -1600, -850, data_type='FLOAT')
    wp.inputs["Name"].default_value = "density"
    wsw = node("GeometryNodeSwitch", -1400, -800, input_type='FLOAT')
    L.new(wp.outputs["Exists"], wsw.inputs["Switch"])
    sock(wsw.inputs, "False").default_value = 1.0
    L.new(wp.outputs["Attribute"], sock(wsw.inputs, "True"))
    dfac = math_('MULTIPLY', sock(m2.outputs, "Result"), wsw.outputs[0], -1200, -500)
    isvp = node("GeometryNodeIsViewport", -1400, -150)
    vsw = node("GeometryNodeSwitch", -1200, -150, input_type='FLOAT')
    L.new(isvp.outputs[0], vsw.inputs["Switch"])
    sock(vsw.inputs, "False").default_value = 1.0
    L.new(gi.outputs["Viewport Factor"], sock(vsw.inputs, "True"))
    dens = math_('MULTIPLY', gi.outputs["Density"], vsw.outputs[0], -1000, -100)

    dist = node("GeometryNodeDistributePointsOnFaces", -800, 0, distribute_method='POISSON')
    L.new(gi.outputs["Geometry"], dist.inputs["Mesh"])
    L.new(gi.outputs["Distance Min"], dist.inputs["Distance Min"])
    L.new(dens, dist.inputs["Density Max"])
    L.new(dfac, dist.inputs["Density Factor"])
    L.new(gi.outputs["Seed"], dist.inputs["Seed"])
    # Boden-Normale an jedem Punkt merken (für weiches Licht im Material)
    st_n = node("GeometryNodeStoreNamedAttribute", -600, 0, data_type='FLOAT_VECTOR', domain='POINT')
    L.new(dist.outputs["Points"], st_n.inputs["Geometry"])
    st_n.inputs["Name"].default_value = "ground_normal"
    L.new(dist.outputs["Normal"], sock(st_n.inputs, "Value"))

    # Kamera-Culling und Distanz-LOD
    cam = node("GeometryNodeObjectInfo", -800, 500, transform_space='ORIGINAL')
    L.new(gi.outputs["Camera"], cam.inputs["Object"])
    ppos = node("GeometryNodeInputPosition", -800, 300)
    to_p = node("ShaderNodeVectorMath", -600, 400, operation='SUBTRACT')
    L.new(ppos.outputs[0], to_p.inputs[0]); L.new(cam.outputs["Location"], to_p.inputs[1])
    dlen = node("ShaderNodeVectorMath", -400, 450, operation='LENGTH')
    L.new(to_p.outputs[0], dlen.inputs[0])
    dirn = node("ShaderNodeVectorMath", -400, 350, operation='NORMALIZE')
    L.new(to_p.outputs[0], dirn.inputs[0])
    fwd = node("FunctionNodeRotateVector", -600, 600)
    sock(fwd.inputs, "Vector").default_value = (0.0, 0.0, -1.0)       # Kamera schaut entlang -Z
    L.new(cam.outputs["Rotation"], sock(fwd.inputs, "Rotation"))
    dot = node("ShaderNodeVectorMath", -200, 400, operation='DOT_PRODUCT')
    L.new(dirn.outputs[0], dot.inputs[0]); L.new(fwd.outputs[0], dot.inputs[1])
    rad = math_('RADIANS', gi.outputs["Cull Angle"], 0.0, -400, 700)
    cosa = math_('COSINE', rad, 0.0, -250, 700)
    outside = math_('LESS_THAN', dot.outputs["Value"], cosa, 0, 450)
    near = math_('LESS_THAN', dlen.outputs["Value"], 2.0, 0, 600)       # direkt an der Kamera nie wegnehmen
    notnear = math_('SUBTRACT', 1.0, near, 150, 600)
    cull_on = math_('MULTIPLY', outside, notnear, 300, 500)
    cam_ok = node("GeometryNodeSwitch", 450, 500, input_type='FLOAT')
    L.new(gi.outputs["Cull Camera"], cam_ok.inputs["Switch"])
    sock(cam_ok.inputs, "False").default_value = 0.0
    L.new(cull_on, sock(cam_ok.inputs, "True"))
    keep = node("ShaderNodeMapRange", 0, 200, interpolation_type='SMOOTHSTEP')
    L.new(dlen.outputs["Value"], keep.inputs["Value"])
    L.new(gi.outputs["LOD Start"], keep.inputs["From Min"])
    L.new(gi.outputs["LOD End"], keep.inputs["From Max"])
    keep.inputs["To Min"].default_value = 1.0
    L.new(gi.outputs["LOD Keep"], keep.inputs["To Max"])
    rnd = node("FunctionNodeRandomValue", 0, 0, data_type='FLOAT')
    L.new(gi.outputs["Seed"], sock(rnd.inputs, "Seed"))
    thin = math_('GREATER_THAN', sock(rnd.outputs, "Value"), keep.outputs["Result"], 250, 150)
    far = math_('GREATER_THAN', dlen.outputs["Value"], gi.outputs["LOD End"], 250, 300)
    keep_end = math_('GREATER_THAN', gi.outputs["LOD Keep"], 0.0, 100, 350)   # Rest-Anteil > 0: hinter LOD End weiter dünn
    far_cut = math_('MULTIPLY', far, math_('SUBTRACT', 1.0, keep_end, 250, 380), 400, 300)
    drop = math_('MAXIMUM', math_('MAXIMUM', thin, far_cut, 550, 250), cam_ok.outputs[0], 700, 300)
    # "Cull Camera" aus: weder Bildausschnitt noch Distanz-LOD (z. B. ohne Kamera oder für Standbilder von oben)
    lod_on = node("GeometryNodeSwitch", 850, 300, input_type='FLOAT')
    L.new(gi.outputs["Cull Camera"], lod_on.inputs["Switch"])
    sock(lod_on.inputs, "False").default_value = 0.0
    L.new(drop, sock(lod_on.inputs, "True"))
    dele = node("GeometryNodeDeleteGeometry", 1000, 0, domain='POINT')
    L.new(st_n.outputs[0], dele.inputs["Geometry"])
    L.new(lod_on.outputs[0], dele.inputs["Selection"])

    # Instanzen: zufällige Variante, Drehung, leichte Schräglage, Größe
    coli = node("GeometryNodeCollectionInfo", 1000, -400, transform_space='ORIGINAL')
    L.new(gi.outputs["Tufts"], coli.inputs["Collection"])
    coli.inputs["Separate Children"].default_value = True
    coli.inputs["Reset Children"].default_value = True
    rot_z = node("FunctionNodeRandomValue", 800, -600, data_type='FLOAT')
    sock(rot_z.inputs, "Max").default_value = math.tau
    L.new(math_('ADD', gi.outputs["Seed"], 11, 650, -700), sock(rot_z.inputs, "Seed"))
    tilt = node("FunctionNodeRandomValue", 800, -800, data_type='FLOAT_VECTOR')
    L.new(math_('ADD', gi.outputs["Seed"], 23, 650, -900), sock(tilt.inputs, "Seed"))
    neg = math_('MULTIPLY', gi.outputs["Tilt"], -1.0, 600, -850)
    tmin = node("ShaderNodeCombineXYZ", 650, -1000)
    L.new(neg, tmin.inputs[0]); L.new(neg, tmin.inputs[1])
    tmax = node("ShaderNodeCombineXYZ", 650, -1100)
    L.new(gi.outputs["Tilt"], tmax.inputs[0]); L.new(gi.outputs["Tilt"], tmax.inputs[1])
    L.new(tmin.outputs[0], sock(tilt.inputs, "Min")); L.new(tmax.outputs[0], sock(tilt.inputs, "Max"))
    sep = node("ShaderNodeSeparateXYZ", 1000, -800)
    L.new(sock(tilt.outputs, "Value"), sep.inputs[0])
    euler = node("ShaderNodeCombineXYZ", 1150, -700)
    L.new(sep.outputs[0], euler.inputs[0]); L.new(sep.outputs[1], euler.inputs[1])
    L.new(sock(rot_z.outputs, "Value"), euler.inputs[2])
    scl = node("FunctionNodeRandomValue", 1150, -1000, data_type='FLOAT')
    L.new(gi.outputs["Height Min"], sock(scl.inputs, "Min")); L.new(gi.outputs["Height Max"], sock(scl.inputs, "Max"))
    L.new(math_('ADD', gi.outputs["Seed"], 37, 1000, -1100), sock(scl.inputs, "Seed"))
    pick = node("FunctionNodeRandomValue", 1150, -1200, data_type='INT')
    sock(pick.inputs, "Max").default_value = 3
    L.new(math_('ADD', gi.outputs["Seed"], 51, 1000, -1250), sock(pick.inputs, "Seed"))
    inst = node("GeometryNodeInstanceOnPoints", 1350, -200)
    L.new(dele.outputs[0], inst.inputs["Points"])
    L.new(coli.outputs[0], inst.inputs["Instance"])
    inst.inputs["Pick Instance"].default_value = True
    L.new(sock(pick.outputs, "Value"), inst.inputs["Instance Index"])
    L.new(euler.outputs[0], inst.inputs["Rotation"])
    L.new(sock(scl.outputs, "Value"), inst.inputs["Scale"])
    # Trockenheit je Büschel (fürs Material): Noise-Flecken plus Zufall, Anteil "Dry Share"
    dn = node("ShaderNodeTexNoise", 1150, -1450)
    dn.inputs["Scale"].default_value = 0.8
    drnd = node("FunctionNodeRandomValue", 1150, -1650, data_type='FLOAT')
    L.new(math_('ADD', gi.outputs["Seed"], 71, 1000, -1700), sock(drnd.inputs, "Seed"))
    dsum = math_('ADD', math_('MULTIPLY', dn.outputs["Fac"], 0.7, 1300, -1450), math_('MULTIPLY', sock(drnd.outputs, "Value"), 0.3, 1300, -1650), 1450, -1500)
    thr = math_('SUBTRACT', 1.0, gi.outputs["Dry Share"], 1300, -1800)
    drym = node("ShaderNodeMapRange", 1550, -1550)
    L.new(dsum, drym.inputs["Value"])
    L.new(math_('SUBTRACT', thr, 0.1, 1450, -1850), drym.inputs["From Min"])
    L.new(math_('ADD', thr, 0.1, 1450, -1950), drym.inputs["From Max"])
    st_d = node("GeometryNodeStoreNamedAttribute", 1550, -200, data_type='FLOAT', domain='INSTANCE')
    L.new(inst.outputs[0], st_d.inputs["Geometry"])
    st_d.inputs["Name"].default_value = "dry"
    L.new(drym.outputs["Result"], sock(st_d.inputs, "Value"))
    setm = node("GeometryNodeSetMaterial", 1650, -200)
    L.new(st_d.outputs[0], setm.inputs["Geometry"])
    setm.inputs["Material"].default_value = mat
    join = node("GeometryNodeJoinGeometry", 1750, 0)
    L.new(gi.outputs["Geometry"], join.inputs[0])
    L.new(setm.outputs[0], join.inputs[0])
    L.new(join.outputs[0], go.inputs[0])
    return ng


# ------------------------------------------------------------------ Boden, Kamera, Render
def build_ground(ng, tufts):
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=60, y_subdivisions=60, size=20.0)
    ob = bpy.context.active_object
    ob.name = GROUND
    # sanfte Hügel, damit man die Boden-Normalen sieht
    for v in ob.data.vertices:
        v.co.z = 0.25 * math.sin(v.co.x * 0.35) * math.cos(v.co.y * 0.3)
    # Weight Paint "density": hier vorbelegt (Mitte dicht, Rand lichter) – im Weight-Paint-Modus übermalen
    vg = ob.vertex_groups.new(name="density")
    for v in ob.data.vertices:
        w = max(0.0, 1.0 - (Vector((v.co.x, v.co.y)).length / 12.0) ** 2)
        vg.add([v.index], 0.25 + 0.75 * w, 'REPLACE')
    soil = bpy.data.materials.get("Meadow_Soil") or bpy.data.materials.new("Meadow_Soil")
    soil.use_nodes = True
    soil.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.09, 0.07, 0.04, 1)
    ob.data.materials.append(soil)
    cam = bpy.context.scene.camera
    if cam is None:
        cd = bpy.data.cameras.new("Meadow_Cam")
        cam = bpy.data.objects.new("Meadow_Cam", cd)
        bpy.context.scene.collection.objects.link(cam)
        cam.location = (9.0, -9.0, 1.6)
        cam.rotation_euler = (math.radians(82), 0, math.radians(45))
        bpy.context.scene.camera = cam
    for key, val in (("Tufts", tufts), ("Camera", cam)):
        ng.interface.items_tree[key].default_value = val   # Vorgabe der Gruppe: der Modifier übernimmt sie
    mod = ob.modifiers.new("Meadow", 'NODES')
    mod.node_group = ng
    # Sonne + Himmel für einen schnellen Test-Render
    if not any(o.type == 'LIGHT' for o in bpy.context.scene.objects):
        sun = bpy.data.objects.new("Meadow_Sun", bpy.data.lights.new("Meadow_Sun", 'SUN'))
        sun.data.energy = 4.0
        sun.rotation_euler = (math.radians(55), 0, math.radians(-30))
        bpy.context.scene.collection.objects.link(sun)
    return ob


def setup_render():
    sc = bpy.context.scene
    # Cycles: wenige Bounces reichen fürs Gras (keine Alpha-Karten -> Transparent-Bounces klein halten)
    cy = sc.cycles
    cy.samples = 128
    cy.preview_samples = 32
    cy.use_denoising = True
    cy.use_preview_denoising = True
    cy.max_bounces = 6
    cy.diffuse_bounces = 2
    cy.glossy_bounces = 2
    cy.transmission_bounces = 4
    cy.transparent_max_bounces = 4
    cy.volume_bounces = 0
    if hasattr(cy, "use_light_tree"):
        cy.use_light_tree = True
    if not sc.world:
        sc.world = bpy.data.worlds.new("Meadow_World")
    sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.45, 0.6, 0.85, 1)
        bg.inputs["Strength"].default_value = 0.8
    # EEVEE: Schatten und weiche Kontaktschatten, keine teuren Volumen
    ee = sc.eevee
    for attr, val in (("taa_render_samples", 64), ("taa_samples", 16), ("use_shadows", True), ("use_raytracing", False)):
        if hasattr(ee, attr):
            setattr(ee, attr, val)


def main():
    clear_old()
    tufts = build_tufts()
    mat = build_material()
    ng = build_group(tufts, mat)
    build_ground(ng, tufts)
    setup_render()
    print("MEADOW OK")


main()
