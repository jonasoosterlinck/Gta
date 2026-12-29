"""Street-by-street compiler for V8: actual V3 GRB/LiDAR surfaces, non-surveyed curb layout.
Generates named street ownership, connected public-space raster, per-street anchors and metadata.
No synthetic buildings or extension of the map boundary.
"""
from pathlib import Path
import numpy as np, json, zipfile, io, math, collections, re
from PIL import Image,ImageDraw
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
ROOT=Path(__file__).resolve().parents[1]; S=ROOT/'assets/world_source'; W=ROOT/'assets/world'; W.mkdir(exist_ok=True)
m=json.loads((S/'city_manifest.json').read_text())
raw=b''.join(p.read_bytes() for p in sorted(S.glob('city_source.part*')))
z=zipfile.ZipFile(io.BytesIO(raw)); data=np.load(io.BytesIO(z.read('city_geometry.npz')))
world=json.loads(z.read('world.json'))
N=2000; step=.5
names=sorted({s['name'] for s in m['streets'] if s['name'] and s['name']!='nvt'})
ids={n:i+1 for i,n in enumerate(names)}
plazas={'Grote Markt','Hopmarkt','Statieplein','Esplanadeplein','Vredeplein','Houtmarkt','Graanmarkt','Oude Vismarkt','Oudstrijdersplein','Sint Martensplein','Priester Daensplein',"'t Maegelijnplein",'Bauwensplein','Varkensmarkt'}
ped_full={'Nieuwstraat','Alfred Keldersstraat','Sint Jorisstraat','Korte Zoutstraat','Lange Zoutstraat','Passage Pieter van Aelst',"Louis D'Haeseleerstraat",'Klapstraat','Ingang Levionois','Sluierstraat','Kerkstraat','Stoofstraat','Onderwijsstraat'}
priority=['Grote Markt','Molenstraat','Nieuwstraat','Kattestraat','Lange Zoutstraat','Korte Zoutstraat','Kerkstraat','Hopmarkt','Keizersplein','Graanmarkt','Utopia','Oude Vismarkt','Pontstraat','Priester Daensplein','Sint Martensplein','Statieplein','Stationsstraat','Werf','Esplanadeplein']
def pix(x,y):return np.clip(np.round(np.array([x*2,(1000-y)*2])).astype(int),0,N-1)
def raster(classes):
 im=Image.new('1',(N,N));draw=ImageDraw.Draw(im)
 for k in data.files:
  if not k.endswith('_f') or k[:-2].split('_',2)[2] not in classes:continue
  xy=data[k[:-2]+'_v'][:,:2];f=data[k];p=np.rint(np.column_stack([xy[:,0]*2,(1000-xy[:,1])*2])).astype(int)
  for tri in p[f]:draw.polygon([tuple(a) for a in tri],fill=1)
 return np.asarray(im,dtype=bool)
roof=raster({'roof_red','roof_slate','roof_brown','roof_gray'})
road=raster({'asphalt','cobble'})
water=raster({'water'});rail=raster({'rail'})
im=Image.new('1',(N,N));ImageDraw.Draw(im).polygon([tuple(pix(x,y)) for x,y in m['proposed_playable_boundary']],fill=1);inside=np.asarray(im,dtype=bool)
streetseed=Image.new('I',(N,N));d=ImageDraw.Draw(streetseed); samples=[];sids=[]
for s in m['streets']:
 n=s['name'];points=np.array(s['points'],dtype=float)
 if n not in ids or len(points)<2:continue
 d.line([tuple(pix(x,y)) for x,y in points],fill=ids[n],width=2)
 for a,b in zip(points[:-1],points[1:]):
  count=max(1,int(np.linalg.norm(b-a)/1.2));p=np.linspace(a,b,count+1)
  samples.extend(p);sids.extend([ids[n]]*len(p))
seeds=np.asarray(streetseed,dtype=np.int32);dist,indices=ndi.distance_transform_edt(seeds==0,return_indices=True);street=seeds[tuple(indices)].astype(np.uint16);dist=(dist*.5).astype(np.float32);del indices,seeds
# Actual ground is preserved, road cross-section is a modeled classification, not a survey of every curb.
edges=ndi.distance_transform_edt(road)*.5
surface=np.zeros((N,N),np.uint8);surface[road]=1 # carriageway
surface[road&(edges<1.65)]=2 # sidewalks
plaza_id=[ids[n] for n in plazas if n in ids]
surface[road&np.isin(street,plaza_id)&(dist<24)]=3
shared=road&np.isin(street,[ids[n] for n in ped_full if n in ids]);surface[shared]=4
# Market-side portions only, retaining the non-pedestrian approach.
Y,X=np.ogrid[0:N,0:N]
marketdist=np.hypot(X*.5-400,1000-Y*.5-450)
for n in ('Kattestraat','Molenstraat'):
 if n in ids:surface[road&(street==ids[n])&(marketdist<150)]=4
