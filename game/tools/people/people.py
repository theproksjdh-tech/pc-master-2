"""Portraits of the people in the game: sculpted with distance fields, rendered with Cycles.
/root/bvenv/bin/python people.py OUT_DIR [px] [name ...]"""
import sys, math, random, zlib, os
import numpy as np, bpy
from skimage.measure import marching_cubes

def hx(s): 
    c=[int(s[i:i+2],16)/255 for i in (0,2,4)]
    return np.array([x/12.92 if x<.04045 else ((x+.055)/1.055)**2.4 for x in c])

class G:
    """grid"""
    def __init__(s,lo,hi,h):
        s.lo=np.array(lo,float); s.h=h
        ax=[np.arange(lo[i],hi[i],h,dtype=np.float32) for i in range(3)]
        s.x,s.y,s.z=np.meshgrid(*ax,indexing='ij')
def ell(g,c,r):
    x=(g.x-c[0])/r[0]; y=(g.y-c[1])/r[1]; z=(g.z-c[2])/r[2]
    k0=np.sqrt(x*x+y*y+z*z); k1=np.sqrt((x/r[0])**2+(y/r[1])**2+(z/r[2])**2)+1e-6
    return k0*(k0-1)/k1
def sph(g,c,r): return np.sqrt((g.x-c[0])**2+(g.y-c[1])**2+(g.z-c[2])**2)-r
def cap(g,a,b,r1,r2=None):
    r2=r1 if r2 is None else r2
    a=np.array(a,float); d=np.array(b,float)-a
    t=np.clip(((g.x-a[0])*d[0]+(g.y-a[1])*d[1]+(g.z-a[2])*d[2])/max(1e-6,d@d),0,1)
    return np.sqrt((g.x-a[0]-t*d[0])**2+(g.y-a[1]-t*d[1])**2+(g.z-a[2]-t*d[2])**2)-(r1+(r2-r1)*t)
def chain(g,pts,rs,k=.04):
    o=None
    for i in range(len(pts)-1):
        c=cap(g,pts[i],pts[i+1],rs[i],rs[i+1]); o=c if o is None else su(o,c,k)
    return o
def su(a,b,k):
    h=np.maximum(k-np.abs(a-b),0)/k
    return np.minimum(a,b)-h*h*k*.25
def ss(a,b,k): return -su(-a,b,k)       # a minus b
def si(a,b,k): return -su(-a,-b,k)
def bez(p,n=9):
    p=np.array(p,float); out=[]
    for t in np.linspace(0,1,n):
        q=p.copy()
        while len(q)>1: q=q[:-1]*(1-t)+q[1:]*t
        out.append(tuple(q[0]))
    return out
def loc(g,f,k,c,rad,prim):
    """smooth-union a small shape, touching only its own box of the grid"""
    a=np.floor((np.array(c)-rad-k-g.lo)/g.h).astype(int); b=np.ceil((np.array(c)+rad+k-g.lo)/g.h).astype(int)+1
    a=np.maximum(a,0); b=np.minimum(np.maximum(b,a+1),f.shape); w=tuple(slice(i,j) for i,j in zip(a,b))
    if (b<=a).any(): return
    q=G.__new__(G); q.x,q.y,q.z=g.x[w],g.y[w],g.z[w]; f[w]=su(f[w],prim(q),k)
def step(a,b,x):
    t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)

def material(name,rough,sss=0,sheen=0,metal=0,coat=0,trans=0):
    m=bpy.data.materials.new(name); m.use_nodes=True
    n=m.node_tree.nodes; b=n['Principled BSDF']
    a=n.new('ShaderNodeVertexColor'); a.layer_name='col'
    m.node_tree.links.new(a.outputs['Color'],b.inputs['Base Color'])
    b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal
    if sss:
        b.inputs['Subsurface Weight'].default_value=sss; b.inputs['Subsurface Radius'].default_value=(.12,.045,.025); b.inputs['Subsurface Scale'].default_value=1
    b.inputs['Sheen Weight'].default_value=sheen; b.inputs['Coat Weight'].default_value=coat; b.inputs['Coat Roughness'].default_value=.05
    if trans: b.inputs['Transmission Weight'].default_value=trans
    return m
def mesh(g,f,col,mat):
    """col: colour or function(verts)->Nx3"""
    if f.min()>=0: return None
    v,t,_,_=marching_cubes(np.pad(f,1,constant_values=1.),0.0)
    v=(v-1)*g.h+g.lo
    return obj(v,t[:,::-1],col,mat)
