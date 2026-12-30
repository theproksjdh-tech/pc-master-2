"""Tool pictures for the buttons: the working end of every baked tool."""
import sys
from PIL import Image
d=sys.argv[1]+'/'
def cut(im,tip,box):
    w,h=im.size;x,y=tip[0]*w,tip[1]*h;s=box*w;c=im.crop((int(x-.10*s),int(y-.92*s),int(x+.90*s),int(y+.08*s)));return c.resize((128,128),Image.LANCZOS)
G={'iron':('t_iron',30,38,13,17,.62),'wire':None,'flux':('t_pen',30,38,13,17,.62),'wick':('t_braid',24,28,10,12,.62),'pump':('t_pump',26,32,11,14,.98),'air':('t_air',30,40,13,18,.75)}
for k,v in G.items():
    if v:
        n,w,h,cx,cy,b=v;cut(Image.open(d+n+'.webp').convert('RGBA'),(.5-cx/w,.5+cy/h),b).save(d+'i_%s.webp'%k,quality=92)
a,b=[Image.open(d+'t_arm_%s.webp'%c).convert('RGBA') for c in 'lr'];w,h=a.size;t=Image.new('RGBA',(int(w*1.2),h));t.alpha_composite(a,(0,0));t.alpha_composite(b,(int(w*.13),0));w2=t.width
cut(t,((.5-14/32)*w/w2,.5+17/38),.7).save(d+'i_tweezers.webp',quality=92)
i=Image.open(d+'t_iron.webp').convert('RGBA');q=Image.open(d+'t_wire.webp').convert('RGBA');u=Image.new('RGBA',(int(q.width+i.width*.5),i.height*1));
tx,ty=int(q.width*(.5+10/22)),int(q.height*(.5+8/18));u2=Image.new('RGBA',(q.width,q.height));u2.alpha_composite(q)
s=int(q.width*.5);u2.crop((tx-s,ty-int(s*.95),tx+int(s*.06),ty+int(s*.11))).resize((128,128),Image.LANCZOS).save(d+'i_wire.webp',quality=92)