# plaza courtyards visually distinct and never invented beyond GRB road surface.
# Bridge decks remain usable; don't put a modeled sidewalk on the Dender or railway.
surface[road&water]=1
# Walkable public road component, radius 0.4m clearance from real roof footprints, rail and unbridged water.
blocking=roof|(water&~road)|rail; clearance=ndi.distance_transform_edt(~blocking)*.5
walk=inside&road&(clearance>.40)&~rail
# rasterized street polygons sometimes have hairline seams; close only adjacent public space safely.
walk=ndi.binary_closing(walk,iterations=1)|walk;walk&=inside&(clearance>.40)&~rail
lab,k=ndi.label(walk,structure=np.array([[0,1,0],[1,1,1],[0,1,0]]))
sx,sy=pix(401,443); near=lab[max(0,sy-12):sy+13,max(0,sx-12):sx+13]; counts=collections.Counter(near.ravel());counts.pop(0,None); main=counts.most_common(1)[0][0];reach=lab==main
# Real terrain grid from checked-in LiDAR geometry.
ground=np.zeros((401,401),np.float32)
for k in data.files:
 if k.endswith('_terrain_v'):
  v=data[k];ix=np.clip(np.round(v[:,0]/2.5).astype(int),0,400);iy=np.clip(np.round(v[:,1]/2.5).astype(int),0,400);ground[iy,ix]=v[:,2]
def h(x,y):
 return float(ndi.map_coordinates(ground,[[y/2.5],[x/2.5]],order=1,mode='nearest')[0])
def wp(x,y):return [round(float(x-400),3),round(h(x,y)+.23,3),round(float(450-y),3)]
samp=np.asarray(samples);sids=np.asarray(sids,dtype=np.uint16);tree=cKDTree(samp)
buildings=m['buildings'];centers=np.array([b['center'] for b in buildings]);_,idx=tree.query(centers);assign=sids[idx]
for b,i in zip(buildings,assign):b['street_id']=int(i)
# Official/crosschecked landmarks; match existing geographic footprint rather than insert fake geometry.
# Local Lambert 72 converted from source coordinates. Each anchor is an approximate building centroid.
heritage=[
 ('Utopia','Utopia 1',370.74,718.76,'https://mapcarta.com/W457963731','Bestaande baksteenarchitectuur met moderne uitbreiding'),
 ("Hotel van Langenhove",'Zwarte Zustersstraat',438.28,574.96,'https://mapcarta.com/W929264930','Historisch herenhuis'),
 ("'t Gasthuys",'Oude Vismarkt 13',626.72,430.62,'https://mapcarta.com/W114380861','Historisch hospitaal / museum'),
 ('Beurs van Amsterdam','Grote Markt 26',322.0,464.3,'https://inventaris.onroerenderfgoed.be/erfgoedobjecten/60','Renaissance, barokke topgevels'),
]
# Beurs coordinates corrected below from Wikimedia object location by authoring tool.
heritage[3]=('Beurs van Amsterdam','Grote Markt 26',321.11645,465.34283,'https://commons.wikimedia.org/wiki/File:Aalst_-_Grote_Markt_26_-_Herberg_%22Beurs_van_Amsterdam%22.JPG','Renaissance, barokke topgevels')
btree=cKDTree(centers);herit=[]
for name,address,x,y,src,style in heritage:
 distance,idx=btree.query([x,y]);b=buildings[int(idx)]
 if distance<34:
  entry={'name':name,'address':address,'p':wp(x,y),'oid':b['oid'],'center':b['center'],'distance_to_part_center':round(float(distance),1),'source':src,'style':style}
  herit.append(entry); world['landmarks'].append({'name':name,'p':entry['p']})
  b['landmark']=name