def obj(v,t,col,mat):
    me=bpy.data.meshes.new('m'); me.from_pydata(v.tolist() if not isinstance(v,list) else v,[],t.tolist() if not isinstance(t,list) else t)
    c=col(np.asarray(v)) if callable(col) else np.tile(np.asarray(col),(len(v),1))
    rgba=np.ones((len(v),4),np.float32); rgba[:,:3]=np.clip(c,0,1)
    a=me.color_attributes.new('col','FLOAT_COLOR','POINT'); a.data.foreach_set('color',rgba.ravel())
    me.polygons.foreach_set('use_smooth',[True]*len(me.polygons))
    o=bpy.data.objects.new('o',me); bpy.context.scene.collection.objects.link(o); me.materials.append(mat)
    m=o.modifiers.new('s','SMOOTH'); m.factor=.5; m.iterations=3
    return o

EX,EY,EZ=.315,-.575,.05
def person(p):
    rnd=random.Random(zlib.crc32(p['name'].encode()))
    fem=p.get('f',0); age=p.get('age',0); jw=p.get('jaw',.92 if fem else 1.04); fat=p.get('fat',0.); nose=p.get('nose',.9 if fem else 1.1)
    skin=hx(p.get('skin','e8b48f')); hc=hx(p.get('hair','3a2418')); smile=p.get('smile',.6); kid=p.get('kid',0)
    M={'skin':material('skin',.5,.12),'hair':material('hair',.5,0,.1),'cloth':material('cloth',.85,0,.35),'hard':material('hard',.3,coat=.4),
       'eye':material('eye',.12,coat=1),'dark':material('dark',.55),'metal':material('metal',.25,metal=1)}
    h=.0165
    g=G((-1.02,-1.2,-1.80),(1.02,1.12,1.3),h)
    # ---- head
    cr=ell(g,(0,.12,.27),(.80,.90,.82))
    face=ell(g,(0,-.16,-.30),((.63+.12*fat)*jw,.63,.64+.02*fat))
    H=su(cr,face,.42)
    H=su(H,sph(g,(0,-.50,-.78+.05*kid),.15*(1.1 if not fem else .85)),.28)
    if not fem and not kid: 
        for s in (-1,1): H=su(H,sph(g,(s*.42*jw,-.12,-.58),.16),.25)
    for s in (-1,1):
        H=su(H,sph(g,(s*(.35+.03*fat),-.47,-.22),.23+.03*fat),.30)
        H=su(H,cap(g,(s*.12,-.74,.27),(s*.42,-.62,.29),.07 if fem else .095),.16)
        H=ss(H,sph(g,(s*EX,-.93,EZ+.01),.20),.18)
        # ear
        ear=ell(g,(s*.84,.10,.0),(.085,.17,.25)); ear=ss(ear,ell(g,(s*.91,.04,.03),(.07,.10,.16)),.05)
        H=su(H,ear,.06)
    if fat: H=su(H,ell(g,(0,-.25,-.80),(.42,.36,.2+.05*fat)),.25)
    # nose
    N=su(cap(g,(0,-.76,.14),(0,-.93,-.17),.055,.095*nose),sph(g,(0,-.955,-.185),.105*nose),.08)
    for s in (-1,1): N=su(N,sph(g,(s*.095*nose,-.87,-.215),.068*nose),.07)
    H=su(H,N,.13)
    for s in (-1,1): H=ss(H,sph(g,(s*.055*nose,-.92,-.285),.028*nose),.03)
    # mouth: corners rise with the smile
    mz=-.50; w=.215+.06*smile; my=-.775-.01*fat
    up=bez([(-w,my+.13,mz+.16*smile-.03),(-w*.45,my-.05,mz-.045*smile),(w*.45,my-.05,mz-.045*smile),(w,my+.13,mz+.16*smile-.03)],9)
    lw=p.get('lips',1.15 if fem else .85)
    Lu=chain(g,[(x,y+.0,z+.030*lw) for x,y,z in up],[.012]+[.030*lw]*7+[.012])
    op=.15*smile if (p.get('teeth') or smile>.72) else 0.
    dn=[(x*.88,y+.01,z-op*(1-(x/w)**2)) for x,y,z in up]
    Ld=chain(g,[(x*.95,y+.005,z-.030*lw) for x,y,z in dn],[.012]+[.040*lw]*7+[.012])
    H=su(H,su(Lu,Ld,.02),.05)
    if op:
        cut=chain(g,[((a[0]+b[0])/2,a[1]-.03,(a[2]+b[2])/2) for a,b in zip(up,dn)],[max(.008,(a[2]-b[2])/2+.004) for a,b in zip(up,dn)],.01)
        cut=np.minimum(cut,chain(g,[(x,y+.10,z) for x,y,z in [((a[0]+b[0])/2,a[1],(a[2]+b[2])/2) for a,b in zip(up,dn)]],[max(.008,(a[2]-b[2])/2+.004) for a,b in zip(up,dn)],.01))
        H=ss(H,cut,.012); teeth=True
    else:
        cut=chain(g,[(x*1.02,y-.045,z) for x,y,z in up],[.010]*9); H=ss(H,cut,.03); teeth=False
    # smile folds
    if age:
        for s in (-1,1):
            f=chain(g,bez([(s*.17,-.86,-.24),(s*.36,-.80,-.33),(s*.39,-.68,-.52)],6),[.012]*6)
            H=ss(H,f,.035+.02*age)
    if age:
        for i in range(3): H=ss(H,chain(g,bez([(-.3,-.70,.52+i*.09),(0,-.84,.55+i*.09),(.3,-.70,.52+i*.09)],5),[.004]*5),.035*age)
    # lids and opening
    op=p.get('eyes',1.12 if fem else 1.); 
    for s in (-1,1):
        H=su(H,sph(g,(s*EX,EY,EZ),.262),.06)
        H=ss(H,ell(g,(s*EX,EY-.24,EZ+.004),(.205,.36,.136*op)),.012)
    H=su(H,cap(g,(0,.16,-.55),(0,.24,-1.9),.29 if fem else .37),.12)
    # ---- skin colours
    lips=hx(p['lip']) if 'lip' in p else skin*np.array([.80,.52,.50])
    stub=p.get('stubble',0.)
    def skc(v):
        x,y,z=v.T; c=np.tile(skin,(len(v),1)); ax=np.abs(x)
        b=np.exp(-(((ax-.44)/.20)**2+((z+.20)/.16)**2))*(y<-.2)*(.55 if fem else .38)
        b=np.maximum(b,np.exp(-((x/.13)**2+((z+.19)/.11)**2))*(y<-.8)*.35); b=np.maximum(b,(ax>.80)*.4)
        c=c*(1-b[:,None]*np.array([.06,.38,.40]))
        if stub:
            t=step(-.28,-.42,z-.35*np.maximum(0,ax-.35))*step(.15,-.1,y)*step(-1.02,-.86,z)*stub
            t*=1-step(.09,.05,np.abs(z-mz-.02))*step(.30,.2,ax)
            c=c*(1-t[:,None])+(hc*.6+skin*.25)*t[:,None]
        # lips by distance to the lip line
        d=np.full(len(v),9.)
        for P,i in [(np.array(q),i) for q in (up,dn) for i in range(8)]:
            a=P[i];e=P[i+1]-a; q=np.clip(((v-a)@e)/(e@e),0,1); dd=v-a-q[:,None]*e; dd[:,2]=np.where(dd[:,2]<0,dd[:,2]*.78,dd[:,2]*1.05); d=np.minimum(d,np.linalg.norm(dd*np.array([1,.45,1]),axis=1))
        tp=np.sqrt(np.clip(1-(x/(w*1.06))**2,0,1)); m=step(.066,.050,d/(lw*np.maximum(tp,.05)))*(y<-.55)*(.9 if fem else .55)
        c=c*(1-m[:,None])+lips*m[:,None]
        if p.get('shadow'):
            m=np.exp(-(((ax-EX)/.17)**2+((z-EZ-.13)/.07)**2))*(y<-.4)*.6; c=c*(1-m[:,None])+hx(p['shadow'])*m[:,None]
        if p.get('freckles'):
            r2=np.random.RandomState(4)
            for _ in range(46):
                fx,fz=r2.normal(0,.27),r2.normal(-.12,.07); m=np.exp(-((x-fx)**2+(z-fz)**2)/.00022)*(y<-.5)*.45; c=c*(1-m[:,None])+skin*np.array([.55,.35,.25])*m[:,None]
        return c
    mesh(g,H,skc,M['skin'])
    if teeth:
        T=ell(g,(0,-.60,mz-.05),(.27,.155,.17)); tl=lambda v:mz-.045*smile*.75+.115*smile*(v[:,0]/w)**2-op*.52; mesh(g,T,lambda v:np.where((v[:,2]>tl(v))[:,None],np.array([.85,.83,.78]),np.array([.22,.03,.035])),M['eye'])
    # ---- eyes
    iris=hx(p.get('eye','5b3a22')); look=p.get('look',(0.,0.))
    n1,n2=96,64
    for s in (-1,1):
        vs=[];fs=[]
        D=np.array([look[0]-s*.02,-1,look[1]]);D/=np.linalg.norm(D); U=np.array([0,0,1.])-D[2]*D;U/=np.linalg.norm(U);R=np.cross(D,U)
        cols=[]
        for j in range(n2+1):
            t=math.pi*(j/n2)**1.5
            rr=.238
            for i in range(n1):
                a=2*math.pi*i/n1
                vs.append(tuple(np.array([s*EX,EY,EZ])+rr*(math.cos(t)*D+math.sin(t)*(math.cos(a)*R+math.sin(a)*U))))
                if t<.20: c=np.array([.004]*3)
                elif t<.50:
                    q=(t-.20)/.30; c=iris*(.55+.9*q)*(1+.35*math.sin(a*23)*.5); c=c*(1.35 if math.sin(a)<0 else .8)
                    if q>.82: c=iris*.18
                else: c=np.array([.80,.79,.77])*(1-.12*min(1,(t-.5)))
                cols.append(c)
        for j in range(n2):
            for i in range(n1): k=(i+1)%n1; fs.append((j*n1+i,(j+1)*n1+i,(j+1)*n1+k,j*n1+k))
        cols=np.array(cols); obj(vs,fs,lambda v:cols,M['eye'])
        # brow and lash
        bt=p.get('brow',.026 if fem else .043); ti=p.get('tilt',0.)
        br=bez([(s*.13,-.835,.335-ti*.09),(s*.30,-.87,.445),(s*.55,-.63,.335+ti*.03)],7)
        gg=G((min(s*.05,s*.6),-1.05,.0),(max(s*.05,s*.6),-.45,.55),.011)
        B=chain(gg,br,[bt*.8,bt*1.1,bt*1.15,bt*1.05,bt*.9,bt*.65,bt*.25],.03); B+= .003*np.sin(60*gg.x*s+90*gg.z)
        mesh(gg,B,hx(p['browc']) if 'browc' in p else hc*.75,M['hair'])
        lash=[(s*EX+.208*math.cos(a),EY-.178-.070*math.sin(a),EZ+.004+.137*op*math.sin(a)) for a in np.linspace(.12,math.pi-.12,9)]
        r=.019 if fem else .011
        L=chain(gg,lash,[r*.5]+[r]*7+[r*.5])
        if fem: L=su(L,cap(gg,(s*(EX+.195),EY-.18,EZ+.035),(s*(EX+.265),EY-.12,EZ+.10),.014,.004),.02)
        mesh(gg,L,(.012,.008,.007),M['dark'])
    hair(p,rnd,M,hc,fem); beard(p,g,H,M,hc,mz,w); clothes(p,M,fem,fat); extras(p,M)

