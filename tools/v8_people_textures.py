from pathlib import Path
import numpy as np
import os
from PIL import Image
O=Path(__file__).resolve().parents[1]/'assets/materials'; rng=np.random.default_rng(1408);N=int(os.environ.get("AALST_PEOPLE_TEXTURE","1024"))
y,x=np.mgrid[0:N,0:N].astype(np.float32)/N
# Visible twill warp and weft, subtle denim heather with garment UVs.
grain=rng.normal(0,.026,(N,N)); diagonal=np.sin((x*255+y*125)*2*np.pi)*.04
weave=np.sin(x*286*2*np.pi)*np.sin(y*185*2*np.pi)*.018
h=diagonal+weave+grain*.30
c=np.clip(.76+grain+diagonal+weave,0,1)
Image.fromarray(np.uint8(np.dstack((c*.97,c,c*1.03))*255)).save(O/'denim.jpg',quality=94)
dx=(np.roll(h,-1,1)-np.roll(h,1,1))*2.5;dy=(np.roll(h,-1,0)-np.roll(h,1,0))*2.5;no=np.dstack((-dx,-dy,np.ones_like(h)));no/=np.linalg.norm(no,axis=2,keepdims=True)
Image.fromarray(np.uint8((no*.5+.5)*255)).save(O/'denim_n.jpg',quality=94)
skin=np.clip(.90+rng.normal(0,.014,(N,N))+.025*np.sin(x*60)*np.sin(y*75),.7,1)
Image.fromarray(np.uint8(np.dstack((skin,np.minimum(skin*.99,1),skin*.97))*255)).save(O/'skin.jpg',quality=91)
# Skin micro-relief from same noise; original procedural pore map, no external photo.
pore=rng.normal(0,.009,(N,N)).astype(np.float32)
dx=(np.roll(pore,-1,1)-np.roll(pore,1,1))*2.2;dy=(np.roll(pore,-1,0)-np.roll(pore,1,0))*2.2
nor=np.dstack((-dx,-dy,np.ones_like(pore)));nor/=np.linalg.norm(nor,axis=2,keepdims=True)
Image.fromarray(np.uint8((nor*.5+.5)*255)).save(O/"skin_n.jpg",quality=96)
hair=np.clip(.70+.07*np.sin((x*184+y*16+np.sin(y*8)*2)*2*np.pi)+rng.normal(0,.03,(N,N)),.4,.95)
Image.fromarray(np.uint8(np.dstack((hair,hair*.96,hair*.90))*255)).save(O/'hair.jpg',quality=94)

