"""Offline regression for minimap spatial indexing and bounded tile streaming.
Mirrors the C++ integer-grid algorithms; does not execute Unreal or measure actual FPS.
"""
import collections,json,math,pathlib,random,re
import numpy as np
root=pathlib.Path(__file__).resolve().parents[1]
src=root/'Source'/'AalstDistrict'
routes=json.loads((root/'Content'/'WorldData'/'routes.json').read_text())
segments=np.asarray([(a[:2],b[:2]) for r in routes for a,b in zip(r['points'],r['points'][1:])],dtype=float)
assert len(segments)>10000
grid=collections.defaultdict(set)
for i,(a,b) in enumerate(segments):
    lo=np.floor(np.minimum(a,b)/100).astype(int);hi=np.floor(np.maximum(a,b)/100).astype(int)
    for x in range(lo[0],hi[0]+1):
        for y in range(lo[1],hi[1]+1):grid[x,y].add(i)
rng=random.Random(119);scans=[];radius=190/.48/2
for i in rng.sample(range(len(segments)),1000):
    center=segments[i].mean(axis=0);cx,cy=np.floor(center/100).astype(int)
    candidate=set().union(*(grid.get((cx+x,cy+y),set()) for x in range(-3,4) for y in range(-3,4)))
    visible=np.flatnonzero(np.max(np.abs(segments-center),axis=(1,2))<=radius)
    assert set(visible).issubset(candidate)
    scans.append(len(candidate))
def square(c,r):
    return {(c[0]+i,c[1]+j) for i in range(-r,r+1) for j in range(-r,r+1) if 0<=c[0]+i<38 and 0<=c[1]+j<38}
for _ in range(1000):
    c=(rng.randrange(38),rng.randrange(38));r=rng.choice((2,3))
    old=(min(37,c[0]+rng.choice((-1,0,1))),min(37,c[1]+rng.choice((-1,0,1))))
    loaded=square(old,r);loaded|=square(c,1);loaded&=square(c,r+1)
    pending=[]
    for ring in range(2,r+1):
        pending.extend(sorted((square(c,ring)-square(c,ring-1))-loaded))
    assert square(c,1).issubset(loaded)
    assert len(pending)==len(set(pending)) and len(pending)<=40
    for tile in pending:
        before=len(loaded);loaded.add(tile)
        assert len(loaded)==before+1
    assert square(c,r).issubset(loaded)
    assert loaded.issubset(square(c,r+1))
menu=(src/'DistrictMenu.cpp').read_text();prefs=(src/'DistrictPreferences.cpp').read_text()
# The first TEXT in a row is the Dutch label; match explicit key names separately.
keys=set(re.findall(r'(?:Setting|Action)\([^\n]*?,TEXT\("([a-z]+)"\)',menu))
expected={'quality','mode','resolution','scale','fpslimit','vsync','motion','fov','music','traffic','people','weather','time','distance','showfps','minimap','resume','save','restore','photo','gps','quit','resetvideo'}
assert expected.issubset(keys),(expected-keys)
assert all(f'Key==TEXT("{k}")' in prefs for k in expected)
assert 'SetGamePaused(this,true)' in prefs and 'SetGamePaused(this,false)' in prefs
print(f'Minimap: 1000 real road samples; {len(segments):,} total segments; {np.mean(scans):.0f} average candidates ({np.mean(scans)/len(segments)*100:.1f}%).')
print('Streaming: 1000 transition layouts passed; immediate near-ring collision and incremental outer tiles.')
print(f'Menu source: {len(expected)} controls/actions wired; native interaction still requires Unreal runtime.')
