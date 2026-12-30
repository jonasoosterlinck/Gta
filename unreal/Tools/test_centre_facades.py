"""Measured address matching and exterior-only ADW geometry checks."""
import pathlib
from compile_world import read_layer,parts,Mesh,Terrain,tile
from centre_facades import load_profiles,render_profiles
from geo_details import SurfaceRaster
from fetch_geo import BBOX
raw=pathlib.Path('unreal/Data/raw')
source=pathlib.Path('unreal/Data/Source')
build=list(read_layer(raw,'GBG'));road=list(read_layer(raw,'Wegsegment'))
profiles,audit=load_profiles(source,build,road)
terrain=Terrain(raw/'dtm.tif');dsm=SurfaceRaster(raw/'dsm.tif',raw/'dtm.tif',BBOX)
tested=[]
for f,g in build:
    if f['id'] not in profiles:continue
    for p in parts(g,'Polygon'):
        q=p.representative_point();m=Mesh(*tile(q.x,q.y));h=dsm.roof(p)
        top=max(terrain.z(*v) for v in p.exterior.coords)+(h[0] if h else 9.2)
        result=render_profiles(m,p,profiles[f['id']],terrain.z,top)
        for row in result:
            assert row['panels']>=15 and row['width_m']>=2.2
        tested.extend(result)
assert len(tested)>=16,(len(tested),audit)
assert len({r['address'] for r in tested})==len(tested)
print('CENTRE FACADE PASS:',len(tested),'individual reference-based frontages;',sum(r['panels'] for r in tested),'panels')
for row in tested:print(row['address'],row['width_m'],row['facade_height_m'],row['panels'])
