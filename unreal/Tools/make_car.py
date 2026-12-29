"""Original external hatchback shell; dimensions in centimeters, no brand or copied assets."""
import math, pathlib,struct
import numpy as np
from collections import defaultdict
def write(path,kind="hatchback"):
    sections=defaultdict(list)
    # longitudinal sections (x, half-width, lower body z, shoulder z, roof half-width, roof z)
    rings=[(-211,54,-26,5,45,22),(-200,79,-34,24,63,38),(-166,90,-34,32,68,67),(-108,92,-34,34,72,88),(-50,92,-34,35,74,92),(40,91,-34,35,70,88),(94,90,-34,33,57,65),(143,89,-34,27,42,37),(193,79,-33,17,40,27),(211,56,-23,8,35,17)]
    # Distinct external silhouettes and wheelbase/roof proportions.
    if kind=='sedan':rings=[(x,w,b,s,rw,h-(11 if x<-108 else 2)) for x,w,b,s,rw,h in rings]
    elif kind=='suv':rings=[(x,w,b+5,s+12,rw,h+24) for x,w,b,s,rw,h in rings]
    elif kind=='van':rings=[(x,w,b,s+12,rw,max(h,105) if x<80 else h+20) for x,w,b,s,rw,h in rings]
    # cross-section rounded silhouette from bottom center around both sides, cabin shoulder and roof.
    def ring(r):
        x,w,b,s,rw,h=r
        return [(x,-w*.76,b),(x,-w*.97,b+12),(x,-w,s-8),(x,-w*.93,s),(x,-rw,h-8),(x,-rw*.72,h),(x,0,h+2),(x,rw*.72,h),(x,rw,h-8),(x,w*.93,s),(x,w,s-8),(x,w*.97,b+12),(x,w*.76,b),(x,0,b-2)]
    def tri(m,a,b,c):sections[m].extend([a,b,c])
    def quad(m,a,b,c,d):tri(m,a,b,c);tri(m,a,c,d)
    mesh=[ring(r) for r in rings]
    for i,(a,b) in enumerate(zip(mesh,mesh[1:])):
        for j in range(len(a)):
            k=(j+1)%len(a);mat=5
            if (j in (3,4,7,8) and 2<=i<=5) or (i in (1,6) and 3<=j<=8):mat=8
            if j in (0,11,12,13):mat=6
            quad(mat,a[j],b[j],b[k],a[k])
    for ring_,flip in [(mesh[0],True),(mesh[-1],False)]:
        center=tuple(np.mean(ring_,axis=0))
        for j,a in enumerate(ring_):
            b=ring_[(j+1)%len(ring_)];tri(5,center,b,a) if flip else tri(5,center,a,b)
    # Individual lamps, front grille, mirrors, roof pillars, rear lamps, rocker trim.
    def panel(mat,x,y,w,z,h,front=True):
        dx=1 if front else -1
        quad(mat,(x,y-w/2,z),(x,y+w/2,z),(x+dx,y+w/2,z+h),(x+dx,y-w/2,z+h))
    panel(6,212,0,66,-15,21);panel(16,212,-57,32,4,12);panel(16,212,57,32,4,12)
    panel(15,-212,-58,30,4,12,False);panel(15,-212,58,30,4,12,False)
    for sign in (-1,1):
        for x in (-135,135):
            # wheel well trim: raised semicircle around each wheel (visual, not collision).
            for a,b in zip(np.linspace(0,math.pi,19)[:-1],np.linspace(0,math.pi,19)[1:]):
                q=lambda angle,r:(x+r*math.cos(angle),sign*92,-25+r*math.sin(angle))
                quad(6,q(a,39),q(b,39),q(b,44),q(a,44))
        # External mirror and sill strip.
        yy=sign*101
        quad(6,(45,yy,40),(70,yy,40),(70,yy,52),(45,yy,52))
        quad(6,(-95,sign*92,-15),(90,sign*92,-15),(90,sign*92,-8),(-95,sign*92,-8))
    with path.open('wb') as f:
        f.write(struct.pack('<4sI',b'ADW1',len(sections)))
        for m,v in sorted(sections.items()):
            f.write(struct.pack('<III',m,len(v),len(v)));f.write(np.array(v,dtype='<f4').tobytes());f.write(np.arange(len(v),dtype='<u4').tobytes())
if __name__=='__main__':
    p=pathlib.Path('unreal/Content/WorldData/car.adw');p.parent.mkdir(parents=True,exist_ok=True);write(p)
    for variant in ('sedan','suv','van'):write(p.with_name(variant+'.adw'),variant)
