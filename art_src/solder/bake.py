"""Bakes the look of the soldering microscope. python bake.py OUTDIR SCALE SAMPLES job...
1 blender unit = 20 bench units of solder.gd; the camera looks straight down."""
import bpy,math,random,sys,os,glob
import numpy as np
from mathutils import Vector
from PIL import Image,ImageDraw,ImageFilter,ImageFont
OUT,SC,SMP=sys.argv[1],float(sys.argv[2]),int(sys.argv[3]);JOBS=sys.argv[4:]
U=20.0;TMP='/tmp/claude-0/s/658845230717/scratchpad/bk_%d/'%os.getpid();os.makedirs(TMP,exist_ok=True);os.makedirs(OUT,exist_ok=True)
FONT=glob.glob('/usr/share/fonts/**/DejaVuSans-Bold.ttf',recursive=True)[0]
D=bpy.data;C=bpy.context;M={}
def mat(n,c,m=0,r=.5,a=1,coat=0,em=0):
    if n in M:return M[n]
    x=D.materials.new(n);x.use_nodes=True;b=x.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value=(*c,1);b.inputs['Metallic'].default_value=m;b.inputs['Roughness'].default_value=r;b.inputs['Alpha'].default_value=a;b.inputs['Coat Weight'].default_value=coat
    if em:b.inputs['Emission Color'].default_value=(*c,1);b.inputs['Emission Strength'].default_value=em
    M[n]=x;return x
def noisy(x,scale=8,strength=.25,dist=.05):
    t=x.node_tree
    if t.nodes.get('Bump'):return x
    n=t.nodes.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=scale;n.inputs['Detail'].default_value=6;b=t.nodes.new('ShaderNodeBump');b.inputs['Strength'].default_value=strength;b.inputs['Distance'].default_value=dist
    co=t.nodes.new('ShaderNodeTexCoord');t.links.new(co.outputs['Object'],n.inputs['Vector']);t.links.new(n.outputs[0],b.inputs['Height']);t.links.new(b.outputs[0],t.nodes['Principled BSDF'].inputs['Normal']);return x
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True);M.clear()
    global tin,dull,lead,blk,plast,ceram,steel,alu,gold,white
    tin=mat('tin',(.80,.81,.83),1,.17);dull=noisy(mat('dull',(.52,.52,.54),1,.5),4,.4);lead=mat('lead',(.74,.73,.72),1,.28)
    blk=noisy(mat('blk',(.02,.02,.022),0,.45),30,.25,.02);plast=noisy(mat('plast',(.025,.026,.028),0,.38),14,.12,.02);ceram=mat('ceram',(.50,.37,.24),0,.42)
    steel=mat('steel',(.62,.62,.64),1,.26);alu=noisy(mat('alu',(.80,.81,.83),1,.34),40,.08,.01);gold=mat('gold',(.86,.62,.26),1,.28);white=mat('white',(.7,.71,.69),0,.55)
def add(o,m,sm=True):
    o.data.materials.append(m)
    if sm:
        for p in o.data.polygons:p.use_smooth=True
        bpy.context.view_layer.objects.active=o;o.select_set(True);bpy.ops.object.shade_smooth_by_angle(angle=.7);o.select_set(False)
    return o
def mesh(v,f,m,at=(0,0,0),sm=True):
    me=D.meshes.new('l');me.from_pydata(v,[],f);me.update();o=D.objects.new('l',me);C.collection.objects.link(o);o.location=at;return add(o,m,sm)
def lathe(prof,at,m,n=64,wob=0,sq=0):
    v=[];f=[];ph=random.random()*6
    for r,z in prof:
        for i in range(n):
            a=2*math.pi*i/n;k=1+wob*math.sin(2*a+ph)+wob*.6*math.sin(3*a+ph*2);v.append((r*k*math.cos(a),r*k*math.sin(a),z))
    for j in range(len(prof)-1):
        for i in range(n):f.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
    f.append([len(v)-n+i for i in range(n)]);f.append(list(range(n))[::-1]);return mesh(v,f,m,at)
def box(x,y,z,sx,sy,sz,m,b=.08,rot=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x,y,z));o=C.object;o.scale=(sx,sy,sz);bpy.ops.object.transform_apply(location=False,scale=True)
    q=o.modifiers.new('b','BEVEL');q.width=min(b,sx*.45,sy*.45,sz*.45);q.segments=3;bpy.ops.object.modifier_apply(modifier='b');o.rotation_euler[2]=rot;o.select_set(False);return add(o,m)
def tube(pts,r,m,res=6):
    c=D.curves.new('w','CURVE');c.dimensions='3D';c.bevel_depth=r;c.bevel_resolution=res;c.resolution_u=24;s=c.splines.new('BEZIER');s.bezier_points.add(len(pts)-1)
    for q,p in zip(s.bezier_points,pts):q.co=p;q.handle_left_type=q.handle_right_type='AUTO'
    c.use_fill_caps=True;o=D.objects.new('w',c);C.collection.objects.link(o);c.materials.append(m);return o
def text(s,x,y,z,size,m,rot=0):
    c=D.curves.new('t','FONT');c.body=s;c.size=size;c.align_x='CENTER';c.align_y='CENTER';c.font=D.fonts.load(FONT,check_existing=True);o=D.objects.new('t',c);o.location=(x,y,z);o.rotation_euler[2]=rot;C.collection.objects.link(o);c.materials.append(m)
def cone(p,m,h=1.5,R=1.36,w=.03):
    pr=[(R,0.0)]
    for i in range(1,22):
        t=i/21;pr.append((R*(1-t)**2.3*.96+.36+.03*(1-t),h*(t**.62)))
    lathe(pr,(*p,0),m,56,w)
def fillet(x,y,sx,sy,h,m):   # solder wedge under a terminal
    v=[];f=[];n=20;k=10
    for j in range(k+1):
        t=j/k;s=(1-t)**1.7
        for i in range(n):
            a=2*math.pi*i/n;ca,sa=math.cos(a),math.sin(a);q=(abs(ca)**5+abs(sa)**5)**(-.2)
            v.append((ca*q*sx*(.25+.75*s),sa*q*sy*(.25+.75*s),h*t**.6))
    for j in range(k):
        for i in range(n):f.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
    f.append([len(v)-n+i for i in range(n)]);mesh(v,f,m,(x,y,0))
