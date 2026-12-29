"""Draws 2D portraits from the layers: comic (ink lines), flat (poster), pixel."""
import sys,numpy as np
from PIL import Image,ImageFilter
from scipy import ndimage as N
def load(d,n):
    f=lambda k:np.asarray(Image.open(f'{d}/{n}_{k}.png').convert('RGBA')).astype(np.float32)/255
    c,no,i=f('col'),f('nor'),f('id'); return c[...,:3],no[...,:3]*2-1,i[...,:3],c[...,3]>.5
def shade(no,idm,a,sig):
    key=(idm*255).round().astype(int); k=key[...,0]*65536+key[...,1]*256+key[...,2]; k[~a]=-1
    out=np.zeros_like(no)
    for u in np.unique(k):
        if u<0: continue
        m=(k==u); ys,xs=np.where(m); p=int(sig*3); b=(slice(max(0,ys.min()-p),ys.max()+p),slice(max(0,xs.min()-p),xs.max()+p)); m=m[b]
        w=N.gaussian_filter(m.astype(np.float32),sig)+1e-4
        for j in range(3): out[b][...,j][m]=(N.gaussian_filter(no[b][...,j]*m,sig)/w)[m]
    out/=np.linalg.norm(out,axis=2,keepdims=True)+1e-6
    return out,k
def comic(d,n):
    c,no,idm,a=load(d,n); s,k=shade(no,idm,a,9); kind=idm[...,0]
    L=np.array([-.55,-.62,.56]); l=s@(L/np.linalg.norm(L)); hair=(abs(kind-.3)<.05); eye=abs(kind-.8)<.05
    raw=no@(L/np.linalg.norm(L))
    sh=np.where(eye,1,1/(1+np.exp(-(l-.18)*60)))[...,None]
    tint=np.array([.66,.56,.70]); o=c*(sh+(1-sh)*tint)
    hl=(1/(1+np.exp(-((N.gaussian_filter(raw,2))-.93)*90))*hair)[...,None]; o=o+(1-o)*hl*.30
    # ink: object borders, silhouettes, creases
    e=np.zeros(a.shape,bool)
    for ax in(0,1):
        e|=np.roll(k,1,ax)!=k
    sn=np.stack([N.gaussian_filter(no[...,j],2.2) for j in range(3)],-1); g=sum(N.sobel(sn[...,j],0)**2+N.sobel(sn[...,j],1)**2 for j in range(3))**.5
    cr=(g>np.where(hair,.85,.95))&a&~eye
    sil=a^N.binary_erosion(a); line=N.binary_dilation(e&(a|N.binary_dilation(a)),iterations=3)|N.binary_dilation(sil,iterations=5)
    ink=np.clip(N.gaussian_filter(line.astype(np.float32),1.1)*1.25+N.gaussian_filter(cr.astype(np.float32),1.2)*.75,0,1)[...,None]
    o=o*(1-ink)+np.array([.07,.05,.08])*ink; al=np.maximum(N.gaussian_filter(a.astype(np.float32),1),ink[...,0])
    return im(o,al)
def im(o,al): return Image.fromarray((np.clip(np.dstack([o,al]),0,1)*255).astype(np.uint8),'RGBA')
def flat(d,n):
    c,no,idm,a=load(d,n); s,k=shade(no,idm,a,20); kind=idm[...,0]; eye=abs(kind-.8)<.05
    m=c.copy()
    for u in np.unique(k):
        q=k==u
        if u>=0 and not eye[q].any() and abs(kind[q][0]-.1)>.05: m[q]=np.median(c[q],0)
    L=np.array([-.80,-.45,.40]); l=s@(L/np.linalg.norm(L)); sh=np.where(eye,1,1/(1+np.exp(-(l-.12)*45)))[...,None]
    g=m.mean(2,keepdims=True); m=g+(m-g)*.92; o=m*(sh+(1-sh)*np.array([.74,.70,.80]))
    rim=1/(1+np.exp(-((s@np.array([.93,.1,.35]))-.86)*50)); o=o+(1-o)*(rim*(~eye))[...,None]*.18
    e=np.zeros(a.shape,bool)
    return im(o,N.gaussian_filter(a.astype(np.float32),1))
def pixel(d,n,q=64):
    c,no,idm,a=load(d,n); s,k=shade(no,idm,a,9); L=np.array([-.55,-.62,.56]); l=s@(L/np.linalg.norm(L)); eye=abs(idm[...,0]-.8)<.05
    kind=idm[...,0]; b=np.where(eye,1.05,np.where(l>.74,1.10,np.where(l>.22,.96,.64)))[...,None]; o=np.clip(c*b,0,1)
    raw=no@(L/np.linalg.norm(L)); hl=((N.gaussian_filter(raw,4)>.93)&(abs(kind-.3)<.05))[...,None]; o=np.where(hl,o+(1-o)*.22,o)
    f=o.shape[0]//q; A=a[...,None].astype(np.float32); box=lambda z:z[:q*f,:q*f].reshape(q,f,q,f,-1).mean((1,3))
    # whites and pupils must survive the shrinking
    W=A*np.where(eye|(abs(kind-.9)<.05),2.2,1.)[...,None]
    x=box(o*W)/np.maximum(box(W),1e-4); al=box(A)[...,0]>.45
    x=.5+(x-.5)*1.06; x=np.clip(x*255,0,255).astype(np.uint8); x[~al]=x[al].mean(0)
    x=np.asarray(Image.fromarray(x).quantize(40,method=Image.MEDIANCUT,kmeans=6,dither=0).convert('RGB')).copy()
    out=N.binary_dilation(al)&~al; x[out]=(18,14,22)
    return Image.fromarray(np.dstack([x,((al|out)*255).astype(np.uint8)]),'RGBA')
if __name__=='__main__':
    import os
    d,out=sys.argv[1:3]; style={'comic':comic,'flat':flat,'pixel':pixel}[sys.argv[3]]
    for n in sys.argv[4:]:
        if os.path.exists(f'{d}/{n}_id.png'): style(d,n).save(f'{out}/{n}.png')
