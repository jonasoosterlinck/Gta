"""Extract CC0 MakeHuman skin textures for clothed citizen faces/hands; no other models reused."""
from pathlib import Path
import io,sys,zipfile,urllib.request,hashlib
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]; O=ROOT/'assets/materials';O.mkdir(exist_ok=True)
URL='https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip'
archive=Path(sys.argv[1]) if len(sys.argv)>1 else ROOT/'assets/people_source/mh_system_assets.zip'
if not archive.exists():
 print('Downloading official MakeHuman CC0 asset pack',flush=True)
 urllib.request.urlretrieve(URL,archive)
# The assets are from the fixed system pack, license CC0.
src={
 'skin_male_0':'skins/young_caucasian_male/young_lightskinned_male_diffuse.png',
 'skin_male_1':'skins/middleage_asian_male/middleage_lightskinned_male_diffuse2.png',
 'skin_male_2':'skins/young_african_male/young_darkskinned_male_diffuse.png',
 'skin_female_0':'skins/young_caucasian_female/young_lightskinned_female_diffuse.png',
 'skin_female_1':'skins/middleage_asian_female/middleage_lightskinned_female_diffuse2.png',
 'skin_female_2':'skins/young_african_female/young_darkskinned_female_diffuse.png',
}
with zipfile.ZipFile(archive) as z:
 for name,path in src.items():
  b=z.read(path);im=Image.open(io.BytesIO(b)).convert('RGB');print(name,im.size,hashlib.sha256(b).hexdigest(),flush=True)
  im.save(O/(name+'.jpg'),quality=96,subsampling=0)
# CC0 fitted garments and shoes. The proxy maps are used to transfer the shape and skeletal weights.
P=ROOT/'assets/people_source/pc_proxies';P.mkdir(exist_ok=True)
sets=['male_casualsuit01','male_casualsuit02','male_casualsuit03','female_casualsuit01','female_casualsuit02','female_sportsuit01','shoes01','shoes02','shoes03']
with zipfile.ZipFile(archive) as z:
 for name in sets:
  prefix='clothes/'+name+'/'
  for suffix in ['.obj','.mhclo']:
   (P/(name+suffix)).write_bytes(z.read(prefix+name+suffix))
  for suffix,tag in [('_diffuse.png','_col'),('_normal.png','_nor'),('_ao.png','_ao')]:
   file=prefix+name+suffix
   if file in z.namelist():
    Image.open(io.BytesIO(z.read(file))).convert('RGB').save(O/(name+tag+'.jpg'),quality=94,subsampling=0)
# Hair cards and alpha-masked strand textures from the same CC0 pack.
with zipfile.ZipFile(archive) as z:
 for name in ['short01','short02','afro01','bob02','ponytail01']:
  prefix='hair/'+name+'/'
  for suffix in ['.obj','.mhclo']:
   (P/(name+suffix)).write_bytes(z.read(prefix+name+suffix))
  tex=prefix+('afro_diffuse.png' if name=='afro01' else name+'_diffuse.png')
  (O/(name+'_col.png')).write_bytes(z.read(tex))
