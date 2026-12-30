"""Address-linked exterior reconstruction from GRB and Inventaris Onroerend Erfgoed.
The historical source documents structural characteristics, not a current measured photo survey.
All ornamental geometry is original; no copied photographs or interior models.
"""
import json, math, collections
import numpy as np
from shapely.geometry import Point,LineString
from shapely.geometry.polygon import orient
from shapely.strtree import STRtree
from shapely.ops import unary_union
from market_facades import Facade

def load_profiles(path,buildings,roadrows):
    data=json.loads((path/'centre-addresses.json').read_text())
    profiles=json.loads((path/'centre-facades.json').read_text())['profiles']
    addr=collections.defaultdict(list)
    for street,num,x,y,spec,aid in data['addresses']:addr[street,num].append((Point(x,y),spec,aid))
    roads=collections.defaultdict(list)
    for f,g in roadrows:
        for k in ('LSTRNM','RSTRNM'):
            name=f['properties'].get(k)
            if name and name!='nvt':roads[name].append(g)
    roads={s:unary_union(g) for s,g in roads.items()}
    geoms=[g for _,g in buildings];tree=STRtree(geoms)
    matches=collections.defaultdict(list);audit=[]
    for p in profiles:
        opts=[]
        for n in p['numbers']:
            for q,spec,aid in addr[p['street'],n]:
                i=int(tree.nearest(q));g=geoms[i]
                if g.distance(q)<=2.0 and g.area>=15:opts.append((i,q,aid))
        owners=collections.Counter(o[0] for o in opts)
        if not owners or p['street'] not in roads:
            audit.append(dict(address=p['street']+' '+','.join(p['numbers']),status='unmatched',source=p['source']));continue
        i,_=owners.most_common(1)[0];qs=[q for k,q,_ in opts if k==i]
        matches[buildings[i][0]['id']].append((p,qs,roads[p['street']]))
        audit.append(dict(address=p['street']+' '+','.join(p['numbers']),status='matched',source=p['source'],building_id=buildings[i][0]['id'],address_ids=sorted({a for k,q,a in opts if k==i})))
    return matches,audit

def front(poly,points,road):
    p=orient(poly,1);candidates=[]
    for a,b in zip(p.exterior.coords,list(p.exterior.coords)[1:]):
        a,b=np.array(a),np.array(b);d=b-a;w=float(np.linalg.norm(d))
        if w<2:continue
        u=d/w;n=np.array([u[1],-u[0]]);c=(a+b)*.5
        q=Point(*c);r=road.interpolate(road.project(q)) if road.geom_type=='LineString' else None
        if r is None:
            from shapely.ops import nearest_points
            r=nearest_points(q,road)[1]
        delta=np.array([r.x-c[0],r.y-c[1]]);dist=float(np.linalg.norm(delta));face=float(np.dot(n,delta/max(dist,.001)))
        # Require the front to face its named street, prefer proximity, not the longest side wall.
        if face<.50 or dist>25:continue
        align=max(-1.,min(1.,face));ad=min(LineString([a,b]).distance(t) for t in points)
        candidates.append((3.5*align+.12*min(w,12)-.5*dist-.12*ad,a,b,u,n,w))
    if not candidates:return None
    _,a,b,u,n,w=max(candidates,key=lambda v:v[0])
    # Extend only contiguous and almost coplanar survey segments.
    lo,hi=float(a@u),float(b@u);plane=float(a@n)
    seg=[]
    for _,c,d,uu,nn,_ in candidates:
        if float(nn@n)>.985 and abs(float(c@n)-plane)<.12 and abs(float(d@n)-plane)<.12:
            seg.append((min(float(c@u),float(d@u)),max(float(c@u),float(d@u))))
    for _ in range(len(seg)):
        for l,h in seg:
            if l<=hi+.12 and h>=lo-.12:lo=min(lo,l);hi=max(hi,h)
    return u*lo+n*plane,u*hi+n*plane,u,n,hi-lo

