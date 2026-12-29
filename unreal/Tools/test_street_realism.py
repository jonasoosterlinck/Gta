"""Offline geometry checks. No claim of UE runtime validation."""
from pathlib import Path
from shapely.geometry import box
from shapely.ops import unary_union
from compile_world import read_layer,parts,BBOX
from street_realism import Streets
raw=Path('unreal/Data/raw')
layers={n:list(read_layer(raw,n)) for n in ('WBN','WGO','WLI','Wegsegment','GBA','GBG','WTZ')}
water=unary_union([g for _,g in layers['WTZ']])
s=Streets(layers,water,parts,raw)
tot=[0.,0.,0.];worst=0.
for x in range(BBOX[0],BBOX[2],200):
    for y in range(BBOX[1],BBOX[3],200):
        b=box(x,y,x+200,y+200);sw,gr,pa=s.zones(b)
        for i,g in enumerate((sw,gr,pa)):
            assert g.is_valid and g.difference(b).area<.001
            tot[i]+=g.area
        overlap=max(sw.intersection(gr).area,sw.intersection(pa).area,gr.intersection(pa).area);worst=max(worst,overlap)
        assert overlap<.25,(x,y,overlap) # centimetre snapping can leave negligible edge slivers
assert tot[0]>1000 and tot[1]>1000
assert s.report['measured_parking_accesses']>0
if s.report['osm_status']=='available':
    assert s.report['parking_areas']>0 and s.report['crossings']>0 and tot[2]>100
print('STREET GEOMETRY PASS',s.report,'walk/verge/parking square metres:',[round(v) for v in tot],'max edge overlap m²:',round(worst,4))
