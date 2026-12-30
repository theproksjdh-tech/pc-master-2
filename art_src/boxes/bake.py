"""Loot boxes for the game: python bake.py OUTDIR name..."""
import bpy,math,random,sys
from mathutils import Vector
OUT=sys.argv[1];D=bpy.data;C=bpy.context
def mat(n,c,m=0,r=.6,noise=0,scale=6,c2=None,stretch=(1,1,1)):
    x=D.materials.get(n)
    if x:return x
    x=D.materials.new(n);x.use_nodes=True;t=x.node_tree;b=t.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(*c,1);b.inputs['Metallic'].default_value=m;b.inputs['Roughness'].default_value=r
    if noise:
        co=t.nodes.new('ShaderNodeTexCoord');mp=t.nodes.new('ShaderNodeMapping');mp.inputs['Scale'].default_value=stretch;q=t.nodes.new('ShaderNodeTexNoise');q.inputs['Scale'].default_value=scale;q.inputs['Detail'].default_value=9
        bu=t.nodes.new('ShaderNodeBump');bu.inputs['Strength'].default_value=noise;bu.inputs['Distance'].default_value=.05;L=t.links.new
        L(co.outputs['Object'],mp.inputs[0]);L(mp.outputs[0],q.inputs['Vector']);L(q.outputs[0],bu.inputs['Height']);L(bu.outputs[0],b.inputs['Normal'])
        if c2:
            mx=t.nodes.new('ShaderNodeMix');mx.data_type='RGBA';mx.inputs[6].default_value=(*c,1);mx.inputs[7].default_value=(*c2,1);rp=t.nodes.new('ShaderNodeValToRGB');rp.color_ramp.elements[0].position=.38;rp.color_ramp.elements[1].position=.66;L(q.outputs[0],rp.inputs[0]);L(rp.outputs[0],mx.inputs[0]);L(mx.outputs[2],b.inputs['Base Color'])
    return x
def box(l,s,m,b=.02,rot=(0,0,0),piv=None):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(0,0,0));o=C.object;o.scale=s;bpy.ops.object.transform_apply(scale=True);q=o.modifiers.new('b','BEVEL');q.width=min(b,min(s)*.45);q.segments=3
    if piv:
        for v in o.data.vertices:v.co+=Vector(l)-Vector(piv)
        o.location=piv
    else:o.location=l
    o.rotation_euler=rot;o.data.materials.append(m);o.select_set(False);return o
def text(s,l,sz,m,rot):
    c=D.curves.new('t','FONT');c.body=s;c.size=sz;c.align_x=c.align_y='CENTER';o=D.objects.new('t',c);o.location=l;o.rotation_euler=rot;C.collection.objects.link(o);c.materials.append(m)
R90=math.pi/2
def common(op):
    k=mat('card',(.40,.25,.13),0,.85,.25,5,(.31,.185,.09));e=mat('inn',(.27,.165,.085),0,.9);tp=mat('tape',(.52,.40,.24),0,.25);ink=mat('ink',(.10,.06,.035),0,.8)
    t=.04;w,d,h=2.6,2.0,1.7
    box((0,-d/2,h/2),(w,t,h),k,.01);box((0,d/2,h/2),(w,t,h),k,.01);box((-w/2,0,h/2),(t,d,h),k,.01);box((w/2,0,h/2),(t,d,h),k,.01);box((0,0,.03),(w,d,.04),e,.01)
    if op:
        for s in(-1,1):
            box((0,s*d/2+s*d/4,h),(w,d/2,t),k,.01,(s*-.75,0,0),(0,s*d/2,h));box((s*w/2+s*w/6,0,h),(w/3,d,t),k,.01,(0,s*.9,0),(s*w/2,0,h))
    else:
        for s in(-1,1):box((0,s*d/4,h+.02),(w,d/2-.015,t),k,.01)
        box((0,0,h+.046),(w+.01,.34,.008),tp,.002);box((-w/2-.024,0,h-.26),(.008,.34,.55),tp,.002);box((w/2+.024,0,h-.26),(.008,.34,.55),tp,.002)
    text('PC PARTS',(0,-d/2-.025,h*.52),.42,ink,(R90,0,0));text('old stuff',(.1,-d/2-.025,h*.27),.24,ink,(R90,0.05,0))
    for i in range(3):box((w/2+.022,-.55+i*.42,.42),(.006,.28,.34),ink,.001)