def hair(p,rnd,M,hc,fem):
    st=p.get('style','short')
    if st=='bald': return
    long=st in('long','bob','wavy','braid')
    g=G((-1.35,-1.25,-1.95 if long else -.75),(1.35,1.45,1.95),.019)
    pl=(g.z+.815*g.y+.0)/1.29      # hairline plane
    thick=p.get('thick',.10)
    base=ell(g,(0,.14,.30),(.80+thick,.90+thick,.84+thick))
    sh=si(base,-(pl-.02),.10)
    temple=np.maximum(np.maximum(-(np.abs(g.x)-.62),g.y+.30),g.z-.62)    # room around the forehead
    ang=np.arctan2(g.x,-(g.y-.1)); gro=0
    top=np.arctan2(g.x,g.z-.1)
    if st=='buzz':
        base=ell(g,(0,.14,.29),(.825,.925,.855)); f=si(base,-(pl-.05),.05); gro=.004*np.sin(90*g.x)*np.sin(90*g.z)*np.sin(80*g.y)
    elif st=='old':
        f=si(ell(g,(0,.16,.24),(.94,1.0,.80)),-(pl+.02),.08); f=si(f,g.z-.46,.14); gro=.012*np.sin(40*g.z+8*ang)
    elif st=='curly':
        f=si(ell(g,(0,.16,.36),(.92,1.0,.92)),-(pl-.02),.12)
        for i in range(420):
            a=rnd.uniform(0,6.283); u=rnd.uniform(-.35,1); q=math.sqrt(max(0,1-u*u)); R=rnd.uniform(.97,1.10); c=(.98*R*q*math.sin(a),.16-1.02*R*q*math.cos(a),.40+.96*R*u)
            if (c[2]+.815*c[1])/1.29<.10: continue
            rr=rnd.uniform(.085,.145); loc(g,f,.035,c,rr,lambda q:sph(q,c,rr))
        gro=.010*np.sin(38*g.x+20*g.z)*np.sin(34*g.y+18*g.z)
    elif st in('short','quiff','messy','side'):
        f=sh
        if st=='side':
            for i in range(9):
                t=i/8; f=su(f,chain(g,bez([(-.52+.05*i,-.70+.05*i,.72+.03*i),(-.1+.05*i,-1.0+.10*i,1.22),(.62,-.72+.13*i,.98),(.86,-.38+.12*i,.42)],7),[.07,.12,.13,.13,.12,.09,.03]),.07)
            gro=.013*np.sin(34*(g.y+.35*g.z)+3*g.x)
        elif st=='quiff':
            for i in range(9):
                x=-.46+.115*i; f=su(f,chain(g,bez([(x,-.64,.72),(x*1.0+.03,-1.14,.98),(x*.85+.10,-.80,1.42-1.0*x*x+rnd.uniform(-.05,.05)),(x*.7+.05,.15,1.16)],7),[.09,.13,.14,.14,.13,.12,.06]),.07)
            gro=.014*np.sin(38*g.x+4*g.z)
        elif st=='messy':
            for i in range(95):
                a=rnd.uniform(-3.14,3.14); u=rnd.uniform(.0,1); q=math.sqrt(1-u*u); c=np.array([.84*q*math.sin(a),.14-.94*q*math.cos(a),.38+.84*u])
                if (c[2]+.815*c[1])/1.29<.10: continue
                n=np.array([c[0],c[1]-.14,c[2]-.3]); n/=np.linalg.norm(n); d=n*.10+np.array([.16+rnd.uniform(-.12,.12),-.16 if c[1]<-.1 else .05,rnd.uniform(-.16,.04)])
                e=c+d*.6+n*.06; t2=c+d*1.35
                loc(g,f,.05,c+d*.6,.42,lambda q:chain(q,[c,e,t2],[.12,.085,.028]))
            gro=.010*np.sin(32*g.x+18*g.y+10*g.z)
        else:
            for i in range(8):
                x=-.52+.15*i; f=su(f,chain(g,bez([(x*.9,-.30,1.08),(x,-.78,1.05),(x*1.05+.10,-.86,.70+.05*(i%3))],5),[.13,.13,.13,.12,.06+.03*(i%2)]),.16)
            gro=.012*np.sin(36*g.x+7*g.y)
    elif st in('bun','pony','slick'):
        f=sh; gro=.013*np.sin(30*top)
        if st=='bun':
            b=sph(g,(0,.45,1.16),.31); b+=.022*np.sin(9*np.arctan2(g.x,g.y-.45)+14*g.z); f=su(f,b,.05)
        if st=='pony':
            f=su(f,chain(g,bez([(.0,.85,.95),(.65,1.35,1.25),(1.15,1.0,.5),(1.05,.75,-.6)],9),[.12,.17,.22,.24,.24,.22,.18,.12,.04]),.05)
    else:
        endz={'bob':-.62,'braid':-.35}.get(st,-1.55)
        f=si(base,-(pl-.02),.12)
        back=ell(g,(0,.42,(endz+.9)/2),(.90,.62,(1.1-endz)/2+.1)); f=su(f,back,.15)
        for s in (-1,1):
            for i in range(5):
                k=i/4.; ex=(.98-.10*k) if st!='bob' else .80-.05*k
                pts=[(.10+s*.05,-.60+.20*i,.98+.05*i),(s*.60,-.86+.22*i,1.06+.03*i),(s*(.93+.02*i),-.34+.2*i,.15),(s*ex,-.30+.2*i,endz*.5),(s*(.78 if st!='braid' else .7),-.42+.22*i,endz)]
                f=su(f,chain(g,bez(pts,10),[.09,.12,.14,.15,.16,.17,.17,.16,.13,.04]),.10)
        ph=0
        if st=='wavy': gro=.012*np.sin(9*g.z+2.5*ang)+.010*np.sin(34*ang+2.2*np.sin(4.5*g.z))
        else: gro=.009*np.sin(36*ang+1.2*np.sin(3*g.z))
        if st=='braid':
            pts=bez([(.62,-.25,-.3),(.78,-.45,-.7),(.60,-.62,-1.2),(.5,-.66,-1.9)],9)
            for i,c in enumerate(pts): f=su(f,ell(g,(c[0]+(.05 if i%2 else -.05),c[1],c[2]),(.17,.15,.14)),.03)
        if p.get('fringe'):
            for i in range(9):
                x=-.5+.125*i; f=su(f,chain(g,bez([(x*.5,-.45,1.15),(x*.95,-.95,1.0),(x*1.08,-.90,.44)],6),[.10,.11,.12,.11,.10,.05]),.05)
    if st not in('buzz',) :
        # keep eyes and cheeks free
        f=ss(f,ell(g,(0,-.95,-.32 if p.get('fringe') or st=='messy' else -.22),(.62,.55,.78)),.05)
    if p.get('hat'): f=si(f,g.z+.2*g.y-.50,.05)
    f=f+gro
    c2=hx(p['hair2']) if 'hair2' in p else hc*1.5+.01
    def col(v):
        x,y,z=v.T; t=np.clip(.5+.5*np.sin(26*np.arctan2(x,-(y-.1))+5*z),0,1)*.35+step(.6,1.3,z)*.25
        if 'hair2' in p: t=step(-.1,-1.1,z) if long else step(.8,1.35,z)
        return hc*(1-t[:,None])+c2*t[:,None]
    mesh(g,f,col,M['hair'])

