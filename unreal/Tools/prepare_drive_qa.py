"""Choose test routes at real geographic features, not a fictional calibration level."""
import argparse,pathlib,json,math
from shapely.geometry import LineString,Point
from shapely.ops import unary_union
from shapely import prepare
from compile_world import read_layer,parts,Terrain,E0,N0
def generate(raw,world):
    t=Terrain(raw/'dtm.tif');road=unary_union([g for _,g in read_layer(raw,'WBN')]);building=unary_union([g for _,g in read_layer(raw,'GBG')]);water=unary_union([g for _,g in read_layer(raw,'WTZ')]);prepare(road);prepare(building);prepare(water)
    scenarios=[]
    def record(kind,id,a,b,note):
        ln=LineString([a,b])
        if ln.length<2 or building.intersection(ln.buffer(1.05)).area>.2:return False
        for speed in (5,22):
          for wet in (False,True):
            scenarios.append(dict(kind=kind,source_id=id,speed_kmh=speed,wet=wet,start=[round(a.x-E0,2),round(N0-a.y,2),round(t.z(a.x,a.y),2)],end=[round(b.x-E0,2),round(N0-b.y,2),round(t.z(b.x,b.y),2)],length_m=round(ln.length,2),note=note))
        return True
    for layer,keyword,kind,dist in [('WLI','verhoogde boord','curb',4),('WTI','verkeersplateau','bump',6),('WGO','grens onverharde','paved_to_unpaved',5)]:
        done=False
        for f,g in read_layer(raw,layer):
            if keyword not in f['properties'].get('LBLTYPE',''):continue
            for line in parts(g,'LineString'):
                if line.length<2:continue
                q=line.interpolate(.5,normalized=True);u=line.interpolate(.42,normalized=True);v=line.interpolate(.58,normalized=True);dx,dy=v.x-u.x,v.y-u.y;norm=math.hypot(dx,dy)
                if norm<.1:continue
                a,b=Point(q.x-dy/norm*dist,q.y+dx/norm*dist),Point(q.x+dy/norm*dist,q.y-dx/norm*dist)
                if water.intersects(LineString([a,b])) or (not road.covers(a) and not road.covers(b)):continue
                if kind=='bump' and not road.covers(LineString([a,b])):continue
                if kind=='paved_to_unpaved' and road.covers(a)==road.covers(b):continue
                if not road.covers(a):a,b=b,a
                if abs(t.z(a.x,a.y)-t.z(b.x,b.y))>1.5:continue
                if record(kind,f['id'],a,b,'Measured boundary/plateau; size and curb geometry modeled.'):done=True;break
            if done:break
        assert done,kind
    done=False
    for f,g in read_layer(raw,'TRN'):
        if 'onverhard' not in f['properties'].get('LBLBDMBD',''):continue
        p=g.representative_point()
        for angle in range(0,360,45):
            a=Point(p.x-math.cos(math.radians(angle))*7,p.y-math.sin(math.radians(angle))*7);b=Point(p.x+math.cos(math.radians(angle))*7,p.y+math.sin(math.radians(angle))*7)
            if g.covers(LineString([a,b]).buffer(1.2)) and not water.intersects(LineString([a,b])) and record('grass',f['id'],a,b,'Measured unpaved terrain; grass material is interpreted.'):
                done=True;break
        if done:break
    if not done:
        # A proxy for unclassified grass outside measured road and buildings. Label explicitly.
        for f,g in read_layer(raw,'WGO'):
            if 'onverharde' not in f['properties'].get('LBLTYPE',''):continue
            c=g.representative_point();a=Point(c.x+4,c.y);b=Point(c.x+12,c.y)
            l=LineString([a,b])
            if not road.intersects(l.buffer(1)) and not water.intersects(l.buffer(1)) and record('grass',f['id'],a,b,'Unclassified unpaved grass proxy near measured road boundary.'):done=True;break
    assert done,'grass'
    routes=json.loads((world/'routes.json').read_text())
    for r in routes:
        if r['max_grade']<.06 or r['max_grade']>.16 or r['length']<15 or 'wandel' in str(r['type']):continue
        pts=r['points'];found=False
        for i in range(len(pts)-2):
            for j in range(i+2,min(i+5,len(pts))):
                a=Point(E0+pts[i][0],N0-pts[i][1]);b=Point(E0+pts[j][0],N0-pts[j][1]);grade=abs(t.z(a.x,a.y)-t.z(b.x,b.y))/max(a.distance(b),.1)
                if .05<grade<.16 and road.covers(LineString([a,b])) and record('slope',r['id'],a,b,f'Real DTM road grade {grade*100:.1f}%.'):found=True;break
            if found:break
        if found:break
    for r in routes:
        if r['id']!='Wegsegment.1599079':continue
        ps=r['points'];a=Point(E0+ps[0][0],N0-ps[0][1]);b=Point(E0+ps[-1][0],N0-ps[-1][1])
        if record('bridge',r['id'],a,b,'Denderstraat: GRB bridge footprint and DSM-derived deck; exact deck survey pending.'):break
    kinds={r['kind'] for r in scenarios};assert kinds=={'curb','bump','paved_to_unpaved','grass','slope','bridge'},kinds
    (world/'drive-qa.json').write_text(json.dumps(scenarios,indent=2));print(json.dumps(dict(scenarios=len(scenarios),surfaces=sorted(kinds),speeds=[5,22],weather=['dry','wet'],status='geographic scenarios generated; actual vehicle tests require Unreal'),indent=2))
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--raw',type=pathlib.Path,default=pathlib.Path('unreal/Data/raw'));p.add_argument('--world',type=pathlib.Path,default=pathlib.Path('unreal/Content/WorldData'));a=p.parse_args();generate(a.raw,a.world)
