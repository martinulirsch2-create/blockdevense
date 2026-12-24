# Schädel aufräumen: lose Zacken unter dem Kinn weg, Schatten und Knochenfarbe als Eckfarben.
# blender -b -P tools/clean_skull.py -- quelle.glb ziel.glb
import bpy, math, mathutils, mathutils.noise
from mathutils.bvhtree import BVHTree
import sys
P,ZIEL=sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=P)
o=[x for x in bpy.data.objects if x.type=='MESH'][0]
import bmesh
bm=bmesh.new(); bm.from_mesh(o.data)
bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5)
seen=set(); parts=[]
for v in bm.verts:
    if v in seen: continue
    st=[v]; seen.add(v); c=[]
    while st:
        a=st.pop(); c.append(a)
        for e in a.link_edges:
            b=e.other_vert(a)
            if b not in seen: seen.add(b); st.append(b)
    parts.append(c)
parts.sort(key=len,reverse=True)
print('TEILE',[(len(c),round(min(v.co.z for v in c),3),round(max(v.co.z for v in c),3)) for c in parts])
kill=[v for c in parts[1:] if max(v.co.z for v in c)<0.12 for v in c]
bmesh.ops.delete(bm,geom=kill,context='VERTS')
bm.normal_update()
t=BVHTree.FromBMesh(bm)
col=bm.loops.layers.color.new('Color') if not bm.loops.layers.color else bm.loops.layers.color[0]
dirs=[]
n=48
for i in range(n):
    z=1-(i+0.5)/n; r=math.sqrt(1-z*z); a=i*2.399963
    dirs.append(mathutils.Vector((r*math.cos(a),r*math.sin(a),z)))
ao={}
def farbe(v):
    # Knochen: Tiefen braun, Hörner dunkel zur Spitze hin, Flecken; Blender-Achsen (z oben)
    k=max(0.0,min(1.0,(ao[v]-0.1)/0.85))**1.7
    c=mathutils.Vector((0.13,0.075,0.04)).lerp(mathutils.Vector((1.0,0.97,0.88)),k)
    c*=0.86+0.28*mathutils.noise.noise(v.co*14.0)+0.1*mathutils.noise.noise(v.co*45.0)
    horn=max(0.0,min(1.0,(abs(v.co.x)-0.17)/0.05))*max(0.0,min(1.0,(v.co.z-0.2)/0.06))
    spitze=max(0.0,min(1.0,(v.co.z-0.25)/0.25))
    h=mathutils.Vector((0.5,0.37,0.25)).lerp(mathutils.Vector((0.13,0.095,0.07)),spitze)*(0.8+0.2*math.sin(v.co.z*160))
    c=c.lerp(h*(0.4+0.6*k),horn)
    return (max(0,c.x),max(0,c.y),max(0,c.z),1)
for v in bm.verts:
    q=mathutils.Vector((0,0,1)).rotation_difference(v.normal)
    s=w=0
    for d in dirs:
        w+=d.z
        h=t.ray_cast(v.co+v.normal*0.002,q@d,0.14)
        s+=d.z*(1.0 if h[0] is None else h[3]/0.14*0.6)
    ao[v]=s/w
for f in bm.faces:
    f.smooth=True
    for l in f.loops:
        l[col]=farbe(l.vert)
bm.to_mesh(o.data)
o.data.color_attributes.active_color_index=0
print('AO',[(a.name,a.data_type,a.domain) for a in o.data.color_attributes],min(ao.values()),max(ao.values()),len(o.data.polygons))
bpy.ops.export_scene.gltf(filepath=ZIEL,export_format='GLB',export_vertex_color='NAME',export_vertex_color_name='Color',export_all_vertex_colors=False)
