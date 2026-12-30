"""Package original V11 CC0-based people into self-contained GLBs for Unreal import.
Run existing V11 generation first; no protected assets fetched by this script.
"""
import json,pathlib,struct
import numpy as np
ROOT=pathlib.Path('.')
def add_forward_marker(j,buf):
    # Source rig explicitly faces glTF -Z: forward is knee bend / nose direction.
    # Preserve Android GLBs: new bone exists only in PC packed copies.
    skin=j['skins'][0];root=skin['skeleton'];marker=len(j['nodes'])
    j['nodes'].append(dict(name='AalstForward',translation=[0,0,-1]))
    j['nodes'][root].setdefault('children',[]).append(marker)
    accessor=j['accessors'][skin['inverseBindMatrices']];view=j['bufferViews'][accessor['bufferView']]
    assert accessor['type']=='MAT4' and accessor['componentType']==5126 and accessor['count']==len(skin['joints']) and not view.get('byteStride')
    off=view.get('byteOffset',0)+accessor.get('byteOffset',0);old=bytes(buf[off:off+64*accessor['count']])
    # Column-major inverse bind matrix for the new node translated -1 on Z.
    matrix=struct.pack('<16f',1,0,0,0,0,1,0,0,0,0,1,0,0,0,1,1)
    buf.extend(b'\0'*((-len(buf))%4));v=len(j['bufferViews']);j['bufferViews'].append(dict(buffer=0,byteOffset=len(buf),byteLength=len(old)+64));buf.extend(old+matrix)
    skin['inverseBindMatrices']=len(j['accessors']);j['accessors'].append(dict(bufferView=v,componentType=5126,count=accessor['count']+1,type='MAT4'));skin['joints'].append(marker)
    # A constant animation channel prevents optimizers dropping the unweighted marker.
    buf.extend(b'\0'*((-len(buf))%4));v=len(j['bufferViews']);j['bufferViews'].append(dict(buffer=0,byteOffset=len(buf),byteLength=16));buf.extend(struct.pack('<4f',0,0,0,1))
    o=len(j['accessors']);j['accessors'].append(dict(bufferView=v,componentType=5126,count=1,type='VEC4'))
    buf.extend(b'\0'*((-len(buf))%4));v=len(j['bufferViews']);j['bufferViews'].append(dict(buffer=0,byteOffset=len(buf),byteLength=4));buf.extend(struct.pack('<f',0))
    t=len(j['accessors']);j['accessors'].append(dict(bufferView=v,componentType=5126,count=1,type='SCALAR',min=[0],max=[0]))
    for anim in j['animations']:
        index=len(anim['samplers']);anim['samplers'].append(dict(input=t,output=o,interpolation='STEP'));anim['channels'].append(dict(sampler=index,target=dict(node=marker,path='rotation')))

