"""Reuse the actual checked-in V11 measured city geometry in the Unreal world.
The original coordinates are Lambert72 offsets (126440,180500) and TAW-5.7.
No old roads or terrain are imported; new terrain, roads and map extent stay authoritative.
Only current GRB OIDs with consistent footprints and actual wall/roof coverage are replaced.
"""
import collections,io,json,pathlib,zipfile
import numpy as np
from shapely import points
from shapely.geometry import box,Point
from shapely.strtree import STRtree

WALLS={'limestone','brick_red','brick_brown','brick_buff','plaster_cream','plaster_white','plaster_sand'}
ROOFS={'roof_red','roof_slate','roof_brown','roof_gray'}
DETAILS={'trim','window_dark','window_frame','shop_glass','door','gold','bronze'}
CORE=box(126441,180501,127439,181499)
ORIGIN=np.array([126440.,180500.,5.7])

def load_legacy(root,buildings,tile):
    manifest=json.loads((root/'city_manifest.json').read_text())
    old={int(b['oid']):b for b in manifest['buildings']}
    features=[(f,g) for f,g in buildings if g.intersects(CORE)]
    geometries=[g for f,g in features]
    tree=STRtree(geometries)
    candidate=set()
    for i,(f,g) in enumerate(features):
        b=old.get(int(f['properties']['OIDN']))
        if not b or g.geom_type!='Polygon' or not CORE.covers(g):continue
        if abs(g.area-b['area'])>max(3,b['area']*.15):continue
        if g.distance(Point(126440+b['center'][0],180500+b['center'][1]))>1:continue
        candidate.add(i)
    parts=sorted(root.glob('city_source.part*'))
    raw=b''.join(p.read_bytes() for p in parts) if parts else (root/'city_source.zip').read_bytes()
    chunks=collections.defaultdict(list);wall_counts=collections.Counter();roof_areas=collections.Counter();heights=collections.defaultdict(list)
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        with np.load(io.BytesIO(archive.read('city_geometry.npz'))) as data:
            for k in data.files:
                if not k.endswith('_f'):continue
                mat=k[:-2].split('_',2)[2]
                if mat not in WALLS|ROOFS|DETAILS:continue
                v=np.asarray(data[k[:-2]+'_v'],dtype=np.float64)
                tri=v[data[k]]+ORIGIN
                cross=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
                valid=np.linalg.norm(cross,axis=1)>1e-8
                tri=tri[valid];cross=cross[valid]
                if not len(tri):continue
                mid=tri.mean(axis=1)
                # Search against ALL current footprints, not only old candidates.
                # This prevents orphan old geometry from jumping onto a nearby retained building.
                idx=tree.query_nearest(points(mid[:,:2]),max_distance=1.2,all_matches=False)
                src,owner=idx
                order=np.argsort(owner);src=src[order];owner=owner[order]
                for ids in np.split(np.arange(len(owner)),np.flatnonzero(np.diff(owner))+1):
                    if not len(ids):continue
                    i=int(owner[ids[0]])
                    if i not in candidate:continue
                    q=tri[src[ids]]
                    chunks[i].append(('legacy_trim' if mat=='trim' else mat,q))
                    if mat in WALLS:
                        wall_counts[i]+=len(q);heights[i].append(q[:,:,2])
                    if mat in ROOFS:roof_areas[i]+=float(abs(cross[src[ids],2]).sum()/2)
    accepted={i for i in candidate if wall_counts[i] and roof_areas[i]>=geometries[i].area*.65}
    bytile=collections.defaultdict(list);restored={};count=collections.Counter()
    for i in sorted(accepted):
        f,g=features[i];c=g.representative_point();key=tile(c.x,c.y)
        oid=int(f['properties']['OIDN'])
        restored[oid]=dict(top=float(np.quantile(np.concatenate(heights[i]).ravel(),.80)),special=bool(old[oid]['special']))
        for mat,tri in chunks[i]:
            bytile[key].append((mat,tri));count[mat]+=len(tri)
    report=dict(candidates=len(candidate),restored=len(restored),landmarks=sum(r['special'] for r in restored.values()),triangles=sum(count.values()),materials=dict(count),fallback_candidates=len(candidate)-len(accepted),source='V11 city_geometry.npz, original measured mesh; fixed TAW datum +5.7m')
    return bytile,restored,report