def op_(p): return .15*p.get('smile',.6) if p.get('smile',.6)>.72 else 0.
def beard(p,g,H,M,hc,mz,w):
    b=p.get('beard'); 
    if not b: return
    ax=np.abs(g.x); t=.085 if b=='full' else .05
    # under a line from the ear over the cheek to the moustache
    line=-.33+1.5*np.maximum(0,ax-.52)
    reg=np.maximum(np.maximum(g.z-line,g.y+.02),-(g.z+1.10))
    if b=='goatee': reg=np.maximum(reg,ax-.30)
    f=si(H-t,reg,.07)
    if b=='full': f=su(f,ell(g,(0,-.52,-.90),(.36,.30,.24)),.15)
    f=ss(f,ell(g,(0,-.85,mz-.015),(w-.01,.35,.062+op_(p)*.5)),.05)
    mo=None
    for s in (-1,1):
        m=chain(g,bez([(s*.02,-.93,-.325),(s*.18,-.93,-.33),(s*(w+.09),-.70,mz+(.0 if b!='mous' else -.03))],6),[.05,.058,.058,.052,.045,.02]); mo=m if mo is None else su(mo,m,.02)
    f=mo if b=='mous' else su(f,mo,.05)
    f+=.006*np.sin(46*g.x+6*np.sin(5*g.z))
    bc=hx(p['beardc']) if 'beardc' in p else hc
    mesh(g,f,lambda v:bc*(1+.18*np.sin(46*v[:,0]+6*np.sin(5*v[:,2])))[:,None],M['hair'])

