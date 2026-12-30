"""Asset and simulation-data checks. Does not claim UE gameplay or vehicle tests."""
import json,pathlib,hashlib,math,wave
from PIL import Image
import numpy as np
W=pathlib.Path('unreal/Content/WorldData');D=pathlib.Path('unreal/Data')
r=json.loads((W/'report.json').read_text());s=json.loads((W/'simulation.json').read_text())
assert r['source_counts']['WLI']>2000 and r['counts']['curb_tile_sections']>0
assert r['source_counts']['WTI']>200 and r['counts']['bump_tile_sections']>0
assert r['counts']['manhole']>4000 and r['counts']['dsm_roof_estimates']>20000
assert r['estimated_bridge_decks']==len(r['crossing_assessments'])
assert r['counts']['street_sidewalk_tiles']>100 and r['counts']['bridge_rail_edges']>0
assert r['street_realism']['measured_parking_accesses']>0
if r['street_realism']['osm_status']=='available':assert r['counts']['street_parking_tiles']>0 and r['counts']['street_marking_tiles']>0
# Guard against silent downgrade to simple building blocks in future builds.
legacy=r['legacy_restore'];assert legacy['restored']>=2000 and legacy['landmarks']>=8 and legacy['triangles']>=600000
assert r['counts']['legacy_buildings']==legacy['restored']
assert r['counts']['market_detailed_facades']>=20 and r['counts']['market_detail_panels']>=1500
assert r["counts"]["centre_documented_facades"]>=20 and r["counts"]["centre_facade_panels"]>=1000
assert all('classification' in x for x in r['crossing_assessments'])
assert len({hashlib.sha256((W/(n+'.adw')).read_bytes()).digest() for n in ('car','sedan','suv','van')})==4
for k in ('vehicles','pedestrians','bicycles'):
    assert s[k],k
    for route in s[k]:
        assert len(route)>1 and all(len(p)==3 and all(math.isfinite(x) for x in p) for p in route)
        assert all(abs(p[0])<=1905 and abs(p[1])<=1905 for p in route)
for dest in s['destinations']:
    assert len(dest['next'])==len(s['nodes'])
    for start,e in enumerate(dest['next']):
        if e<0:continue
        seen=set();u=start
        while u!=dest['node']:
            assert u not in seen;seen.add(u);i=dest['next'][u];assert 0<=i<len(s['edges'])
            edge=s['edges'][i];assert u in (edge['a'],edge['b']);u=edge['b'] if edge['a']==u else edge['a']
sounds=[]
for p in sorted((D/'Audio').glob('*.wav')):
    with wave.open(str(p)) as f:
        assert f.getsampwidth()==2 and f.getnframes()>0
        assert (f.getframerate(),f.getnchannels())==((48000,2) if p.stem=='music_day' else (24000,1))
    if p.stem!='music_day':sounds.append(p.name)
textures=[]
for p in sorted((D/'Surfaces').glob('*.png')):
    im=Image.open(p);im.verify();textures.append(p.name)
assert len(sounds)>=8 and len(textures)>=20
street_maps=('asphalt','cobbles','sidewalk_slab','curbstone','parking_setts')
maps=[np.asarray(Image.open(D/'Surfaces'/(n+'.png')).convert('RGB').resize((256,256)),dtype=float) for n in street_maps]
for i in range(len(maps)):
    for j in range(i):
        assert np.mean(np.abs(maps[i]-maps[j]))>5, (street_maps[i],street_maps[j])

result=dict(centre_facades=r["counts"]["centre_documented_facades"],centre_panels=r["counts"]["centre_facade_panels"],distinct_street_maps=len(street_maps),legacy_buildings=legacy['restored'],legacy_triangles=legacy['triangles'],legacy_landmarks=legacy['landmarks'],market_facades=r['counts']['market_detailed_facades'],market_detail_panels=r['counts']['market_detail_panels'],crossings_modeled=r['estimated_bridge_decks'],low_confidence_crossings=len(r['unverified_water_crossings']),vehicle_variants=4,vehicle_paths=len(s['vehicles']),walking_paths=len(s['pedestrians']),cycling_paths=len(s['bicycles']),gps_destinations=len(s['destinations']),gps_next_hops='PASS',modeled_signals=len(s['signals']),estimated_lamps=len(s['lamps']),original_sfx=sounds,original_material_maps=len(textures),ue_runtime='NOT RUN')
(W/'feature-validation.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