def render_profiles(mesh,poly,rows,z,top):
    result=[]
    # Shared modern GRB footprint can contain several historical frontages: split by projected address anchors.
    bystreet=collections.defaultdict(list)
    for p,qs,road in rows:bystreet[p['street']].append((p,qs,road))
    for street,items in bystreet.items():
        f=front(poly,[q for _,qs,_ in items for q in qs],items[0][2])
        if f is None:continue
        a,b,u,n,w=f
        if w<2.5:continue
        ordered=sorted(items,key=lambda r:np.mean([np.dot(np.array([q.x,q.y])-a,u) for q in r[1]]))
        centers=[float(np.mean([np.dot(np.array([q.x,q.y])-a,u) for q in qs])) for _,qs,_ in ordered]
        edges=[0]+[max(0,min(w,(x+y)/2)) for x,y in zip(centers,centers[1:])]+[w]
        for (p,qs,_),lo,hi in zip(ordered,edges,edges[1:]):
            if hi-lo<2.2:continue
            aa=a+u*lo;bb=a+u*hi
            width=hi-lo
            # Elevation comes from existing measured DTM/DSM and legacy eaves. Store explicitly if clipped.
            base=z(*((aa+bb)/2))-.04;h=min(float(top-base),p['floors']*3.65+1.0)
            if h<3.7:continue
            F=Facade(mesh,aa,bb,u,n,width,base,h,p['wall'],p['trim'])
            F.panel(p['wall'],.025,width-.025,.02,h,.23)
            F.box(p['trim'],.025,width-.025,.03,min(.42,h*.07),.24,.11)
            ground=min(3.55,h*.40);up=h-ground
            F.box(p['trim'],.04,width-.04,ground-.08,ground+.09,.26,.14)
            # Shops and closed doorways are exterior-only, no fictional tenant names.
            n0=max(1,p['bays'][0]);bw=width/n0
            if p.get('ground')=='shop':
                F.panel('market_dark',.09,width-.09,.4,ground-.15,.27)
                for k in range(n0):
                    x=(k+.5)*bw
                    F.box('door' if p.get('wood_shop') else p['trim'],x-bw*.42,x+bw*.42,.36,ground-.40,.30,.08)
                    F.panel('shop_glass',x-bw*.36,x+bw*.36,.43,ground-.49,.40)
                    F.box('market_iron',x-.025,x+.025,.43,ground-.49,.41,.035)
                F.box('door' if p.get('wood_shop') else p['trim'],.03,width-.03,ground-.47,ground-.16,.29,.12)
                if p.get('central_door'):
                    x=width/2;F.box(p['trim'],x-.50,x+.50,.12,min(2.5,ground-.30),.40,.07);F.panel('door',x-.39,x+.39,.15,min(2.4,ground-.40),.48)
            else:
                F.box(p['trim'],.12,min(bw*.85,1.35),.12,min(2.65,ground-.15),.25,.12)
                F.panel('door',.20,min(bw*.75,1.20),.16,min(2.52,ground-.25),.39)
                for k in range(1,n0):
                    F.window((k+.5)*bw,.85,min(1.3,bw*.55),min(1.55,ground-1.10),p.get('ornate',False),False)
            for i,n_bays in enumerate(p['bays'][1:]):
                lvl=ground+up*i/max(1,p['floors']-1);height=up/max(1,p['floors']-1)
                F.box(p['trim'],.035,width-.035,lvl+.12,lvl+.20,.24,.1)
                for j in range(n_bays):
                    x=(j+.5)*width/n_bays
                    ww=min(width/n_bays*.63,1.85)
                    wh=min(height*.64,2.1)
                    if p.get('mezzanine') and i==len(p['bays'])-2:wh=min(wh,.8)
                    F.window(x,lvl+height*.20,ww,wh,p.get('ornate',False),p.get('arch',False) and i==0)
                    if p.get('balcony') and i==0:
                        F.box('market_iron',x-ww*.54,x+ww*.54,lvl+.12,lvl+.18,.43,.24)
                        for k in range(7):
                            xx=x-ww*.50+k*ww/6;F.box('market_iron',xx-.014,xx+.014,lvl+.17,lvl+.59,.62,.035)
                        F.box('market_iron',x-ww*.54,x+ww*.54,lvl+.58,lvl+.62,.62,.045)
                    if p.get('anchors') and j<n_bays-1:
                        xx=x+width/n_bays*.47
                        F.box('market_iron',xx-.025,xx+.025,lvl+height*.83,lvl+height*.93,.24,.055)
                        F.box('market_iron',xx-.065,xx+.065,lvl+height*.865,lvl+height*.89,.24,.055)
                if p.get('bands'):
                    F.box(p['trim'],.035,width-.035,lvl+height-.12,lvl+height-.03,.24,.09)
            F.box(p['trim'],.02,width-.02,h-.19,h-.02,.27,.25)
            if p.get('risalit'):
                x=width*.32;F.box(p['trim'],.025,.14,.4,h-.2,.24,.14);F.box(p['trim'],x-.055,x+.055,ground,h-.2,.24,.14)
                F.box(p['trim'],.025,x,ground-.13,ground+.12,.30,.15)
            if p.get('pilasters'):
                for x in [.12,width-.12]:F.box(p['trim'],x-.075,x+.075,.42,h-.2,.24,.16)
            if p.get('pediment'):
                gw=min(width*.55,4.7);gh=min(1.35,h*.15);F.gable(width/2,gw,gh,h-.04,material=p['wall'])
                F.circle(p['trim'],width/2,h+gh*.30,min(.22,gw*.055),.49,0)
                F.circle('market_dark',width/2,h+gh*.30,min(.13,gw*.032),.50,0)
            if p.get('tile_band'):
                for k in range(max(2,round(width/.18))):
                    ww=width/max(2,round(width/.18))
                    F.panel('bronze' if k%3==0 else 'limestone' if k%3==1 else 'market_brick',k*ww+.01,(k+1)*ww-.01,ground+.14,ground+.26,.43)
            result.append(dict(address=street+' '+','.join(p['numbers']),source=p['source'],width_m=round(width,2),facade_height_m=round(h,2),panels=F.count,confidence='address and historic facade description; height/ornaments modeled, not modern 1:1 scan'))
    return result