def clothes(p,M,fem,fat):
    k=p.get('wear','tee'); c1=hx(p.get('c1','3b82c4')); c2=hx(p.get('c2','e8e8e8'))
    g=G((-2.3,-1.25,-2.9),(2.3,1.35,-.72),.03)
    sw=(1.02 if fem else 1.28)+.15*fat
    T=su(cap(g,(-sw,.25,-1.85),(sw,.25,-1.85),.40+.05*fat),ell(g,(0,.10,-2.4),(sw+.10,.72+.1*fat,.95)),.3)
    T=su(T,cap(g,(-.35,.28,-1.45),(.35,.28,-1.45),.28),.35)
    neck=lambda r:cap(g,(0,.12,-.6),(0,.25,-1.9),r)
    nr=.36 if fem else .44
    vneck=np.maximum(np.abs(g.x)*1.25-(g.z+2.05)*.62,g.y-.1)
    fold=.012*np.sin(9*g.x+6*np.sin(3*g.z))*step(-1.6,-2.2,g.z)
    T=T+fold; bright=lambda c:(lambda v:c*(1+.0*v[:,:1]))
    ring=lambda z,r,t,ty=.0:np.sqrt((np.sqrt((g.x)**2+((g.y-.16-ty*(g.z-z))*1.0)**2)-r)**2+(g.z-z-.28*(g.y-.16))**2)-t
    if k in('tee','sweater','scrubs'):
        z0=-1.33
        B=ss(T,neck(nr+.05),.04)
        if k=='scrubs': B=ss(B,vneck,.04)
        else: B=su(B,ring(z0,nr+.09,.05 if k=='tee' else .085),.02)
        if k=='sweater': B+=.010*np.sin(48*g.x)
        pat=p.get('stripe')
        mesh(g,B,(lambda v:np.where((np.sin(16*v[:,2])>0)[:,None],c1,c2)) if pat else c1,M['cloth'])
        if k=='scrubs': mesh(g,su(si(T-.0,neck(nr+.12),.03),neck(.0),.01)*1+.0,c1*.6,M['cloth']) if 0 else None
    elif k=='turtle':
        B=su(T,neck(nr+.07)+np.maximum(0,g.z+1.02)*3,.12)+.008*np.sin(40*np.arctan2(g.x,g.y)); mesh(g,B,c1,M['cloth'])
    elif k=='hoodie':
        B=ss(T,neck(nr+.06),.05)
        hood=np.sqrt((np.sqrt(g.x**2+((g.y-.38)*.95)**2)-.66)**2+((g.z+1.36-.34*(g.y-.2))*.85)**2)-.21
        hood=ss(hood,np.maximum(np.abs(g.x)*1.1-(g.z+1.75)*.6,g.y+.05),.08)
        mesh(g,su(B,hood,.05),c1,M['cloth'])
        for s in (-1,1): mesh(g,chain(g,bez([(s*.24,-.44,-1.55),(s*.27,-.72,-1.8),(s*.23,-.78,-2.25)],5),[.032]*5),c2,M['cloth'])
    elif k in('shirt','plaid','jacket','suit','coat'):
        inner=c2
        if k in('jacket','suit','coat'):
            mesh(g,ss(T+.05,neck(nr+.05),.04),c2,M['cloth'])
            mesh(g,ring(-1.33,nr+.08,.05),c2,M['cloth'])
            o=np.maximum(np.abs(g.x)*1.0-(g.z+2.75)*.36,g.y-.0); B=ss(T-.03,o,.03); B=ss(B,neck(nr+.16),.05)
        else:
            mesh(g,ss(T+.05,neck(nr+.05),.04),c2,M['cloth']); mesh(g,ring(-1.36,nr+.06,.045),c2,M['cloth'])
            o=np.maximum(np.abs(g.x)*1.1-(g.z+1.95)*.55,g.y-.05); B=ss(T,neck(nr+.03),.04); B=ss(B,o,.03)
        def pc(v):
            if k!='plaid': return np.tile(c1,(len(v),1))
            a=(np.sin(11*v[:,0])>.25).astype(float); b=(np.sin(11*v[:,2])>.25).astype(float); return c1*(1-.42*(a+b))[:,None]
        # collar: two leaves
        for s in (-1,1):
            c=chain(g,bez([(s*.05,.72,-1.10),(s*.66,.40,-1.13),(s*.52,-.30,-1.38),(s*.16,-.62,-1.78)],8),[.09,.10,.11,.12,.13,.13,.11,.05]); B=su(B,ss(c,neck(nr+.03),.03),.025)
        mesh(g,B,pc,M['cloth'])
        if k in('shirt','plaid'):
            for z in (-2.05,-2.35): mesh(g,sph(g,(0,-.72,z),.05),c2,M['hard'])
        if k=='suit' and p.get('tie'):
            mesh(g,su(ell(g,(0,-.52,-1.62),(.11,.09,.10)),chain(g,[(0,-.56,-1.7),(0,-.74,-2.7)],[.08,.17]),.02),hx(p['tie']),M['cloth'])
    if p.get('apron') or p.get('strap'):
        c=hx(p.get('apron') or p['strap'])
        for s in ((-1,1) if p.get('apron') else (1,)):
            a=T-.05; b=np.abs(g.x-s*(.42+.16*(g.z+1.6)) if p.get('apron') else g.x*.75+(g.z+2.1)*.6)-.085; mesh(g,si(a,b,.02),c,M['cloth'])

