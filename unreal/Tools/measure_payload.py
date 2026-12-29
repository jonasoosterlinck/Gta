"""Measure actual uncooked file sizes, not RAM/VRAM or a packaged Windows build."""
import json,pathlib
root=pathlib.Path(__file__).resolve().parents[1]
def size(path):
    fs=[f for f in path.rglob('*') if f.is_file() and f.name!='payload-report.json']
    return {'files':len(fs),'bytes':sum(f.stat().st_size for f in fs)}
r={k:size(root/v) for k,v in {'world':'Content/WorldData','source':'Source','surface_maps':'Data/Surfaces','audio_pcm':'Data/Audio','compressed_music':'Data/Music','characters_local':'Data/People'}.items()}
r['surface_resolution']=__import__('PIL.Image',fromlist=['Image']).open(root/'Data/Surfaces/asphalt.png').size
r['package_bytes']=None;r['runtime_ram_bytes']=None;r['runtime_vram_bytes']=None
(root/'Content/WorldData/payload-report.json').write_text(json.dumps(r,indent=2))
print(json.dumps(r,indent=2))
