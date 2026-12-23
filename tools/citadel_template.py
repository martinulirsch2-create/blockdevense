# Vorlage der Endburg: Burg-Modell + Knochen, Hörner, schwarze Spitzen (Maße in Modellmetern wie castle_model.gd), 4 Ansichten
import bpy, math, sys, random
from mathutils import Vector, Matrix
OUT=sys.argv[sys.argv.index('--')+1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath='C:/Users/marti/Documents/blockdevense/assets/models/castle_model.glb')
ob=[o for o in bpy.data.objects if o.type=='MESH'][0]
bpy.context.view_layer.update()
pts=[ob.matrix_world@Vector(c) for c in ob.bound_box]
lo=Vector([min(p[i] for p in pts) for i in range(3)]); hi=Vector([max(p[i] for p in pts) for i in range(3)])
K=26/max(hi.x-lo.x,hi.y-lo.y); c=(lo+hi)/2
ob.matrix_world=Matrix.Scale(K,4)@Matrix.Translation(-Vector((c.x,c.y,lo.z)))@ob.matrix_world
def mat(n,col,r=.8,em=0):
    m=bpy.data.materials.new(n); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(*col,1); b.inputs['Roughness'].default_value=r
    if em: b.inputs['Emission Color'].default_value=(*col,1); b.inputs['Emission Strength'].default_value=em
    return m
stone=mat('st',(.05,.045,.045)); bone=mat('kn',(.62,.55,.42)); iron=mat('ei',(.03,.03,.035),.4); red=mat('rot',(.35,.02,.015)); glut=mat('gl',(1,.12,.02),.5,4)
# Stein dunkel färben
for m in ob.data.materials:
    nt=m.node_tree; b=nt.nodes.get('Principled BSDF')
    if b and b.inputs['Base Color'].links:
        l=b.inputs['Base Color'].links[0]; mx=nt.nodes.new('ShaderNodeMix'); mx.data_type='RGBA'; mx.blend_type='MULTIPLY'; mx.inputs[0].default_value=1
        nt.links.new(l.from_socket,mx.inputs[6]); mx.inputs[7].default_value=(.33,.28,.28,1); nt.links.new(mx.outputs[2],b.inputs['Base Color'])
P=lambda x,y,z:Vector((x,-z,y))
def cone(a,b,r0,r1,m,n=10):
    d=b-a; bpy.ops.mesh.primitive_cone_add(vertices=n,radius1=r0,radius2=r1,depth=d.length,location=(a+b)/2); o=bpy.context.object; o.rotation_euler=d.to_track_quat('Z','Y').to_euler(); o.data.materials.append(m); return o
def horn(a,dirs,r,m):   # gebogenes Horn aus Stücken
    p=a
    for i,d in enumerate(dirs):
        q=p+d; cone(p,q,r*(1-i/len(dirs)),r*(1-(i+1)/len(dirs))+.01,m); p=q
# Türme: Spitze verlängern, vier Hörner am Kranz
top={}
for t in ((-10.6,6.4),(10.6,6.4),(10.6,-10.6)):
    x,z=t; cone(P(x,8.7,z),P(x,12.0,z),3.0,1.5,iron,12); cone(P(x,12.0,z),P(x,19.5,z),1.5,.05,iron,12)
    for i in range(4):
        a=i*math.pi/2+.78; s=Vector((math.cos(a),math.sin(a),0))
        horn(P(x,8.6,z)+s*1.9,[s*1.0+Vector((0,0,.4)),s*.6+Vector((0,0,1.2)),-s*.1+Vector((0,0,1.4))],.38,bone)
# Haupthaus: hoher schwarzer Turm mit Hörnern und glühenden Fenstern
cone(P(-9,3,-7.5),P(-9,17,-7.5),3.0,2.3,stone,8); cone(P(-9,17,-7.5),P(-9,18.2,-7.5),2.3,3.0,stone,8); cone(P(-9,18.2,-7.5),P(-9,27,-7.5),2.5,.05,iron,8)
for s in (-1,1): horn(P(-9+s*2.5,17.6,-7.5),[Vector((s*1.6,0,.6)),Vector((s*1.0,0,1.7)),Vector((-s*.3,0,2.0))],.6,bone)
for a in range(4):
    v=Vector((math.cos(a*math.pi/2),math.sin(a*math.pi/2),0)); q=P(-9,14.5,-7.5)+v*2.35; bpy.ops.mesh.primitive_cube_add(location=q,scale=(.35,.35,.8)); bpy.context.object.data.materials.append(glut)
# Tor: Schädel mit Hörnern über dem Bogen, Reißzähne seitlich
bpy.ops.mesh.primitive_uv_sphere_add(radius=1.25,location=P(0,5.7,7.0)); o=bpy.context.object; o.scale=(1,.7,1.05); o.data.materials.append(bone)
bpy.ops.mesh.primitive_cube_add(location=P(0,4.6,7.2),scale=(.7,.45,.45)); bpy.context.object.data.materials.append(bone)
for s in (-1,1):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=.33,location=P(s*.48,5.8,7.82)); bpy.context.object.data.materials.append(glut)
    horn(P(s*1.0,6.3,7.0),[Vector((s*1.4,0,.3)),Vector((s*1.0,0,1.1)),Vector((-s*.2,0,1.4))],.45,bone)
    horn(P(s*3.2,0,7.6),[Vector((s*.5,0,2.0)),Vector((-s*.3,0,1.8)),Vector((-s*1.1,0,1.2))],.5,bone)
    # Banner
    bpy.ops.mesh.primitive_cube_add(location=P(s*6.2,4.2,6.75),scale=(.7,.05,1.7)); bpy.context.object.data.materials.append(red)
# Eisenspitzen schräg an der Mauer außen
for i in range(9):
    x=-7.4+i*1.85
    if abs(x)>3.8: cone(P(x,.2,6.7),P(x,2.4,8.1),.22,.02,iron)
for i in range(8):
    z=4.5-i*1.8
    cone(P(12.0,.3,z),P(13.0,2.6,z),.22,.02,iron); cone(P(-12.0,.3,z),P(-13.0,2.6,z),.22,.02,iron)
sc=bpy.context.scene; sc.render.engine='BLENDER_EEVEE'; sc.render.resolution_x=sc.render.resolution_y=1100
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(1,1,1,1); w.node_tree.nodes['Background'].inputs[1].default_value=.9
sc.view_settings.view_transform='Standard'
l=bpy.data.objects.new('s',bpy.data.lights.new('s','SUN')); l.data.energy=4; l.rotation_euler=(.7,.2,.6); sc.collection.objects.link(l)
cam=bpy.data.objects.new('c',bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera=cam; cam.data.angle=.66
for n,a,h in (('0',0,16),('1',math.pi/2,22),('2',math.pi,22),('3',-math.pi/2,22)):
    cam.location=Vector((math.sin(a)*60,-math.cos(a)*60,h+9)); cam.rotation_euler=(Vector((0,0,8.5))-cam.location).to_track_quat('-Z','Y').to_euler(); sc.render.filepath=OUT+'/zit_%s.png'%n; bpy.ops.render.render(write_still=True)
cam.location=Vector((25,-45,50)); cam.rotation_euler=(Vector((0,0,5))-cam.location).to_track_quat('-Z','Y').to_euler(); sc.render.filepath=OUT+'/zit_oben.png'; bpy.ops.render.render(write_still=True)