def torus(c,R,r,ax,mat,col,sx=1,sz=1):
    bpy.ops.mesh.primitive_torus_add(major_radius=R,minor_radius=r,major_segments=72,minor_segments=14,location=c,rotation=ax)
    o=bpy.context.object; o.scale=(sx,sz,1); fin(o,mat,col); return o
def fin(o,mat,col):
    me=o.data; a=me.color_attributes.new('col','FLOAT_COLOR','POINT')
    a.data.foreach_set('color',np.tile(np.append(col,1),(len(me.vertices),1)).astype(np.float32).ravel()); me.materials.append(mat)
    me.polygons.foreach_set('use_smooth',[True]*len(me.polygons))
def extras(p,M):
    gl=p.get('glasses')
    if gl:
        col=hx(gl.get('c','15171a')); sq=gl.get('sq',.85); R=gl.get('r',.235)*1.13; t=gl.get('t',.019); y=-.95
        for s in (-1,1):
            torus((s*EX,y+.0,EZ-.01),R,t,(math.pi/2,0,s*.12),M['hard'],col,1.0,sq)
            if gl.get('dark'):
                bpy.ops.mesh.primitive_uv_sphere_add(radius=1,location=(s*EX,y+.01,EZ-.01),rotation=(0,0,s*.12),segments=48,ring_count=24); o=bpy.context.object; o.scale=(R,.03,R*sq); fin(o,M['eye'],np.array([.006,.007,.009]))
            g=G((min(s*.45,s*1.0),-1.05,-.1),(max(s*.45,s*1.0),.3,.25),.014)
            mesh(g,chain(g,[(s*(EX+R*.97),y+.05,EZ+.04),(s*.80,-.55,EZ+.05),(s*.90,.12,EZ+.06)],[t*1.1]*3),col,M['hard'])
        g=G((-.15,-1.15,-.1),(.15,-.8,.25),.012); mesh(g,chain(g,bez([(-.09,-.93,EZ+.02),(0,-1.0,EZ+.07),(.09,-.93,EZ+.02)],5),[t]*5),col,M['hard'])
    hp=p.get('phones')
    if hp:
        c=hx(hp); g=G((-1.4,-.6,-.6),(1.4,.75,1.75),.022)
        band=np.maximum(np.abs(np.sqrt(((g.x)/1.0)**2+((g.z-.28)/1.12)**2)-1.12)*1-.045,np.abs(g.y-.08)-.13); band=np.maximum(band,-(g.z-.1)); mesh(g,band-.02,np.array([.02,.022,.026]),M['hard'])
        for s in (-1,1):
            mesh(g,ell(g,(s*1.02,.06,-.02),(.15,.30,.36)),np.array([.02,.022,.026]),M['cloth']); mesh(g,ell(g,(s*1.13,.06,-.02),(.11,.23,.28)),c,M['hard'])
        if p.get('mic'):
            gg=G((.4,-1.3,-.9),(1.3,.1,.1),.018); mesh(gg,chain(gg,bez([(1.08,-.1,-.2),(1.02,-.8,-.55),(.45,-1.1,-.55)],8),[.018]*8),np.array([.02,.022,.026]),M['hard']); mesh(gg,ell(gg,(.45,-1.1,-.55),(.09,.06,.06)),np.array([.02]*3),M['cloth'])
    hat=p.get('hat')
    if hat:
        c=hx(p.get('hatc','c43b32')); g=G((-1.3,-2.0,-.1),(1.3,1.4,1.8),.021)
        if hat=='beanie':
            f=np.maximum(ell(g,(0,.17,.36),(.98,1.09,1.10)),-(g.z+.30*g.y-.50)); f+=.014*np.sin(44*np.arctan2(g.x,g.y-.15))
            rim=np.abs(ell(g,(0,.17,.34),(1.0,1.10,1.12)))-.055; rim=np.maximum(rim,np.abs(g.z+.30*g.y-.60)-.15)+.016*np.sin(44*np.arctan2(g.x,g.y-.15)); mesh(g,su(f,rim-.02,.02),c,M['cloth'])
        else:
            back=hat=='capback'; s=-1 if not back else 1
            f=np.maximum(ell(g,(0,.15,.40),(.95,1.05,.95)),-(g.z+.18*g.y-.52)); r=np.abs(np.sin(3*np.arctan2(g.x,g.y-.15))); f+=.010*step(.06,.0,r); f=su(f,sph(g,(0,.15,1.36),.05),.01)
            cz=.50-.0*g.y
            v=np.maximum(np.sqrt((g.x/.80)**2+((g.y-.15-s*1.00)/.72)**2)-1,np.abs(g.z-(.56 if not back else .25)+.22*g.x**2+(.13 if not back else .1)*(-s*0+(-s)*(g.y*-1-1)*-1)*0+.10*(np.abs(g.y)-1))-.03)
            v=np.maximum(v,-(s*(g.y-.15)-.55)); mesh(g,su(f,v,.04),(lambda q:np.where(((q[:,1]*s)>1.02)[:,None],hx(p.get('hat2','202326')),c)),M['cloth'])
    er=p.get('ears')
    if er:
        for s in (-1,1):
            g=G((min(s*.6,s*1.2),-.4,-.6),(max(s*.6,s*1.2),.3,.0),.012); mesh(g,sph(g,(s*.90,-.0,-.29),.05),hx(er),M['metal'])

