import bpy,sys,math,random
from mathutils import Vector
kind,out=sys.argv[-2:]
random.seed(4)
S=bpy.context.scene
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
def mat(name,col,rough=0.9,noise=0,sss=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; n=m.node_tree; b=n.nodes['Principled BSDF']
    b.inputs['Roughness'].default_value=rough; b.inputs['Base Color'].default_value=(*col,1)
    if noise:
        t=n.nodes.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value=noise; t.inputs['Detail'].default_value=8
        r=n.nodes.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position=.35; r.color_ramp.elements[1].position=.7
        r.color_ramp.elements[0].color=(*[c*.45 for c in col],1); r.color_ramp.elements[1].color=(*[min(1,c*1.35) for c in col],1)
        n.links.new(t.outputs['Fac'],r.inputs['Fac']); n.links.new(r.outputs['Color'],b.inputs['Base Color'])
        bu=n.nodes.new('ShaderNodeBump'); bu.inputs['Strength'].default_value=.5; bu.inputs['Distance'].default_value=.05
        n.links.new(t.outputs['Fac'],bu.inputs['Height']); n.links.new(bu.outputs['Normal'],b.inputs['Normal'])
    if sss: b.inputs['Subsurface Weight'].default_value=sss; b.inputs['Subsurface Radius'].default_value=(.1,.08,.06)
    return m
def ball(p,r,s=(1,1,1),sub=5):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub,radius=r,location=p); o=bpy.context.object; o.scale=s
    bpy.ops.object.shade_smooth(); return o
def disp(o,typ,size,st):
    t=bpy.data.textures.new('t'+o.name+typ,typ); t.noise_scale=size
    d=o.modifiers.new('d'+typ,'DISPLACE'); d.texture=t; d.strength=st; d.mid_level=.5; d.texture_coords='GLOBAL'
if kind=='pebble':
    for i,(p,r,s,c) in enumerate([((-.42,.1,.36),.62,(1.1,.95,.62),(.30,.29,.28)),((.55,-.05,.3),.5,(1.05,.9,.6),(.42,.38,.32)),((.02,-.62,.22),.4,(1.1,.9,.58),(.22,.23,.25))]):
        o=ball(p,r,s); o.rotation_euler=(0,random.uniform(-.2,.2),random.uniform(0,3)); disp(o,'CLOUDS',.45,.16); disp(o,'CLOUDS',.12,.03)
        o.data.materials.append(mat('s%d'%i,c,.8,9))
else:
    w=mat('w',(.86,.82,.72),1,0,.25)
    # Locken: kurze Spiralen auf einem runden Ballen
    core=ball((0,0,.55),.72,(1.15,1,.75)); core.data.materials.append(w)
    cu=bpy.data.curves.new('c','CURVE'); cu.dimensions='3D'; cu.bevel_depth=.026; cu.bevel_resolution=2
    n=620
    for i in range(n):
        z=1-2*(i+.5)/n; a=i*2.39996; q=Vector((math.cos(a)*math.sqrt(1-z*z),math.sin(a)*math.sqrt(1-z*z),z))
        wob=1+.10*math.sin(q.x*7+1)*math.sin(q.y*6)*1.0+.06*math.sin(q.z*9)
        c=Vector((q.x*.83*wob,q.y*.72*wob,.55+q.z*.54*wob)); nn=Vector((q.x/1.15,q.y,q.z/.75)).normalized()
        t=nn.cross(Vector((random.uniform(-1,1),random.uniform(-1,1),random.uniform(-1,1)))).normalized(); b=nn.cross(t)
        sp=cu.splines.new('POLY'); K=16; sp.points.add(K-1); R=random.uniform(.06,.1); ph=random.uniform(0,6)
        for k in range(K):
            f=k/(K-1); r=R*(1-.75*f); an=ph+f*8.5
            v=c+nn*(.0+.09*f)+(t*math.cos(an)+b*math.sin(an))*r
            sp.points[k].co=(*v,1); sp.points[k].radius=1-.45*f
    o=bpy.data.objects.new('l',cu); S.collection.objects.link(o); cu.materials.append(w)
    tw=mat('tw',(.32,.19,.09),.9,30)
    for rot in (0,math.pi/2):
        bpy.ops.curve.primitive_bezier_circle_add(radius=1,location=(0,0,.55),rotation=(math.pi/2,0,rot+.5)); k=bpy.context.object
        k.scale=(.93,.66,1); k.data.bevel_depth=.035; k.data.materials.append(tw)
S.render.engine='CYCLES'; S.cycles.samples=96; S.cycles.device='CPU'; S.render.threads_mode='FIXED'; S.render.threads=5
S.render.film_transparent=True; S.render.resolution_x=S.render.resolution_y=128
S.view_settings.view_transform='Standard'
W=bpy.data.worlds.new('w'); S.world=W; W.use_nodes=True; W.node_tree.nodes['Background'].inputs[0].default_value=(.75,.82,1,1); W.node_tree.nodes['Background'].inputs[1].default_value=.55
def sun(d,e,c):
    l=bpy.data.lights.new('s','SUN'); l.energy=e; l.color=c; l.angle=.2; o=bpy.data.objects.new('s',l); o.rotation_euler=(-Vector(d)).to_track_quat('-Z','Y').to_euler(); S.collection.objects.link(o)
sun((-1,-1.2,1.8),3.2,(1,.94,.84)); sun((2,1,.8),1,(.8,.88,1))
c=bpy.data.cameras.new('c'); c.type='ORTHO'; c.ortho_scale=2.25; co=bpy.data.objects.new('c',c); S.collection.objects.link(co); S.camera=co
tgt=Vector((0,-.1,.3 if kind=='pebble' else .55)); dv=Vector((1,-1.9,1.35)).normalized(); co.location=tgt+dv*8; co.rotation_euler=(-dv).to_track_quat('-Z','Y').to_euler()
S.render.filepath=out; bpy.ops.render.render(write_still=True)
