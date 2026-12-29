"""Reproducible GRB/DHM acquisition. No fabricated fallback or silent partial download."""
import argparse, concurrent.futures, gzip, hashlib, json, pathlib, time, urllib.parse, urllib.request
BBOX=(125040,179100,128840,182900)
GRB='https://geo.api.vlaanderen.be/GRB/wfs'
DHM='https://geo.api.vlaanderen.be/DHMV/wcs'
LAYERS=('GBG','WBN','Wegsegment','WTZ','SBN','WPI','KNW','WGO','WLI','WTI','TRN','WGA','WRI','GBA')
def request(url,params):
    url += '?'+urllib.parse.urlencode(params,doseq=True)
    for i in range(3):
        try:
            with urllib.request.urlopen(url,timeout=120) as r: return r.read()
        except Exception:
            if i==2: raise
            time.sleep(2**i)
def layer(name,out):
    all_features={}
    for x in range(BBOX[0],BBOX[2],1000):
        for y in range(BBOX[1],BBOX[3],1000):
            start=0
            while True:
                p=dict(service='WFS',version='2.0.0',request='GetFeature',typeNames='GRB:'+name,srsName='EPSG:31370',bbox=f'{x},{y},{min(x+1000,BBOX[2])},{min(y+1000,BBOX[3])},EPSG:31370',outputFormat='application/json',count=2000,startIndex=start)
                d=json.loads(request(GRB,p)); fs=d['features']
                old=len(all_features)
                for f in fs: all_features[f['id']]=f
                if len(fs)<2000: break
                if len(all_features)==old: raise RuntimeError(f'{name}: pagination did not advance')
                start+=len(fs)
    p=out/(name+'.json.gz')
    p.write_bytes(gzip.compress(json.dumps(dict(source=GRB,bbox=BBOX,crs='EPSG:31370',features=list(all_features.values())),ensure_ascii=False,separators=(',',':')).encode(),mtime=0))
    print(name,len(all_features),p.stat().st_size,flush=True)
def dtm(out,coverage="DHMVII_DTM_1m",filename="dtm.tif"):
    import rasterio
    from rasterio.merge import merge
    from rasterio.io import MemoryFile
    def tile(x,y):
        x1,y1=min(x+1000,BBOX[2]),min(y+1000,BBOX[3])
        data=request(DHM,[('service','WCS'),('version','2.0.1'),('request','GetCoverage'),('coverageId',coverage),('subset',f'x({x},{x1})'),('subset',f'y({y},{y1})'),('format','image/tiff')])
        if data.startswith(b'--'):
            start=data.find(b'II*\x00')
            if start<0:start=data.find(b'MM\x00*')
            if start<0:raise ValueError('Missing TIFF payload')
            end=data.rfind(b'--wcs')
            data=data[start:end] if end>start else data[start:]
        mem=MemoryFile(data)
        with mem.open() as ds:
            if ds.crs.to_epsg()!=31370 or ds.res!=(1.,1.) or tuple(ds.bounds)!=(x,y,x1,y1):raise ValueError(f'Unexpected DTM tile {ds.bounds}')
        print(coverage,x,y,flush=True)
        return mem
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as ex:
        mems=list(ex.map(lambda xy:tile(*xy),[(x,y) for x in range(BBOX[0],BBOX[2],1000) for y in range(BBOX[1],BBOX[3],1000)]))
    datasets=[m.open() for m in mems]
    array,transform=merge(datasets,bounds=BBOX)
    profile=datasets[0].profile.copy();profile.update(width=array.shape[2],height=array.shape[1],transform=transform,compress='deflate',tiled=True)
    with rasterio.open(out/filename,'w',**profile) as dst:dst.write(array)
    for ds in datasets:ds.close()
    for m in mems:m.close()
def main():
    ap=argparse.ArgumentParser();ap.add_argument('--out',type=pathlib.Path,default=pathlib.Path('unreal/Data/raw'));ap.add_argument('--skip-dtm',action='store_true');ap.add_argument('--skip-dsm',action='store_true');ap.add_argument('--layers',nargs='*',default=LAYERS);a=ap.parse_args();a.out.mkdir(parents=True,exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=7) as ex:
        jobs=[ex.submit(layer,n,a.out) for n in a.layers]
        if not a.skip_dtm: jobs.append(ex.submit(dtm,a.out))
        if not a.skip_dsm: jobs.append(ex.submit(dtm,a.out,'DHMVII_DSM_1m','dsm.tif'))
        for j in concurrent.futures.as_completed(jobs):j.result()
    files={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in a.out.iterdir() if p.suffix in ('.gz','.tif')}
    (a.out/'provenance.json').write_text(json.dumps(dict(bbox=BBOX,crs='EPSG:31370',vertical='TAW (DHMV II)',dtm='DHMVII_DTM_1m, 2013–2015',dsm='DHMVII_DSM_1m, 2013–2015',source=[GRB,DHM],sha256=files),indent=2))
if __name__=='__main__':main()
