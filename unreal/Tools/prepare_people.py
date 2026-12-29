"""Package original V11 CC0-based people into self-contained GLBs for Unreal import.
Run existing V11 generation first; no protected assets fetched by this script.
"""
import json,pathlib,struct
ROOT=pathlib.Path('.')
def pack(p,out):
    data=p.read_bytes()
    magic,version,length=struct.unpack_from('<III',data);assert magic==0x46546c67 and version==2 and length==len(data)
    n,kind=struct.unpack_from('<II',data,12);assert kind==0x4e4f534a
    j=json.loads(data[20:20+n]);sz,kind=struct.unpack_from('<II',data,20+n);assert kind==0x004e4942
    buf=bytearray(data[28+n:28+n+sz]);assert j['skins'] and j['animations']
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
    out.write_bytes(packed);return dict(file=out.name,joints=len(j['skins'][0]['joints']),clips=names,embedded_textures=len(j['images']),bytes=len(packed))
if __name__=='__main__':
    out=ROOT/'unreal/Data/People';out.mkdir(parents=True,exist_ok=True)
    files=sorted((ROOT/'assets/people').glob('citizen*.glb'))
    if len(files)!=6:raise RuntimeError('Expected six original V11 models; generate them first.')
    result=[pack(p,out/p.name) for p in files]
    (out/'report.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