# ------------------------------------------------ parts
def smd(x,y,kind='c',rot=0,k=1.0,mark=''):
    c,s=math.cos(rot),math.sin(rot);tr=lambda a,b:(x+a*c-b*s,y+a*s+b*c)
    h=.85*k if kind=='c' else .55*k
    box(x,y,h/2+.08,1.75*k,1.25*k,h,ceram if kind=='c' else blk,.05,rot)
    for q in(-1,1):
        px,py=tr(q*.98*k,0);box(px,py,h/2+.09,.42*k,1.29*k,h+.05,tin,.1*k,rot)
        px,py=tr(q*1.32*k,0);w,l=(.55*k,.62*k) if abs(c)>.5 else(.62*k,.55*k);fillet(px,py,w,l,.5*k,tin)
    if mark:text(mark,x,y,h+.1,.75*k,white,rot)
def soic(x,y,n=8,pitch=1.27,w=4.2,name='',rot=0,k=1.0):
    L=n*pitch
    if rot:
        box(x,y,.95,w,L,1.4,blk,.1)
    else:box(x,y,.95,L,w,1.4,blk,.1)
    for s in(-1,1):
        for i in range(n):
            a=-(n-1)*pitch/2+i*pitch;P=lambda u,v:(x+(v if rot else u),y+(u if rot else v));S=lambda u,v,z:((v,u,z) if rot else(u,v,z))
            for off,z,(u,v,h) in((w/2+.25,.85,(.42,.6,.16)),(w/2+.5,.5,(.42,.16,.75)),(w/2+.95,.14,(.42,.85,.16))):
                box(*P(a,s*off),z,*S(u,v,h),lead,.03)
            fillet(*P(a,s*(w/2+1.25)),*( (.42,.3) if rot else(.3,.42)),.22,tin)
    lathe([(.32,1.6),(.32,1.66)],(x-(w/2-.7 if rot else L/2-.8),y+(L/2-.8 if rot else -w/2+.7),0),mat('dot',(.10,.10,.10),0,.7),24)
    if name:text(name,x,y,1.662,1.05,mat('ink',(.30,.31,.31),0,.6),math.pi/2 if rot else 0)
def cancap(x,y,r=4.75,old=0,bad=0,label='',tabs=True,rot=0):
    s=r/4.75;base=r*1.03;ch=1.5*s
    pts=[(-base+ch,-base),(base,-base),(base,base),(-base+ch,base),(-base,base-ch),(-base,-base+ch)]
    n=len(pts);v=[(a,b,.15) for a,b in pts]+[(a,b,1.3*s) for a,b in pts];o=mesh(v,[list(range(n))[::-1],[n+i for i in range(n)]]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)],plast,(x,y,0),False)
    if tabs:
        for q in(-1,1):box(x+q*(r+1.5*s),y,.22,3.6*s,1.35*s,.2,lead,.05)
    H=6.2*s
    side=mat('sleeve',(.10,.17,.36),.6,.35) if old else mat('sleeve2',(.72,.73,.75),1,.3)
    top=alu
    dome=1.15*s if bad else .0
    pr=[(r*.93,1.2*s),(r*.93,1.9*s),(r*.86,2.2*s),(r*.95,2.6*s),(r*.97,H-.6*s),(r*.95,H-.22*s),(r*.90,H),(r*.89,H-.3)]
    lathe(pr,(x,y,0),side,96)
    tp=[(r*.905,H-.02),(r*.86,H+.05),(r*.82,H-.05)]+[(r*.82*(1-t/12),H-.05+dome*math.sin(t/12*math.pi/2)) for t in range(1,12)];lathe(tp,(x,y,0),top,96)
    # vent cross pressed in the top
    dk=mat('vent',(.10,.10,.11),1,.5) if not bad else noisy(mat('ventb',(.05,.028,.012),0,.7),6,.8)
    zt=lambda q:H-.05+dome*math.sqrt(max(0,1-(q/(r*.82))**2))*.98
    for a in(math.pi/4,-math.pi/4):
        N=14;pp=[]
        for i in range(N+1):
            q=(i/N*2-1)*r*.60;pp.append((x+q*math.cos(a),y+q*math.sin(a),zt(q)+(.02 if not bad else .10)))
        tube(pp,.055*s if not bad else .17*s,dk,3)
    # minus: painted segment on +x
    ink=mat('segm',(.045,.05,.06),0,.4)
    sv=[];A=.95
    R0=r*.80
    N=30
    for i in range(N+1):
        a=-A+2*A*i/N;ca=math.cos(a);inner=R0*math.cos(A)/ca
        for q in(inner,R0):sv.append((q*ca,q*math.sin(a),zt(q)+.03))
    if not bad:mesh(sv,[(2*i,2*i+1,2*i+3,2*i+2) for i in range(N)],ink,(x,y,0))
    if bad:
        cr=noisy(mat('crust',(.16,.075,.022),0,.75,1),3.0,1.0,.3);random.seed(5)
        for i in range(58):
            a=random.choice([.785,-.785,2.356,-2.356])+random.gauss(0,.22);q=abs(random.gauss(0,.27))*r;rr=random.uniform(.12,.42)*(1.2-q/r)
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2,radius=rr,location=(x+q*math.cos(a),y+q*math.sin(a),zt(q)));o=C.object;o.scale[2]=.5;o.select_set(False);add(o,cr)
        wet=mat('wet',(.30,.13,.02),0,.08,.55)
        lathe([(1.9,-.0),(1.7,.06),(1.0,.08)],(x+.9,y-.9,zt(1.6)-.1),wet,40,.12)
    if label:
        for i,l in enumerate(label.split('|')):text(l,x-.3*s,y+(1.1-i*1.5)*s,zt(0)+.04,1.35*s,mat('ink3',(.03,.03,.05),0,.5))
