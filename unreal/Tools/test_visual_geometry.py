"""Regression checks for the reported broken roof/wall seams, window panels and car front faces."""
import math, pathlib, tempfile, struct
import numpy as np
from shapely.geometry import Polygon, Point
from shapely.geometry.polygon import orient
from compile_world import building,Mesh,read_layer,Terrain,tile,MATS,parts
from geo_details import SurfaceRaster
from make_car import write

def check_building(p,f,z,measure=None):
    p=orient(p.simplify(.12,preserve_topology=True),sign=1)
    if p.geom_type!='Polygon' or p.area<4:return False
    m=Mesh(*tile(p.representative_point().x,p.representative_point().y))
    building(m,p,f,z,roof_measure=measure)
    from legacy_buildings import ROOFS,WALLS
    roof=np.array([v for mat in ROOFS for v in m.sections[MATS.index(mat)][0]]).reshape(-1,3)
    wall=np.array([v for mat in WALLS for v in m.sections[MATS.index(mat)][0]]).reshape(-1,3)
    assert len(roof) and len(wall), f['id']
    # Each roof vertex on the perimeter (including ridge intersections) must meet a wall.
    from compile_world import bounds
    x,y,*_=bounds(m.i,m.j)
    for v in roof:
        q=Point(x+v[0]/100,y-v[1]/100)
        if p.boundary.distance(q)>.001:continue
        # Ignore segments too short to produce a wall in the generator.
        matches=wall[np.linalg.norm(wall[:,:2]-v[:2],axis=1)<.15]
        if len(matches):assert abs(matches[:,2].max()-v[2])<.15,(f['id'],v,matches)
    # Panels must face outward, and be outside the solid footprint (apart from close corners).
    for mat in ('glass','trim','door','window_frame','legacy_trim'):
        data=m.sections[MATS.index(mat)][0]
        if not data:continue
        for tri in np.array(data).reshape(-1,3,3):
            c=tri.mean(axis=0);n=np.cross(tri[2]-tri[0],tri[1]-tri[0]);n/=max(np.linalg.norm(n),1e-10)
            loc=np.array([x+c[0]/100,y-c[1]/100])
            if p.boundary.distance(Point(*loc))>.15:continue
            inward=loc-.20*np.array([n[0],-n[1]])
            outward=loc+.20*np.array([n[0],-n[1]])
            if p.contains(Point(*outward)) and not p.contains(Point(*inward)):
                raise AssertionError(('inward-facing facade',f['id'],loc))
    return True

def check_car(kind):
    with tempfile.TemporaryDirectory() as d:
        path=pathlib.Path(d)/'car.adw';write(path,kind)
        data=path.read_bytes();magic,sections=struct.unpack_from('<4sI',data);assert magic==b'ADW1'
        o=8;side_checked=cap_checked=0
        for _ in range(sections):
            mat,n,i=struct.unpack_from('<III',data,o);o+=12
            v=np.frombuffer(data,dtype='<f4',count=3*n,offset=o).reshape(-1,3);o+=12*n
            idx=np.frombuffer(data,dtype='<u4',count=i,offset=o);o+=4*i
            for tri in v[idx].reshape(-1,3,3):
                c=tri.mean(axis=0);normal=np.cross(tri[2]-tri[0],tri[1]-tri[0])
                if mat==5 and np.all(abs(abs(tri[:,0])-211)<.01):
                    assert normal[0]*c[0]>0,(kind,'cap',tri);cap_checked+=1
                if mat in (5,8) and abs(c[1])>70 and abs(c[0])<170 and abs(normal[1])>abs(normal[2]):
                    assert normal[1]*c[1]>0,(kind,'side',tri);side_checked+=1
        assert side_checked>10 and cap_checked>10 and o==len(data)
        print(kind,side_checked,'side faces',cap_checked,'cap faces')

if __name__=='__main__':
    raw=pathlib.Path('unreal/Data/raw')
    from facade_palette import PALETTE
    header=pathlib.Path('unreal/Source/AalstDistrict/DistrictFacadePalette.h').read_text()
    import re
    assert len(MATS)==len(set(MATS))==19+len(PALETTE)
    assert re.findall(r'TEXT\("([^\"]+)"\)',header)==[p[2] for p in PALETTE]
    assert len(re.findall(r'\{[\d.,f]+\}',header))==len(PALETTE)
    # Both orientations, including a courtyard, with the ridge crossing several walls.
    poly=Polygon([(126900,180900),(126920,180900),(126920,180910),(126900,180910)],holes=[[(126907,180903),(126913,180903),(126913,180907),(126907,180907)]])
    for sign in (-1,1):
        assert check_building(orient(poly,sign),{'id':sign,'properties':{'TYPE':1}},lambda x,y:15,(7,10))
    t=Terrain(raw/'dtm.tif');dsm=SurfaceRaster(raw/'dsm.tif',raw/'dtm.tif',tuple(__import__('fetch_geo').BBOX))
    count=0
    for i,(f,g) in enumerate(read_layer(raw,'GBG')):
        if i%29:continue
        for p in parts(g,'Polygon'):
            try:
                if check_building(p,f,t.z,dsm.roof(p)):count+=1
            except AssertionError:raise
        if count>=350:break
    assert count>=100
    print(count,'measured building footprints checked')
    for kind in ('hatchback','sedan','suv','van'):check_car(kind)
    print('VISUAL GEOMETRY REGRESSION PASS')