def measure_gait(j,buf):
    """Measure planted left foot travel from the original in-place animation.
    Speed is in cm/s; forward -Z means stance moves +Z. This checks the
    actual rig's FK, not the originally requested generator parameters.
    """
    def read(i):
        a=j['accessors'][i];v=j['bufferViews'][a['bufferView']]
        n={'SCALAR':1,'VEC3':3,'VEC4':4}[a['type']]
        assert a['componentType']==5126 and not v.get('byteStride')
        return np.frombuffer(buf,dtype='<f4',count=a['count']*n,offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,n).copy()
    def mul(a,b):
        x,y,z,w=a;X,Y,Z,W=b
        return np.array([w*X+x*W+y*Z-z*Y,w*Y-x*Z+y*W+z*X,w*Z+x*Y-y*X+z*W,w*W-x*X-y*Y-z*Z])
    def rot(q,v):
        q=q/max(np.linalg.norm(q),1e-9);u=q[:3]
        return v+2*np.cross(u,np.cross(u,v)+q[3]*v)
    nodes=j['nodes'];ids={n['name']:i for i,n in enumerate(nodes)};parents={c:i for i,n in enumerate(nodes) for c in n.get('children',[])}
    chain=[];i=ids['LFoot']
    while True:
        chain.insert(0,i)
        if i not in parents:break
        i=parents[i]
    out={}
    for name,p0,p1,lo,hi in [('Walk',.15,.51,60,200),('Run',.12,.36,150,420)]:
        anim=next(a for a in j['animations'] if a['name']==name)
        channels={}
        for c in anim['channels']:
            target=c['target'];sam=anim['samplers'][c['sampler']]
            channels[target['node'],target['path']]=(read(sam['input']).ravel(),read(sam['output']))
        times=channels[ids['LFoot'],'rotation'][0];positions=[]
        for k,t in enumerate(times):
            q=np.array([0.,0.,0.,1.]);v=np.zeros(3)
            for i in chain:
                tr=channels.get((i,'translation'));qr=channels.get((i,'rotation'))
                local_t=tr[1][k] if tr is not None else np.array(nodes[i].get('translation',[0,0,0]))
                local_q=qr[1][k] if qr is not None else np.array(nodes[i].get('rotation',[0,0,0,1]))
                v=v+rot(q,local_t);q=mul(q,local_q)
            positions.append(v)
        z=np.asarray(positions)[:,2];mid=(times[:-1]+times[1:])*.5/times[-1]
        speeds=np.diff(z)/np.diff(times)*100;speed=float(np.median(speeds[(mid>=p0)&(mid<=p1)]))
        if not lo<=speed<=hi:raise ValueError(f'{name} stance direction/speed invalid: {speed}')
        out[name.lower()+'_speed_cm']=round(speed,2)
    return out

def pack(p,out):
    data=p.read_bytes()
    magic,version,length=struct.unpack_from('<III',data);assert magic==0x46546c67 and version==2 and length==len(data)
    n,kind=struct.unpack_from('<II',data,12);assert kind==0x4e4f534a
    j=json.loads(data[20:20+n]);sz,kind=struct.unpack_from('<II',data,20+n);assert kind==0x004e4942
    buf=bytearray(data[28+n:28+n+sz]);assert j['skins'] and j['animations']
    gait=measure_gait(j,buf)
    add_forward_marker(j,buf)
    for img in j['images']:
        uri=img.pop('uri');texture=(p.parent/uri).resolve()
        if not texture.is_relative_to((ROOT/'assets/materials').resolve()):raise ValueError(uri)
        raw=texture.read_bytes()
        if raw.startswith(b'\x89PNG'):mime='image/png'
        elif raw.startswith(b'\xff\xd8'):mime='image/jpeg'
        else:raise ValueError(f'Unsupported texture: {texture}')
        buf.extend(b'\0'*((-len(buf))%4));view=len(j['bufferViews']);j['bufferViews'].append(dict(buffer=0,byteOffset=len(buf),byteLength=len(raw)));buf.extend(raw);img.update(bufferView=view,mimeType=mime)
    buf.extend(b'\0'*((-len(buf))%4));j['buffers'][0]['byteLength']=len(buf)
    for v in j['bufferViews']:assert v.get('byteOffset',0)+v['byteLength']<=len(buf)
    names=[a['name'] for a in j['animations']]
    assert set(['Idle','Walk','Run','Jump'])<=set(names)
    text=json.dumps(j,separators=(',',':')).encode();text+=b' '*((-len(text))%4)
    packed=struct.pack('<III',magic,2,28+len(text)+len(buf))+struct.pack('<II',len(text),0x4e4f534a)+text+struct.pack('<II',len(buf),0x004e4942)+buf
    out.write_bytes(packed);return dict(file=out.name,joints=len(j['skins'][0]['joints']),clips=names,forward_marker='AalstForward glTF -Z',**gait,embedded_textures=len(j['images']),bytes=len(packed))
if __name__=='__main__':
    out=ROOT/'unreal/Data/People';out.mkdir(parents=True,exist_ok=True)
    files=sorted((ROOT/'assets/people').glob('citizen*.glb'))
    if len(files)!=6:raise RuntimeError('Expected six original V11 models; generate them first.')
    result=[pack(p,out/p.name) for p in files]
    (out/'report.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