def inductor(x,y,w=7,mark='R30'):
    box(x,y,2.0,w,w,3.9,noisy(mat('ferr',(.10,.10,.105),.2,.55),12,.5,.05),.35);text(mark,x,y,3.97,1.9,mat('ink4',(.55,.55,.53),0,.6))
    for q in(-1,1):box(x+q*w*.5,y,.25,1.2,w*.55,.4,tin,.1)
def fuse(old=0):
    m=noisy(mat('fbody',(.80,.78,.70) if not old else(.30,.24,.18),0,.35),5,.1)
    box(0,0,1.6,9.0,3.1,3.0,m,.35)
    for q in(-1,1):box(q*4.95,0,1.62,2.4,3.4,3.3,tin if not old else dull,.4)
    if old:
        s=noisy(mat('soot',(.012,.009,.007),0,.9),3,1,.3)
        random.seed(3)
        for i in range(60):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2,radius=random.uniform(.2,.6),location=(random.gauss(.3,.8),random.gauss(0,.55),3.12));o=C.object;o.scale[2]=.18;o.select_set(False);add(o,s)
def fet(old=0):
    box(0,4.0,.35,5.2,2.6,.5,lead,.12)
    for x in(-2.1,2.1):box(x,-4.1,.3,1.1,2.4,.4,lead,.08);box(x,-3.2,.8,1.1,.4,1.2,lead,.08)
    box(0,-3.3,.9,1.1,.7,.4,lead,.08)
    box(0,.0,1.45,6.2,6.7,2.6,blk,.3);box(0,2.7,2.76,5.4,.7,.03,mat('shine',(.05,.05,.055),0,.2),.01)
    lathe([(.35,2.75),(.3,2.77)],(-2.4,-2.5,0),mat('dot',(.08,.08,.08),0,.7),24)
    if old:
        s=noisy(mat('crater',(.10,.085,.07),0,.95),5,1,.4);d=mat('hole',(.004,.003,.003),0,1);random.seed(8)
        for i in range(60):
            a=random.random()*6.28;q=random.gauss(1.1,.28);bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2,radius=random.uniform(.12,.4),location=(q*math.cos(a)+.2,q*math.sin(a)-.2,2.72));o=C.object;o.scale[2]=.4;o.select_set(False);add(o,s)
        lathe([(1.0,2.77),(.9,2.8)],(.2,-.2,0),d,30,.12)
        for pp in([(.2,-.2),(-1.2,1.0),(-1.6,2.2),(-2.8,3.0)],[(.2,-.2),(1.3,-1.1),(1.6,-2.3),(2.9,-3.0)]):tube([(a,b,2.77) for a,b in pp],.07,d,2)
def conn(old=0):
    pl=noisy(mat('pl',(.022,.023,.026),0,.36),10,.15,.02)
    box(0,0,1.0,16.6,7.2,2.0,pl,.3);box(0,4.4,2.2,3.4,1.9,3.6,pl,.3)
    W=16.6;Hh=7.2
    for y in(-3.4,0,3.4):box(0,y,3.2,W,.42 if y==0 else .5,3.4,pl,.12)
    for k in range(5):box(-8.05+k*4.02,0,3.2,.5,Hh,3.4,pl,.12)
    br=noisy(mat('melt',(.045,.024,.014),0,.42),1.2,.8,.4);cu=mat('pin',(.88,.70,.36),1,.25);cb=mat('pinb',(.08,.045,.03),.6,.7)
    for k in range(8):
        x=-6.3+(k%4)*4.2;y=1.7-(k//4)*3.4;hot=old and k%4>=2
        box(x,y,2.6,1.1,1.1,3.0,cb if hot else cu,.22)
    if old:
        random.seed(6)
        for i in range(70):
            x=random.uniform(1.6,8.1);y=random.choice([-3.4,0,3.4])+random.gauss(0,.3);bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3,radius=random.uniform(.3,.8),location=(x,y,4.4));o=C.object;o.scale=(1.9,1,.35);o.select_set(False);add(o,br)
def chip():
    box(0,0,.35,10.8,9.0,.5,mat('subs',(.02,.09,.05),0,.4),.05);box(0,0,.95,10.5,8.7,.9,blk,.08)
    lathe([(.4,1.4),(.36,1.43)],(-4.3,3.4,0),mat('dot2',(.35,.35,.34),0,.7),24)
