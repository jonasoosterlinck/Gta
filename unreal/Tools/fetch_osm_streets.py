"""Best-effort explicitly mapped parking/crossings. Never invent locations when unavailable."""
import json,urllib.parse,urllib.request,pathlib,sys,shutil
from fetch_geo import BBOX
from pyproj import Transformer
p=pathlib.Path('unreal/Data/raw/osm-streets.json')
snapshot=pathlib.Path('unreal/Data/Source/osm-streets.json')
if snapshot.exists() and '--refresh' not in sys.argv:
    p.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(snapshot,p);print('Using attributed OSM source snapshot');sys.exit(0)
tf=Transformer.from_crs(31370,4326,always_xy=True)
corners=[tf.transform(x,y) for x in BBOX[::2] for y in BBOX[1::2]]
bb=','.join(str(v) for v in (min(y for x,y in corners),min(x for x,y in corners),max(y for x,y in corners),max(x for x,y in corners)))
q=f'[out:json][timeout:35];(way["amenity"~"^(parking|parking_space)$"]({bb});way["highway"][~"^parking:(left|right|both|lane:left|lane:right|lane:both)$"~"."]({bb});node["highway"="crossing"]({bb}););out geom;'
credit='© OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright'
for endpoint in ('https://overpass-api.de/api/interpreter','https://overpass.kumi.systems/api/interpreter'):
    try:
        req=urllib.request.Request(endpoint+'?'+urllib.parse.urlencode({'data':q}),headers={'User-Agent':'AalstDistrict geographically scoped research/1.0'})
        with urllib.request.urlopen(req,timeout=45) as r:doc=json.load(r)
        if 'remark' in doc or 'elements' not in doc:raise ValueError(doc.get('remark','No elements'))
        doc.update(status='available',source=endpoint,attribution=credit)
        break
    except Exception as e:
        print(endpoint,str(e),flush=True)
else:doc=json.loads(snapshot.read_text()) if snapshot.exists() else dict(status='unavailable',elements=[],attribution=credit)
p.parent.mkdir(parents=True,exist_ok=True);p.write_text(json.dumps(doc,ensure_ascii=False))
print('OSM street data:',doc['status'],len(doc['elements']))
