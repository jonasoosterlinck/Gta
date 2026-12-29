"""Original 2K window/retail atlases, plaster and night-light masks.
No external photos, logos or protected game assets."""
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
import random, math
OUT=Path(__file__).resolve().parents[1]/'assets/materials'
OUT.mkdir(exist_ok=True)
rng=np.random.default_rng(20261230);R=random.Random(9300)
S=512;N=2048
def save(img,n):img.save(OUT/(n+'.jpg'),quality=90,subsampling=0,optimize=True)
def shade(base,top,bottom,seed):
 y=np.linspace(0,1,S)[:,None,None]
 col=np.array(top)[None,None,:]*(1-y)+np.array(bottom)[None,None,:]*y
 col=np.repeat(col,S,axis=1)
 noise=rng.normal(0,1.9,(S,S,1))
 return Image.fromarray(np.uint8(np.clip(col+noise,0,255)))
def make(kind):
 atlas=Image.new('RGB',(N,N));emit=Image.new('RGB',(N,N))
 for i in range(16):
  warm=i%4==0 or (kind=='shop' and i%3==0)
  top=(91,124,145) if not warm else (83,75,64)
  bot=(24,40,52) if not warm else (39,33,27)
  img=shade(None,top,bot,i)
  d=ImageDraw.Draw(img,'RGBA')
  # Layered distant interior: recessed back wall, ceiling, shelf geometry.
  d.rectangle((15,18,496,495),fill=(35,32,28,58))
  d.polygon([(17,20),(496,20),(448,104),(69,104)],fill=(175,155,126,60 if warm else 19))
  if kind=='shop':
   col=[(137,93,55),(85,125,108),(109,104,144),(167,147,94)][i%4]
   for j in range(3):
    y=180+j*99
    d.rectangle((25,y+76,487,y+84),fill=(166,147,112,135))
    for k in range(7):
     x=31+k*65+R.randint(-3,4);h=R.randint(28,66)
     c=tuple(max(0,min(255,a+R.randint(-28,28))) for a in col)
     d.rounded_rectangle((x,y+76-h,x+R.randint(29,48),y+76),radius=4,fill=c+(150,))
     d.rectangle((x+4,y+81-h,x+21,y+93-h),fill=(235,218,180,100))
   d.rectangle((25,110,487,144),fill=(42,56,57,180))
   # Layered ceiling spotlights, no fake text or trademarks.
   for j in range(4):
    x=62+j*125
    d.ellipse((x-13,75,x+13,86),fill=(245,203,139,145))
  else:
   if i%3==0 or i%3==1:
    curtain=[(191,176,154),(173,160,148),(136,143,147),(206,196,169)][i%4]
    width=R.randint(58,116)
    for k in range(0,width,4):
     tone=int(22*math.sin(k*.23))
     c=tuple(max(0,min(255,v+tone)) for v in curtain)
     d.rectangle((16+k,24,20+k,485),fill=c+(135,))
     d.rectangle((495-width+k,24,499-width+k,485),fill=c+(135,))
   if i%5==1:
    for y in range(22,490,14):d.line((19,y,493,y),fill=(205,201,187,78),width=4)
   if warm:
    d.ellipse((199,340,289,422),fill=(220,161,80,85))
    d.polygon([(190,351),(298,351),(273,277),(215,277)],fill=(237,196,136,135))
    d.rectangle((240,352,247,480),fill=(158,131,98,95))
  # Reflections of sky, streaks and opposing façades in glass.
  d.polygon([(10,25),(220,25),(505,299),(505,414)],fill=(179,210,226,40))
  d.polygon([(35,8),(100,8),(506,324),(506,376)],fill=(229,240,240,21))
  d.rectangle((0,0,S-1,S-1),outline=(24,27,29,220),width=13)
  d.rectangle((14,14,S-15,S-15),outline=(142,151,154,95),width=4)
  img=img.filter(ImageFilter.GaussianBlur(.9))
  x=(i%4)*S;y=(i//4)*S
  atlas.paste(img,(x,y))
  e=Image.new('RGB',(S,S),(0,0,0))
  if warm:
   ed=ImageDraw.Draw(e)
   ed.rectangle((17,17,495,495),fill=(95,62,28) if kind=='window' else (110,76,45))
   ed.rectangle((35,35,477,477),fill=(148,100,45) if kind=='window' else (166,125,77))
   ed.rectangle((15,15,497,497),outline=(0,0,0),width=12)
   e=e.filter(ImageFilter.GaussianBlur(12))
  emit.paste(e,(x,y))
 save(atlas,kind+'_atlas')
 save(emit,kind+'_emissive')
make('window');make('shop')
# Weathered lime plaster, original procedural mottling and subtle micro-normal.
RZ=1024
def noise(n):
 a=Image.fromarray(np.uint8(rng.random((n,n))*255)).resize((RZ,RZ),Image.Resampling.BICUBIC)
 return np.asarray(a,dtype=np.float32)/255
p1=noise(12);p2=noise(54);p3=noise(160)
rough=.81+(p1-.5)*.11+(p2-.5)*.075+(p3-.5)*.045+rng.normal(0,.012,(RZ,RZ))
rgb=np.dstack([rough,rough*.985,rough*.96]);save(Image.fromarray(np.uint8(np.clip(rgb,0,1)*255)),'plaster')
dx=np.roll(rough,-1,1)-np.roll(rough,1,1);dy=np.roll(rough,-1,0)-np.roll(rough,1,0)
n=np.dstack([-dx*2,-dy*2,np.ones_like(dx)]);n/=np.linalg.norm(n,axis=2,keepdims=True)
save(Image.fromarray(np.uint8((n*.5+.5)*255)),'plaster_n')
print('V4: original 2K façade/window/retail materials generated')