# ------------------------------------------------ boards
PAL={'mb':((7,58,36),(16,92,56)),'psu':((98,74,42),(124,96,58)),'gpu':((11,22,30),(22,41,52))}
def board(W,H,pal,pads,parts,labels,seed,arcs=()):
    P=40;random.seed(seed);np.random.seed(seed);w,h=int(W*P),int(H*P);X=lambda x:int((x+W/2)*P);Y=lambda y:int((H/2-y)*P)
    mask,tr=PAL[pal];col=Image.new('RGB',(w,h),mask);d=ImageDraw.Draw(col);ro=Image.new('L',(w,h),78);rd=ImageDraw.Draw(ro);me=Image.new('L',(w,h),0);md=ImageDraw.Draw(me);hg=Image.new('L',(w,h),100);hd=ImageDraw.Draw(hg)
    ink=(226,232,222) if pal!='psu' else(238,232,214)
    def line(pts,wd):
        q=[(X(a),Y(b)) for a,b in pts];ww=int(wd*P)
        for Dd,c in((d,tr),(hd,140)):
            Dd.line(q,fill=c,width=ww,joint='curve')
            for p in q:Dd.ellipse([p[0]-ww//2,p[1]-ww//2,p[0]+ww//2,p[1]+ww//2],fill=c)
    def poly(pts):
        q=[(X(a),Y(b)) for a,b in pts];d.polygon(q,fill=tuple(int(a*.55+b*.45) for a,b in zip(mask,tr)));hd.polygon(q,fill=126)
    poly([(-W/2,H/2),(W/2,H/2),(W/2,H/2-9),(6,H/2-9),(2,H/2-13),(-W/2,H/2-13)]);poly([(-W/2,-H/2),(W/2,-H/2),(W/2,-H/2+16),(4,-H/2+16),(0,-H/2+12),(-W/2,-H/2+12)])
    for i,p in enumerate(pads):
        x,y=p[0],p[1];s=1 if (y>3.5 if len(p)<5 else y>p[4]) else -1;k=1 if x>0 else -1
        if len(p)>5 and p[5]:line([(x,y),(x+k*p[5],y),(x+k*(p[5]+3),y+s*3),(x+k*(p[5]+3),s*H/2)],1.5)
        elif p[2]>1.5:line([(x,y),(x,y+s*6),(x+k*3,y+s*9),(x+k*3,s*H/2)],1.3 if i%2 else .8)
    for k in range(10):line([(-W/2+.8+k*.85,-H/2),(-W/2+.8+k*.85,-9+k*.4),(-W/2+4+k*.85,-5.8+k*.4),(-W/2+4+k*.85,1.5+k*.4)] if k<5 else [(-W/2+.8+k*.85,-H/2),(-W/2+.8+k*.85,-15),(-W/2+6+k*.85,-10)],.27)
    for k in range(8):line([(W/2-1-k*.85,H/2),(W/2-1-k*.85,-7-k),(W/2-.5-k*.4,-11-k),(W/2-.5-k*.4,-H/2)],.28)
    for q in range(5):
        x=random.uniform(-15,15);y=random.uniform(-25,-15);line([(x,y),(x+random.choice([-4,4]),y+4),(x+random.choice([-4,4]),y+8)],.5)
    def pad(x,y,a,b,o=False):
        q=[X(x-a/2),Y(y+b/2),X(x+a/2),Y(y-b/2)];g=[q[0]-5,q[1]-5,q[2]+5,q[3]+5];f=(lambda Dd,bb,c:Dd.ellipse(bb,fill=c)) if o else(lambda Dd,bb,c:Dd.rounded_rectangle(bb,9,fill=c))
        f(d,g,tuple(int(v*.6) for v in mask));f(hd,g,88);f(d,q,(216,172,94) if pal!='psu' else(206,132,84));f(rd,q,72);f(md,q,255);f(hd,q,150)
    keep=[(p[0],p[1]) for p in pads]
    for _ in range(95):
        x,y=random.uniform(-W/2+1,W/2-1),random.uniform(-H/2+1,H/2-1)
        if any((x-a)**2+(y-b)**2<9 for a,b in keep) or any(abs(x-a)<c/2+1 and abs(y-b)<e/2+1 for a,b,c,e in parts):continue
        pad(x,y,.75,.75,True);q=.17*P;d.ellipse([X(x)-q,Y(y)-q,X(x)+q,Y(y)+q],fill=(12,16,14))
    for p in pads:
        pad(p[0],p[1],p[2],p[3],p[2]==p[3] and p[2]>1.6 or p[2]==p[3]==1.7)
        if len(p)>6 and p[6]:q=p[6]*P;d.ellipse([X(p[0])-q,Y(p[1])-q,X(p[0])+q,Y(p[1])+q],fill=(14,13,12));md.ellipse([X(p[0])-q,Y(p[1])-q,X(p[0])+q,Y(p[1])+q],fill=0)
    def silk(fn):fn(d,ink);fn(rd,170)
    for a in arcs:silk(lambda Dd,c:a(Dd,c,X,Y,P))
    for x,y,s,z in labels:
        f=ImageFont.truetype(FONT,int(z*P));silk(lambda Dd,c:Dd.text((X(x),Y(y)),s,font=f,fill=c,anchor='mm'))
    n=np.random.normal(0,1,(h//2,w//2));n=np.array(Image.fromarray(((n*40)+128).clip(0,255).astype('uint8')).resize((w,h)).filter(ImageFilter.GaussianBlur(1.5))).astype(float)-128
    Image.fromarray((np.array(col).astype(float)+n[...,None]*.12).clip(0,255).astype('uint8')).save(TMP+'c.png')
    m=np.array(me);Image.fromarray(np.dstack([np.zeros_like(m),(np.array(ro)+n*.35).clip(0,255).astype('uint8'),m])).save(TMP+'o.png')
    z=np.array(hg.filter(ImageFilter.GaussianBlur(3))).astype(float)+n*.06;gy,gx=np.gradient(z);N=np.dstack([-gx*.1,gy*.1,np.ones_like(z)]);N/=np.linalg.norm(N,axis=2,keepdims=True);Image.fromarray(((N*.5+.5)*255).astype('uint8')).save(TMP+'n.png')
    a=mat('pcb',(1,1,1));t=a.node_tree;b=t.nodes['Principled BSDF']
    def im(p,nc):
        q=t.nodes.new('ShaderNodeTexImage');q.image=D.images.load(TMP+p)
        if nc:q.image.colorspace_settings.name='Non-Color'
        return q
    c,o,nn=im('c.png',0),im('o.png',1),im('n.png',1);s=t.nodes.new('ShaderNodeSeparateColor');nm=t.nodes.new('ShaderNodeNormalMap');L=t.links.new
    L(c.outputs[0],b.inputs['Base Color']);L(o.outputs[0],s.inputs[0]);L(s.outputs[1],b.inputs['Roughness']);L(s.outputs[2],b.inputs['Metallic']);L(nn.outputs[0],nm.inputs['Color']);L(nm.outputs[0],b.inputs['Normal'])
    bpy.ops.mesh.primitive_plane_add(size=1);q=C.object;q.scale=(W,H,1);bpy.ops.object.transform_apply(scale=True);q.select_set(False);q.data.materials.append(a)
# ------------------------------------------------ camera, light
def env(wd):   # a dim workshop with soft boxes: gives metal something to mirror
    h,w=256,512;v,u=np.mgrid[0:h,0:w];th=(v+.5)/h*math.pi;ph=(u+.5)/w*2*math.pi
    d=np.dstack([np.sin(th)*np.cos(ph),np.sin(th)*np.sin(ph),np.cos(th)])   # x,y,z
    im=np.zeros((h,w,3))+np.array([.10,.115,.14]);dot=lambda a:(d@(np.array(a)/np.linalg.norm(a)))
    im+=np.clip(dot((-.55,.6,.6)),0,1)[...,None]**3*np.array([.55,.52,.48])
    for a,k,p,c in(((-.45,.35,.85),1.5,60,(1,.96,.9)),((.62,.45,.65),1.3,50,(.75,.88,1)),((.1,-.75,.65),.9,40,(1,.82,.62)),((-.8,-.3,.5),.5,30,(.8,.9,1))):
        im+=(np.clip(dot(a),0,1)**p)[...,None]*k*np.array(c)
    im*=np.where(d[...,2:]<0,.5,1)
    i=D.images.new('env',w,h,float_buffer=True);px=np.ones((h,w,4),np.float32);px[...,:3]=np.roll(im[:,::-1],w//2,1)[::-1];i.pixels.foreach_set(px.ravel());i.update()
    n=wd.node_tree.nodes.new('ShaderNodeTexEnvironment');n.image=i;wd.node_tree.links.new(n.outputs[0],wd.node_tree.nodes['Background'].inputs[0])
def shoot(name,w,h,cx=0,cy=0,alpha=True,px=None,look=True):
    s=C.scene;s.render.engine='CYCLES';s.cycles.samples=SMP;s.cycles.use_denoising=True;s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast';s.view_settings.exposure=.35;s.render.film_transparent=alpha
    wd=D.worlds.new('w');s.world=wd;wd.use_nodes=True;env(wd)
    def area(l,t,sx,sy,e,c):
        a=D.lights.new('a','AREA');a.shape='RECTANGLE';a.size=sx;a.size_y=sy;a.energy=e;a.color=c;o=D.objects.new('a',a);C.collection.objects.link(o);o.location=l;o.rotation_euler=(Vector(t)-Vector(l)).to_track_quat('-Z','Y').to_euler()
    area((-30,34,42),(0,0,0),22,32,36000,(1,.95,.88));area((38,20,34),(0,0,0),8,40,16000,(.75,.87,1));area((0,-50,34),(0,0,0),40,6,10000,(1,.85,.7))
    c=D.cameras.new('c');c.type='ORTHO';o=D.objects.new('c',c);C.collection.objects.link(o);o.location=(cx,cy,90);c.clip_end=300;s.camera=o;c.ortho_scale=max(w,h)
    k=(px or 1.5)*U*SC;s.render.resolution_x=round(w*k);s.render.resolution_y=round(h*k);s.render.image_settings.color_mode='RGBA' if alpha else'RGB'
    s.render.filepath=TMP+'x.png';bpy.ops.render.render(write_still=True);Image.open(TMP+'x.png').save(OUT+'/'+name+'.webp',quality=90 if not alpha else 94,method=6)
W,H=44,60;OY=3.5   # the work site is 70 bench units above the middle
def bgcaps():
    pads=[(-6.4,OY,3.6,3.0,0,3),(6.4,OY,3.6,3.0,0,3)];parts=[(0,OY,11,11),(-14.5,OY+13,11,10),(13.5,OY+14.5,9,9),(-2.5,OY+14.5,9,8),(16.5,OY+3,6,3),(16.5,OY-3,6,3),(-16.5,OY+3.4,6,3),(-16.5,OY-3.4,6,3),(0,-26,44,8),(-15,-10,8,14),(14,-11,14,12)]
    def ring(Dd,c,X,Y,P):
        r=5.35*P;Dd.arc([X(0)-r,Y(OY)-r,X(0)+r,Y(OY)+r],20,160,fill=c,width=8);Dd.arc([X(0)-r,Y(OY)-r,X(0)+r,Y(OY)+r],200,340,fill=c,width=8)
        for k in range(7):
            x=1.2+k*.6;y=math.sqrt(max(0,4.9**2-x*x))
            Dd.line([(X(x),Y(OY+y)),(X(x),Y(OY-y))],fill=c,width=7)
    board(W,H,'mb',pads,parts,[(-6.4,OY+3.1,'+',2.6),(6.4,OY+3.1,'–',2.6),(0,OY-6.6,'EC14',1.35),(16.5,OY+5,'C88',1.2),(16.5,OY-5.1,'R91',1.2),(-16.5,OY+5.4,'C76',1.2),(-16.5,OY-5.4,'R70',1.2),(-2,-17.6,'PM-2 REV 1.4',1.2)],3,[ring])
    cancap(-15,OY+14.5,4.75,label='561|6.3V');cancap(14.5,OY+15.2,4.0,label='100|16V');inductor(0,OY+16,8);smd(16.5,OY+3,'c');smd(16.5,OY-3,'r',mark='103');smd(-16.5,OY+3.4,'c');smd(-16.5,OY-3.4,'r',mark='472')
    soic(-14.5,-13,6,name='PM8803',rot=1);cancap(15,-14,4.75,label='561|6.3V');smd(3,-12,'c',1.5708);smd(6,-12,'c',1.5708);smd(-3,-12,'r',1.5708)
    for x in(-14,-9,-4,1,6,11):cone((x,-26),tin)
def psuset(l,pads,arcs,lab,seed):
    board(W,H,'psu',pads,[(0,OY,14,14),(-14,OY+17,14,12),(12,OY+17,12,12),(-17,-13,8,14),(16,-13,10,12),(-17,OY,6,10),(17,OY,6,10)],lab,seed,arcs)
    cancap(-14,OY+17.5,6.0,tabs=False,label='330|400V',old=1);inductor(12,OY+17.5,8.5,'470');smd(-17,OY+3,'r',mark='471');smd(-17,OY-3,'c');smd(17,OY+3,'c');smd(17,OY-3,'r',mark='100');soic(-15.5,-13,4,1.6,name='FA5',rot=1);cancap(15,-14,4.4,tabs=False,label='220|25V')
    for p in((-1,OY+15),(-1,OY+20),(3,-20),(-4,-21),(7,-24),(-9,-25)):cone(p,tin,1.6,1.5)
def bgfuse():
    f=lambda Dd,c,X,Y,P:Dd.rounded_rectangle([X(-9.2),Y(OY+3),X(9.2),Y(OY-3)],14,outline=c,width=7)
    psuset(0,[(-6.0,OY,4.4,4.4*.95,0,4),(6.0,OY,4.4,4.4*.95,0,4)],[f],[(0,OY-4.3,'F1',1.7),(-17,OY+5.2,'R12',1.2),(17,OY+5.2,'C9',1.2),(0,-16.5,'! 400 V !',1.6)],4)
def bgfet():
    f=lambda Dd,c,X,Y,P:Dd.line([(X(-4.2),Y(OY-3)),(X(-4.2),Y(OY+7)),(X(4.2),Y(OY+7)),(X(4.2),Y(OY-3))],fill=c,width=7)
    psuset(0,[(0,OY+4.6,6.6,4.4,0),(-2.1,OY-4.6,2.2,3.6,9),(2.1,OY-4.6,2.2,3.6,9)],[f],[(0,OY+8.4,'Q3',1.7),(-2.1,OY-7.7,'G',1.2),(2.1,OY-7.7,'S',1.2),(0,-16.5,'! 400 V !',1.6)],5)
def bgconn():
    pads=[(-6.3+(k%4)*4.2,OY+1.8-(k//4)*3.6,2.5,2.5,OY,0,.6) for k in range(8)]
    f=lambda Dd,c,X,Y,P:Dd.rectangle([X(-8.8),Y(OY+4.1),X(8.8),Y(OY-4.1)],outline=c,width=7)
    board(W,H,'gpu',pads,[(0,OY,20,12),(-13,OY+15,16,10),(11,OY+15,14,10),(0,-15,40,12),(17,OY,8,10),(-17,OY,8,10)],[(0,OY+5.6,'PWR1  12V',1.4),(-16.5,OY+5.2,'R5',1.2),(16.5,OY+5.2,'C31',1.2)],6,[f])
    for x in(-15,-6,4,13.5):inductor(x,OY+16,7,'R22')
    for y in(3,-1.5):smd(-16.5,OY+y,'r',mark='R005');smd(16.5,OY+y,'c')
    cancap(-15,-13,4.2,tabs=False,label='270|16V');cancap(-4.5,-13,4.2,tabs=False,label='270|16V');soic(9,-13,6,name='NCP81');smd(18,-10,'c');smd(18,-14,'c')
def bgback():
    pads=[(-8.25+(k%4)*5.5,OY+3.25-(k//4)*6.5,3.7,3.7,OY,0,.62) for k in range(8)]
    board(W,H,'gpu',pads,[(0,OY,24,16),(-14,-14,10,10),(12,-14,12,10),(0,OY+18,40,8)],[(0,OY+7.6,'12V',1.4),(0,OY-7.6,'GND',1.4)],7)
    for i in range(9):smd(-16+i*4,OY+16,'c',1.5708)
    for i in range(6):smd(-15+i*3.2,-13,'r' if i%2 else 'c',1.5708)
    soic(12,-14,6,name='25Q80')
def bgbga():
    pads=[(-3.9+(k%4)*2.6,OY+2.6-(k//4)*2.6,1.7,1.7) for k in range(12)]
    def f(Dd,c,X,Y,P):
        Dd.rectangle([X(-5.8),Y(OY+4.9),X(5.8),Y(OY-4.9)],outline=c,width=7);Dd.polygon([(X(-6.4),Y(OY+5.5)),(X(-4.6),Y(OY+5.5)),(X(-6.4),Y(OY+3.7))],fill=c)
    board(W,H,'gpu',pads,[(0,OY,13,11),(0,OY+18,12,10),(-15,OY+2,12,10),(15,OY+2,12,10),(0,-14,40,10)],[(0,OY+6.5,'U4',1.4)],8,[f])
    ink=mat('ink',(.30,.31,.31),0,.6)
    for x,y in((-15.4,OY),(15.4,OY),(0,OY+16.5),(-15.4,OY+16.5),(15.4,OY+16.5)):
        box(x,y,.35,10.8,9.0,.5,mat('subs',(.02,.09,.05),0,.4),.05);box(x,y,.95,10.5,8.7,.9,blk,.08);text('D8BZC',x,y+.6,1.41,1.5,ink);text('GDDR6',x,y-1.4,1.41,1.0,ink)
    for i in range(6):smd(-7.5+i*3,OY+9.3,'c',1.5708,.8)
    for i in range(6):smd(-7.5+i*3,OY-8.6,'c' if i%3 else 'r',1.5708,.8)
    soic(-13,-14,6,name='RT8816');inductor(4,-15,8,'R15');inductor(14.5,-15,8,'R15')
# ------------------------------------------------ tools: the tip at the origin, the body goes up-right
def aim(objs,d,at=(0,0,0)):
    q=Vector(d).normalized().to_track_quat('Z','Y')
    for o in objs:o.rotation_mode='QUATERNION';o.rotation_quaternion=q;o.location=at
def iron():
    warm=mat('warm',(.72,.62,.52),1,.22);ir=mat('irontip',(.36,.33,.31),1,.36);grip=noisy(mat('grip',(.015,.045,.09),0,.55),20,.2,.03);ora=mat('ora',(.75,.22,.02),0,.45)
    a=[lathe([(.10,0),(.30,.10),(.42,.5),(.50,1.2)],(0,0,0),tin,48),lathe([(.50,1.2),(.98,4.0),(1.5,7.0),(1.75,8.0),(1.75,10.4)],(0,0,0),ir,64),lathe([(2.1,10.0),(2.35,10.3),(2.35,16),(2.2,16.2),(2.2,16.6),(2.35,16.8),(2.35,19)],(0,0,0),steel,64),lathe([(2.9,18.6),(3.3,19.2),(3.3,20.5)],(0,0,0),ora,64),lathe([(3.1,20.4),(3.5,21)]+[(3.5-.18*(i%2),21+i*.7) for i in range(56)]+[(3.3,62)],(0,0,0),grip,64)]
    aim(a,(.62,.78,.62),(0,0,.1))
def air():
    dk=noisy(mat('hg',(.02,.022,.026),0,.5),20,.2,.03);red=mat('red',(.6,.03,.02),0,.4)
    v=lathe([(1.25,0),(1.7,0),(1.7,5),(2.2,6.2),(2.2,12),(2.5,12.3),(2.5,13.4)],(0,0,0),mat('nz',(.66,.64,.62),1,.24),64);i=lathe([(1.5,-.03),(1.2,.02)],(0,0,0),mat('glow',(.9,.18,.03),0,.6,1,0,2.5),48)
    a=[v,i,lathe([(3.2,13.2),(3.6,13.8),(3.6,15)],(0,0,0),red,64),lathe([(3.5,14.8),(4.0,15.4)]+[(4.0-.2*(k%2),15.4+k*.8) for k in range(54)]+[(3.9,62)],(0,0,0),dk,64)]
    aim(a,(.5,.86,.75),(.9,1.5,2.0))
def braid():
    cu=mat('cu',(.72,.30,.10),1,.32);sn=mat('sn',(.78,.78,.80),1,.25);L=30;w=1.5
    for k in range(9):
        for s in(-1,1):
            pp=[]
            for i in range(121):
                t=i/120*L-1.6;ph=t*1.35+k*2*math.pi/9;pp.append((w*math.cos(ph)*s,t,.45+.24*math.sin(ph*2+s*1.57)))
            for a,b,m in((0,18,sn),(17,121,cu)):
                v=pp[a:b:1];c=D.curves.new('w','CURVE');c.dimensions='3D';c.bevel_depth=.13;c.bevel_resolution=2;q=c.splines.new('POLY');q.points.add(len(v)-1)
                for z,p in zip(q.points,v):z.co=(*p,1)
                o=D.objects.new('w',c);C.collection.objects.link(o);c.materials.append(m);o.rotation_euler[2]=-math.atan2(.78,.62)
def arm(s):
    st=mat('tw',(.66,.67,.69),1,.24);v=[];f=[];N=30;d=Vector((.62,.78));n=Vector((.78,-.62))
    for i in range(N+1):
        t=i/N;L=t*52;bow=s*1.7*math.sin(t*math.pi);w=.22+min(1,t*2.2)*.85
        for a,z in((-w,0),(w,0),(w,.45),(-w,.45)):
            p=d*L+n*(a+bow);v.append((p.x,p.y,z+.3+L*.35))
    for i in range(N):
        for k in range(4):f.append((i*4+k,i*4+(k+1)%4,i*4+4+(k+1)%4,i*4+4+k))
    f+=[(0,1,2,3),(N*4+3,N*4+2,N*4+1,N*4)];o=mesh(v,f,st);q=o.modifiers.new('b','BEVEL');q.width=.06;q.segments=2
def pen():
    am=mat('amber',(.42,.095,.0),0,.15);pl=mat('syr',(.75,.80,.84),0,.08,.16);a=[lathe([(.18,0),(.26,.02),(.26,6)],(0,0,0),steel,32),lathe([(.5,5.6),(1.1,6.4),(1.1,8.4)],(0,0,0),mat('hub',(.02,.30,.55),0,.3),40),lathe([(1.0,8.2),(2.15,9.6),(2.15,26)],(0,0,0),am,48),lathe([(1.2,8.1),(2.4,9.5),(2.4,60)],(0,0,0),pl,48),lathe([(2.1,25.9),(2.1,27.5)],(0,0,0),mat('rub',(.02,.02,.02),0,.6),40)]
    aim(a,(.62,.78,.6),(0,0,.3))
def pump():
    te=mat('te',(.82,.82,.78),0,.4);bl=mat('pb',(.02,.16,.48),.7,.3);a=[lathe([(.35,0),(.75,0),(.95,3),(1.2,5)],(0,0,0),te,40),lathe([(1.2,4.8),(2.6,5.6),(2.9,6.4),(2.9,24)],(0,0,0),bl,64),lathe([(3.1,12),(3.2,12.2),(3.2,14),(3.1,14.2)],(0,0,0),steel,64),lathe([(3.0,24),(3.0,26),(1.0,26.2),(1.0,34),(2.2,34.2),(2.2,36)],(0,0,0),mat('dk',(.02,.02,.02),0,.5),48)]
    aim(a,(.62,.78,.62),(0,0,.4))
def wire():tube([(0,0,.5),(-3.2,2.4,1.6),(-9,7.6,4),(-20,16,8)],.36,mat('sw',(.78,.79,.81),1,.22),8)
def ball(r):
    m=mat('b',(.86,.87,.89) if r<.2 else(.50,.50,.52),1,r)
    if r>.3:noisy(m,3,.25,.1)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=96,ring_count=48,radius=5);o=C.object;o.select_set(False);add(o,m)
def bgcore():   # chipswap.gd: 1 blender unit = 12 of its board units, the footprint is in the middle
    pads=[(-6.5+i,6.5-j,.62,.62) for i in range(14) for j in range(14)]
    def f(Dd,c,X,Y,P):
        for a in(-1,1):
            for b in(-1,1):
                Dd.line([(X(a*8),Y(b*5.4)),(X(a*8),Y(b*8)),(X(a*5.4),Y(b*8))],fill=c,width=8)
        Dd.polygon([(X(8.6),Y(8.6)),(X(6.4),Y(8.6)),(X(8.6),Y(6.4))],fill=c)
    board(W,H,'gpu',pads,[(0,0,19,19),(0,17,40,11),(-15.5,0,10,44),(15.5,0,10,44),(0,-19,44,14)],[(9.6,7.2,'1',1.5),(-3,-9.2,'U1  GPU',1.2)],9,[f])
    ink=mat('ink',(.30,.31,.31),0,.6)
    for x,y in((-15.6,6),(-15.6,-6),(15.6,6),(15.6,-6),(-6,16.5),(6,16.5)):
        v=abs(x)<10;box(x,y,.35,10.6 if v else 8.8,8.8 if v else 10.6,.5,mat('subs',(.02,.09,.05),0,.4),.05);box(x,y,.9,10.3 if v else 8.5,8.5 if v else 10.3,.8,blk,.08);text('D9ZCM',x,y,1.31,1.4,ink,0 if v else 1.5708)
    for i in range(9):smd(-8+i*2,10.6,'c',1.5708,.62)
    for i in range(9):smd(-8+i*2,-11,'c' if i%3 else 'r',1.5708,.62)
    for x in(-15,-6.5,2):inductor(x,-19,7,'R22')
    cancap(11.5,-19,3.6,tabs=False,label='470|2.5V')
def core(dead=0):
    sb=noisy(mat('csub',(.008,.06,.032),0,.38),18,.06,.01);box(0,0,.45,14.6,14.6,.8,sb,.1);box(0,0,.87,9.9,9.9,.06,mat('ufill',(.02,.025,.025),0,.6),.02)
    die=mat('die',(.42,.44,.50),1,.14);box(0,0,1.15,9.0,9.0,.6,die,.03)
    for i in range(11):
        for s in(-1,1):
            if abs(i-5)<6:smd(-5.5+i*1.1,s*5.95,'c',1.5708,.36);smd(s*5.95,-5.5+i*1.1,'c',0,.36)
    lathe([(.45,.86),(.42,.89)],(6.5,6.5,0),mat('key',(.85,.84,.78),0,.5),32)
    if dead:
        sc=noisy(mat('scorch',(.02,.014,.010),.2,.8),3,1,.3);random.seed(4);lathe([(1.5,1.46),(1.2,1.48),(.2,1.49)],(2.3,-1.6,0),sc,48,.14)
        ht=mat('tint',(.16,.08,.05),1,.25,.35);lathe([(2.6,1.455),(2.5,1.458)],(2.3,-1.6,0),ht,48,.09)
        for a in(.4,2.2,3.9,5.2):tube([(2.3+math.cos(a)*q,-1.6+math.sin(a+q*.12)*q,1.47) for q in(1,2,3)],.035,mat('crk',(.01,.01,.01),0,1),2)
def stencil():
    st=noisy(mat('stc',(.27,.28,.30),1,.32),25,.06,.01);P=1.2
    bpy.ops.mesh.primitive_plane_add(size=1);q=C.object;q.scale=(19,19,1);q.location=(0,0,0);q.select_set(False);add(q,mat('under',(.012,.075,.042),0,.5),False)
    bpy.ops.mesh.primitive_cube_add(size=1,location=(0,0,.45));o=C.object;o.scale=(18.6,18.6,.5);bpy.ops.object.transform_apply(location=False,scale=True)
    for i in range(12):
        for j in range(12):
            bpy.ops.mesh.primitive_cylinder_add(radius=.40,depth=2,vertices=32,location=((i-5.5)*P,(j-5.5)*P,.45));c=C.object;c.select_set(False)
            if i==j==0:cut=c
            else:c.parent=None
    cy=[x for x in bpy.data.objects if x.name.startswith('Cylinder')];bpy.ops.object.select_all(action='DESELECT')
    for x in cy:x.select_set(True)
    bpy.context.view_layer.objects.active=cy[0];bpy.ops.object.join();cut=C.object;m=o.modifiers.new('b','BOOLEAN');m.object=cut;m.solver='EXACT';bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier='b');bpy.data.objects.remove(cut);add(o,st)
    for a in(-1,1):
        for b in(-1,1):lathe([(.7,.7),(.65,.95),(.3,1.0)],(a*8.4,b*8.4,0),lead,32)
def vac():
    bl=mat('vb',(.02,.02,.024),0,.35);cup=mat('cup',(.03,.16,.42),0,.35);a=[lathe([(1.5,0),(1.6,.15),(.9,1.3),(.7,2.2)],(0,0,0),cup,48),lathe([(.42,2.0),(.42,6),(1.0,7),(1.5,8.2),(1.5,60)],(0,0,0),bl,48),lathe([(1.6,11),(1.6,12.2)],(0,0,0),steel,48)]
    aim(a,(.50,.72,.75),(0,0,.2))
J={'bg_core':(bgcore,W,H,0,0,0),'p_core':(core,16,16,0,0,1),'p_core_dead':(lambda:core(1),16,16,0,0,1),'p_stencil':(stencil,20,20,0,0,1),'t_vac':(vac,30,38,13,17,1),
 'bg_caps':(bgcaps,W,H,0,0,0),'bg_fuse':(bgfuse,W,H,0,0,0),'bg_fet':(bgfet,W,H,0,0,0),'bg_conn':(bgconn,W,H,0,0,0),'bg_back':(bgback,W,H,0,0,0),'bg_bga':(bgbga,W,H,0,0,0),
 'p_cap':(lambda:cancap(0,0),17,11,0,0,1),'p_cap_old':(lambda:cancap(0,0,old=1),17,11,0,0,1),'p_cap_bad':(lambda:cancap(0,0,old=1,bad=1),17,11,0,0,1),'p_fuse':(fuse,14,5,0,0,1),'p_fuse_bad':(lambda:fuse(1),14,5,0,0,1),
 'p_fet':(fet,8,12,0,0,1),'p_fet_bad':(lambda:fet(1),8,12,0,0,1),'p_conn':(conn,18,12,0,1,1),'p_conn_bad':(lambda:conn(1),18,12,0,1,1),'p_chip':(chip,12,10,0,0,1),
 't_iron':(iron,30,38,13,17,1),'t_air':(air,30,40,13,18,1),'t_braid':(braid,24,28,10,12,1),'t_arm_l':(lambda:arm(-1),32,38,14,17,1),'t_arm_r':(lambda:arm(1),32,38,14,17,1),'t_pen':(pen,30,38,13,17,1),'t_pump':(pump,26,32,11,14,1),'t_wire':(wire,22,18,-10,8,1),
 'm_shiny':(lambda:ball(.12),10,10,0,0,1),'m_dull':(lambda:ball(.5),10,10,0,0,1)}
for j in(JOBS or J):
    reset();fn,w,h,cx,cy,a=J[j];fn();shoot(j,w,h,cx,cy,bool(a))
    print('BAKED',j,flush=True)