def scene(px):
    bpy.ops.wm.read_factory_settings(use_empty=True); s=bpy.context.scene
    s.render.engine='CYCLES'; s.cycles.samples=40; s.cycles.use_denoising=True; s.cycles.max_bounces=5; s.render.film_transparent=True
    s.render.resolution_x=s.render.resolution_y=px; s.render.image_settings.color_mode='RGBA'; s.view_settings.view_transform='Standard'; s.view_settings.exposure=.05
    w=bpy.data.worlds.new('w'); s.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.60,.60,.63,1); w.node_tree.nodes['Background'].inputs[1].default_value=.42
    def area(loc,size,e,c):
        l=bpy.data.lights.new('l','AREA'); l.size=size; l.energy=e; l.color=c; o=bpy.data.objects.new('l',l); o.location=loc; s.collection.objects.link(o)
        from mathutils import Vector; o.rotation_euler=(Vector((0,0,-.1))-Vector(loc)).to_track_quat('-Z','Y').to_euler()
    area((-4,-6,4.5),3,430,(1,.93,.84)); area((5,-5,.5),4,110,(.85,.92,1)); area((3.5,4.5,3.5),2.5,480,(.92,1,.88)); area((-4,4,2.5),2,300,(.8,.9,1))
    cam=bpy.data.cameras.new('c'); cam.lens=85; o=bpy.data.objects.new('c',cam); s.collection.objects.link(o); s.camera=o
    from mathutils import Vector
    o.location=(-1.6,-10.2,.55); o.rotation_euler=(Vector((0,0,-.10))-Vector(o.location)).to_track_quat('-Z','Y').to_euler(); cam.sensor_width=36*.80

if __name__=='__main__':
    from cast import CAST
    out=sys.argv[1]; px=int(sys.argv[2]) if len(sys.argv)>2 else 384; only=sys.argv[3:]
    for p in CAST:
        if only and p['name'] not in only: continue
        scene(px); person(p); bpy.context.scene.render.filepath=os.path.join(out,p['name']+'.png'); bpy.ops.render.render(write_still=True); print('done',p['name'],flush=True)
