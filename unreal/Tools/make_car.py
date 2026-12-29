"""Original external hatchback shell; dimensions in centimeters, no brand or copied assets."""
import math, pathlib,struct
import numpy as np
from collections import defaultdict
from shapely import constrained_delaunay_triangles
from shapely.geometry import Polygon
def write(path,kind="hatchback"):
    sections=defaultdict(list)
    # longitudinal sections (x, half-width, lower body z, shoulder z, roof half-width, roof z)
    rings=[(-211,68,-26,13,51,32),(-200,79,-34,24,63,38),(-166,90,-34,32,68,67),(-108,92,-34,34,72,88),(-50,92,-34,35,74,92),(40,91,-34,35,70,88),(94,90,-34,33,57,65),(143,89,-34,27,42,37),(193,79,-33,17,40,27),(211,69,-23,15,37,29)]
    # Distinct external silhouettes and wheelbase/roof proportions.
    if kind=='sedan':rings=[(x,w,b,s,rw,h-(11 if x<-108 else 2)) for x,w,b,s,rw,h in rings]
    elif kind=='suv':rings=[(x,w,b+5,s+12,rw,h+24) for x,w,b,s,rw,h in rings]
    elif kind=='van':rings=[(x,w,b,s+12,rw,max(h,105) if x<80 else h+20) for x,w,b,s,rw,h in rings]
    # cross-section rounded silhouette from bottom center around both sides, cabin shoulder and roof.
    def ring(r):
        x,w,b,s,rw,h=r
        h=max(h,s+12) # no folded cabin/shoulder at bonnet or boot
        # Wheel opening goes through the lower shell, not a painted arch over solid body.
        d=min(abs(x-135),abs(x+135))
        arch=-27+math.sqrt(max(0,39**2-d**2)) if d<39 else b
        b=max(b,arch);s=max(s,b+9)
        low=b+.30*(s-b);upper=b+.78*(s-b)
        return [(x,-w*.76,b),(x,-w*.97,low),(x,-w,upper),(x,-w*.93,s),(x,-rw,h-8),(x,-rw*.72,h),(x,0,h+2),(x,rw*.72,h),(x,rw,h-8),(x,w*.93,s),(x,w,upper),(x,w*.97,low),(x,w*.76,b),(x,0,b-2)]
    def tri(m,a,b,c):sections[m].extend([a,b,c])
    def quad(m,a,b,c,d):tri(m,a,b,c);tri(m,a,c,d)
    # Local monotonic Hermite interpolation, dense rings at 4cm and around wheel arches.
    a=np.asarray(rings,float);xs=a[:,0]
    slopes=np.diff(a[:,1:],axis=0)/np.diff(xs)[:,None]
    tangent=np.zeros_like(a[:,1:]);tangent[0]=slopes[0];tangent[-1]=slopes[-1]
    for i in range(1,len(a)-1):
        for j in range(a.shape[1]-1):
            u,v=slopes[i-1,j],slopes[i,j]
            tangent[i,j]=2*u*v/(u+v) if u*v>0 else 0
    xx=sorted(set(np.linspace(-211,211,107).tolist()+xs.tolist()+[c+d for c in (-135,135) for d in (-39,-38,-36,-32,-25,-15,0,15,25,32,36,38,39)]))
    dense=[]
    for x in xx:
        i=max(0,min(len(xs)-2,int(np.searchsorted(xs,x)-1)));h=xs[i+1]-xs[i];t=(x-xs[i])/h
        q=(2*t**3-3*t*t+1)*a[i,1:]+(t**3-2*t*t+t)*h*tangent[i]+(-2*t**3+3*t*t)*a[i+1,1:]+(t**3-t*t)*h*tangent[i+1]
        dense.append((x,*q))
    mesh=[ring(r) for r in dense]
    for i,(a,b) in enumerate(zip(mesh,mesh[1:])):
        for j in range(len(a)):
            k=(j+1)%len(a);mat=5
            x=(a[0][0]+b[0][0])/2
            if (j in (3,4,7,8) and -166<x<94 and not any(abs(x-p)<4 for p in (-115,-15,65))) or ((-200<x<-166 or 94<x<143) and 3<=j<=8):mat=8
            if j in (0,11,12,13):mat=6
            # ADW uses Unreal clockwise front faces; ring strips must face outwards.
            quad(mat,a[k],b[k],b[j],a[j])
    for ring_,front in [(mesh[0],False),(mesh[-1],True)]:
        cap=Polygon([(y,z) for _,y,z in ring_])
        if not cap.is_valid:raise ValueError(f'Invalid {kind} end cap')
        for face in constrained_delaunay_triangles(cap).geoms:
            points=list(face.exterior.coords)[:3]
            # CCW yz produces -X using Unreal's reversed cross product.
            if face.exterior.is_ccw==front:points.reverse()
            tri(5,*[(ring_[0][0],y,z) for y,z in points])
    # Individual lamps, front grille, mirrors, roof pillars, rear lamps, rocker trim.
    def panel(mat,x,y,w,z,h,front=True):
        dx=1 if front else -1
        points=[(x,y-w/2,z),(x,y+w/2,z),(x+dx,y+w/2,z+h),(x+dx,y-w/2,z+h)]
        quad(mat,*(points[::-1] if front else points))
    panel(6,212,0,65,-13,15);panel(16,212,-45,29,1,12);panel(16,212,45,29,1,12)
    panel(18,213,0,30,-21,6)
    panel(15,-212,-45,28,4,12,False);panel(15,-212,45,28,4,12,False)
    panel(18,-213,0,30,-11,7,False)
    for sign in (-1,1):
        for x in (-135,135):
            # wheel well trim: raised semicircle around each wheel (visual, not collision).
            for a,b in zip(np.linspace(0,math.pi,19)[:-1],np.linspace(0,math.pi,19)[1:]):
                q=lambda angle,r:(x+r*math.cos(angle),sign*91,-27+r*math.sin(angle))
                points=[q(a,39),q(b,39),q(b,44),q(a,44)]
                quad(6,*(points[::-1] if sign>0 else points))
        # Mirror housing as a rounded solid, door shut-lines and handles on the body.
        def block(mat,x0,x1,y0,y1,z0,z1):
            # For each face use the winding expected by UE (reversed cross product).
            p=[(x0,y0,z0),(x1,y0,z0),(x1,y1,z0),(x0,y1,z0),(x0,y0,z1),(x1,y0,z1),(x1,y1,z1),(x0,y1,z1)]
            for i,j,k,l in ((0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)):quad(mat,p[i],p[j],p[k],p[l])
        y0,y1=sorted((sign*83,sign*106))
        block(6,61,72,y0,y1,40,47)
        y0,y1=sorted((sign*97,sign*112))
        block(6,55,78,y0,y1,43,54)
        block(18,54,55,y0,y1,45,52)
        # Side shut lines follow body-profile points; no floating long rectangles.
        for x in (-99,-11,78):
            r=min(mesh,key=lambda r:abs(r[0][0]-x))
            j=1 if sign<0 else 11
            seq=[r[j],r[j+1 if sign<0 else j-1],r[j+2 if sign<0 else j-2]]
            for a,b in zip(seq,seq[1:]):
                pts=[(a[0]-.45,a[1]+sign*.55,a[2]),(a[0]+.45,a[1]+sign*.55,a[2]),(b[0]+.45,b[1]+sign*.55,b[2]),(b[0]-.45,b[1]+sign*.55,b[2])]
                quad(6,*(pts[::-1] if sign<0 else pts))
        for x in (-75,31):
            r=min(mesh,key=lambda r:abs(r[0][0]-x));y=abs(r[3][1])
            y0,y1=sorted((sign*y,sign*(y+2.3)))
            block(6,x-6,x+6,y0,y1,r[3][2]-5,r[3][2]-2)
    with path.open('wb') as f:
        f.write(struct.pack('<4sI',b'ADW1',len(sections)))
        for m,v in sorted(sections.items()):
            # Shared vertices per material yield smooth vertex normals in ReadMesh.
            vertices=[];indices=[];cache={}
            for k in range(0,len(v),3):
                tri=np.asarray(v[k:k+3])
                if np.linalg.norm(np.cross(tri[1]-tri[0],tri[2]-tri[0]))<1e-5:continue
                for p in tri:
                    key=tuple(round(float(x),4) for x in p)
                    if key not in cache:cache[key]=len(vertices);vertices.append(p)
                    indices.append(cache[key])
            f.write(struct.pack('<III',m,len(vertices),len(indices)));f.write(np.array(vertices,dtype='<f4').tobytes());f.write(np.array(indices,dtype='<u4').tobytes())
if __name__=='__main__':
    p=pathlib.Path('unreal/Content/WorldData/car.adw');p.parent.mkdir(parents=True,exist_ok=True);write(p)
    for variant in ('sedan','suv','van'):write(p.with_name(variant+'.adw'),variant)
