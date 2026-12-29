"""Fetch actual 2 km x 2 km GRB vector features, preserving provenance. Run once; offline build thereafter."""
from pathlib import Path
import urllib.parse,urllib.request,json,gzip,concurrent.futures as cf,time
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/pc_source';OUT.mkdir(exist_ok=True)
URL='https://geo.api.vlaanderen.be/GRB/wfs'
BBOX=(125940,180000,127940,182000)
LAYERS=['GBG','WBN','Wegsegment','WTZ','SBN','WPI']
def fetch(layer):
 all_={}
 for x in range(BBOX[0],BBOX[2],1000):
  for y in range(BBOX[1],BBOX[3],1000):
   start=0
   while True:
    params=dict(service='WFS',version='2.0.0',request='GetFeature',typeNames='GRB:'+layer,srsName='EPSG:31370',bbox=f'{x},{y},{x+1000},{y+1000},EPSG:31370',outputFormat='application/json',count=2000,startIndex=start)
    u=URL+'?'+urllib.parse.urlencode(params)
    for attempt in range(3):
     try:
      with urllib.request.urlopen(u,timeout=100) as r:d=json.load(r)
      break
     except Exception:
      if attempt==2:raise
      time.sleep(2**attempt)
    fs=d['features']
    for f in fs:all_[f['id']]=f
    if len(fs)<2000:break
    start+=len(fs)
   print(layer,x,y,len(all_),flush=True)
 f=OUT/(layer+'.json.gz')
 with gzip.open(f,'wt',encoding='utf-8',compresslevel=9) as w:json.dump({'source':URL,'bbox':BBOX,'crs':'EPSG:31370','features':list(all_.values())},w,separators=(',',':'),ensure_ascii=False)
 print(layer,'DONE',len(all_),f.stat().st_size,flush=True)
with cf.ThreadPoolExecutor(max_workers=5) as pool:list(pool.map(fetch,LAYERS))