# Audit every named street. Select a clear point on continuous surface touching the connected public network.
profiles=[];route_add=[]
for n in priority+[n for n in names if n not in priority]:
 if n not in ids:continue
 i=ids[n];mask=(street==i)&road&inside;reachmask=mask&reach;pathmask=reachmask&np.isin(surface,[2,3,4]);bcount=sum(b['playable'] and b['street_id']==i for b in buildings)
 if not mask.any():status='background';anchor=None
 elif not reachmask.any():status='unconnected';anchor=None
 else:
  status='connected';r,c=np.where(pathmask if pathmask.any() else reachmask);near_center=(c*.5-400)**2+(1000-r*.5-450)**2
  # favor roomy point close to public route, not parking bays or facade corners.
  vals=clearance[r,c];score=np.minimum(vals,5)*4-near_center/150000.0
  k=int(np.argmax(score));anchor=wp(c[k]*.5,1000-r[k]*.5)
 # candidate alternate anchor samples for runtime collision tests.
 alternatives=[]
 if status=='connected':
  for k in np.argsort(score)[-1::-max(1,len(score)//80)][:40]:
   p=wp(c[k]*.5,1000-r[k]*.5)
   if all(math.hypot(p[0]-q[0],p[2]-q[2])>2.0 for q in alternatives):alternatives.append(p)
   if len(alternatives)>=12:break
 profile={'id':i,'name':n,'status':status,'anchor':anchor,'alternatives':alternatives,'building_parts':int(bcount),'road_m2':round(int(mask.sum())*.25,1),'walkable_m2':round(int(reachmask.sum())*.25,1),'sidewalk_m2':round(int((mask&(surface==2)).sum())*.25,1),'plaza_m2':round(int((mask&(surface==3)).sum())*.25,1),'shared_m2':round(int((mask&(surface==4)).sum())*.25,1)}
 # Per named road, select a contiguous street-aligned route on the pedestrian surfaces.
 if status=='connected':
  for s in sorted([a for a in m['streets'] if a['name']==n],key=lambda a:-sum(np.linalg.norm(np.diff(a['points'],axis=0),axis=1))):
   points=np.asarray(s['points']);runs=[];run=[]
   for a,b in zip(points[:-1],points[1:]):
    delta=b-a;ln=np.linalg.norm(delta)
    if ln<.1:continue
    perp=np.array([-delta[1],delta[0]])/ln
    for p in np.linspace(a,b,max(2,int(ln/2.3)+1)):
     best=None
     for offset in [3.8,-3.8,2.4,-2.4,1.3,-1.3,0]:
      q=p+perp*offset;x,y=pix(*q)
      if reach[y,x] and street[y,x]==i and surface[y,x] in (2,3,4) and clearance[y,x]>.65:best=q;break
     if best is not None and run:
      q0=run[-1];dist_=np.linalg.norm(best-q0)
      if dist_>7 or any(not reach[tuple(pix(*r_)[::-1])] for r_ in np.linspace(q0,best,max(3,int(dist_/.4)+1))):best=None
     if best is None:
      if len(run)>3:runs.append(run)
      run=[]
     else:run.append(best)
   if len(run)>3:runs.append(run)
   if runs:
    best=max(runs,key=len);route_add.append({'name':n,'points':[wp(*p) for p in best]});break
 profiles.append(profile)
 print('STREET',n,status,'buildings',bcount,'road',profile['road_m2'],'sidewalk',profile['sidewalk_m2'],'square',profile['plaza_m2'],'shared',profile['shared_m2'],flush=True)
# Keep V7 route indices intact for interior/traffic placement; add independently checked routes.
world['v8_routes']=route_add;world['v8_profiles']=profiles;world['v8_heritage']=herit;world['v8_connected_m2']=round(int(reach.sum())*.25)
(W/'world.json').write_text(json.dumps(world,ensure_ascii=False,separators=(',',':')))
(W/'street_audit.json').write_text(json.dumps({'profiles':profiles,'heritage':herit,'public_surface_connected_m2':world['v8_connected_m2'],'inside_building_parts':sum(b['playable'] for b in buildings),'source':'GRB / DHMV II existing surveyed geometry; modeled public-surface classification and route checks'},ensure_ascii=False,indent=2))
# color-coded map in real coordinates. Keep measured outline and existing non-paved detail.
colors=np.array([[58,70,62],[103,106,108],[198,188,167],[173,147,111],[138,151,143]],np.uint8);arr=colors[surface];arr[roof]=(91,78,73);arr[water&~road]=(47,112,139);arr[rail]=(75,72,77);arr[~inside]=(arr[~inside]*.48+12).astype(np.uint8)
im=Image.fromarray(arr);d=ImageDraw.Draw(im);b=[tuple(pix(x,y)) for x,y in m['proposed_playable_boundary']];d.line(b+[b[0]],fill=(112,220,190),width=4);im.resize((1536,1536),Image.Resampling.LANCZOS).save(W/'map.png')
np.savez_compressed(W/'v8_geometry.npz',surface=surface,street=street,centers=centers,building_street=assign,samples=samp,sample_ids=sids)
print('STREET AUDIT COMPLETE',collections.Counter(a['status'] for a in profiles),'new routes',len(route_add),'connected sqm',world['v8_connected_m2'],'heritage',herit,flush=True)