def rare(op):
    w1=mat('wood',(.36,.21,.095),0,.7,.5,3,(.23,.125,.055),(1,7,7));w2=mat('wood2',(.42,.26,.125),0,.7,.5,3,(.29,.165,.075),(7,1,7));w3=mat('wood3',(.40,.24,.11),0,.7,.5,3,(.27,.15,.07),(7,7,1));st=mat('nail',(.35,.34,.33),1,.4);dk=mat('dark',(.02,.015,.01),0,1);ink=mat('ink',(.035,.02,.012),0,.8)
    w,d,h=2.7,2.0,1.75;random.seed(3)
    box((0,0,.8),(w-.2,d-.2,1.4),dk,.01)
    for i in range(4):
        z=.24+i*.42
        for s in(-1,1):box((0,s*d/2,z),(w,.09,.385),w1,.025);box((s*w/2,0,z),(.09,d,.385),w2,.025)
    for x in(-1,1):
        for y in(-1,1):
            box((x*(w/2-.13),y*(d/2+.08),.87),(.3,.09,h),w3,.03);box((x*(w/2+.08),y*(d/2-.12),.87),(.09,.3,h),w3,.03)
            for z in(.24,1.5):bpy.ops.mesh.primitive_uv_sphere_add(radius=.035,location=(x*(w/2-.13),y*(d/2+.128),z));C.object.data.materials.append(st)
    if op:
        g=[]
        for i in range(4):g.append(box((0,-.75+i*.5+1.2,h+.55),(w+.1,.46,.08),w1,.02,(.95,0,.0),(0,1.15,h)))
    else:
        for i in range(4):box((0,-.75+i*.5,h+.03),(w+.12,.47,.09),w1,.025)
        for x in(-1,1):box((x*.95,0,h+.115),(.26,d+.05,.08),w2,.025)
    text('OFFICE',(0,-d/2-.05,.95),.46,ink,(R90,0,0));text('IT DEPT. 14',(0,-d/2-.05,.52),.25,ink,(R90,0,0))
def epic(op):
    pl=mat('pl',(.018,.02,.024),0,.42,.12,60);al=mat('al',(.62,.63,.65),1,.3);st=mat('st',(.75,.75,.76),1,.18);fo=mat('foam',(.012,.012,.014),0,1,.6,40);gl=mat('gl',(.35,.10,.8),0,.4);g=gl.node_tree.nodes['Principled BSDF'];g.inputs['Emission Color'].default_value=(.45,.15,1,1);g.inputs['Emission Strength'].default_value=3.5
    w,d,h=2.8,1.9,1.15
    def shell(z,hh,rot=(0,0,0),piv=None,ins=False):
        box((0,0,z+hh/2),(w,d,hh),pl,.05,rot,piv)
        for y in(-1,1):
            for zz in(z,z+hh):box((0,y*d/2,zz),(w+.04,.09,.09),al,.02,rot,piv)
        for x in(-1,1):
            for zz in(z,z+hh):box((x*w/2,0,zz),(.09,d+.04,.09),al,.02,rot,piv)
            for y in(-1,1):
                box((x*w/2,y*d/2,z+hh/2),(.09,.09,hh),al,.02,rot,piv)
                for zz in(z,z+hh):box((x*w/2,y*d/2,zz),(.24,.24,.24),st,.09,rot,piv)
        if ins:box((0,0,z-.01),(w-.2,d-.2,.03),fo,.01,rot,piv)
    shell(.05,h)
    if op:
        box((0,0,h+.09),(w-.2,d-.2,.03),fo,.01);shell(h+.05,.55,(-1.35,0,0),(0,d/2+.03,h+.06),True)
        for i in range(3):box((-.8+i*.8,0,h+.12),(.55,1.1,.02),gl,.01)
    else:shell(h+.07,.55)
    for x in(-.85,.85):box((x,-d/2-.05,h+.05),(.36,.08,.42),st,.04);box((x,-d/2-.11,h+.0),(.2,.05,.2),al,.03)
    box((0,-d/2-.09,.62),(.8,.05,.09),st,.03);box((0,-d/2-.055,.62),(1.1,.03,.34),al,.05)
    box((0,-d/2-.012,.27),(1.7,.02,.06),gl,.005)
def shoot(n):
    s=C.scene;s.render.engine='CYCLES';s.cycles.samples=48;s.cycles.use_denoising=True;s.render.film_transparent=True;s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast';s.view_settings.exposure=.5
    w=D.worlds.new('w');s.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.20,.22,.25,1)
    for l,sz,e,c in(((-4,-5,7),4,900,(1,.94,.85)),((6,-2,4),3,350,(.7,.85,1)),((1,6,5),3,500,(1,.8,.6))):
        a=D.lights.new('a','AREA');a.size=sz;a.energy=e;a.color=c;o=D.objects.new('a',a);C.collection.objects.link(o);o.location=l;o.rotation_euler=(Vector((0,0,.8))-Vector(l)).to_track_quat('-Z','Y').to_euler()
    c=D.cameras.new('c');c.lens=62;o=D.objects.new('c',c);C.collection.objects.link(o);o.location=(-3.9,-8.4,5.7);o.rotation_euler=(Vector((0,.12,1.05))-o.location).to_track_quat('-Z','Y').to_euler();s.camera=o
    s.render.resolution_x=s.render.resolution_y=640;s.render.image_settings.file_format='WEBP';s.render.image_settings.color_mode='RGBA';s.render.image_settings.quality=92;s.render.filepath=OUT+'/'+n+'.webp';bpy.ops.render.render(write_still=True)
for j in sys.argv[2:]:
    bpy.ops.wm.read_factory_settings(use_empty=True);k,_,o=j.partition('_');globals()[k](bool(o));shoot(j);print('BAKED',j,flush=True)
