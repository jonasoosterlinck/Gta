"""Original seamless material maps, physically inspired and not copied photographs."""
import math,os,pathlib,numpy as np
from PIL import Image,ImageDraw,ImageFilter
out=pathlib.Path('unreal/Data/Surfaces');out.mkdir(parents=True,exist_ok=True)
N=int(os.environ.get('AALST_SURFACE_SIZE','2048'));assert N in (512,1024,2048,4096);rng=np.random.default_rng(108)
def grain(scale):
    a=Image.fromarray(np.uint8(rng.random((scale,scale))*255));return np.asarray(a.resize((N,N),Image.Resampling.BICUBIC),float)/255-.5
large=grain(16);fine=grain(N//2);micro=grain(N)
def save(name,h):
    h=np.clip(h,0,1);a=np.uint8(np.clip(h*.8+.28,0,1)*255)
    Image.fromarray(np.repeat(a[:,:,None],3,axis=2)).save(out/(name+'.png'))
    dx=(np.roll(h,-1,1)-np.roll(h,1,1))*2;dy=(np.roll(h,-1,0)-np.roll(h,1,0))*2
    normal=np.stack([-dx,-dy,np.ones_like(h)],axis=2);normal/=np.linalg.norm(normal,axis=2)[...,None]
    Image.fromarray(np.uint8((normal*.5+.5)*255)).save(out/(name+'_normal.png'))
def blocks(name,cols,rows,rounded=False):
    im=Image.new('L',(N,N),65);d=ImageDraw.Draw(im);w=N/cols;h=N/rows
    for j in range(rows):
        for i in range(-1,cols+1):
            x=i*w+(w*.5 if j%2 else 0);y=j*h;v=int(rng.integers(145,218));g=max(2,N//256);p=(int(x+g),int(y+g),int(x+w-g),int(y+h-g))
            if rounded:d.rounded_rectangle(p,radius=max(5,N//102),fill=v)
            else:d.rectangle(p,fill=v)
    save(name,np.asarray(im,float)/255+fine*.045+micro*.07)
save('grass',.6+large*.25+fine*.25+micro*.12)
save('asphalt',.60+large*.09+fine*.20+micro*.17)
save('gravel',.61+fine*.45+micro*.32)
save('plaster',.68+large*.09+fine*.06+micro*.05)
save('metal',.72+large*.04+fine*.035+micro*.025)
# Original V11-style subtle longitudinal timber grain, for doors and shutters.
wood=np.repeat(grain(32)[:1,:],N,axis=0);save('wood',.66+wood*.18+large*.05+fine*.035)
blocks('brick',8,14);blocks('cobbles',8,8,True);blocks('paving',6,6);blocks('roof',9,16)
# Separate 2m repeat: broad rectangular concrete slabs, tight granite joints,
# and smaller warm setts. Real geometric curb height is handled by the mesh.
def street_blocks(name,cols,rows,base,grout,stagger=False):
    im=Image.new('L',(N,N),grout);d=ImageDraw.Draw(im);w=N/cols;h=N/rows
    for j in range(rows):
        for i in range(-1,cols+1):
            x=i*w+(w*.5 if stagger and j%2 else 0);y=j*h
            g=max(2,N//145);v=int(np.clip(base+rng.integers(-12,13),0,255))
            d.rectangle((int(x+g),int(y+g),int(x+w-g),int(y+h-g)),fill=v)
    h=np.asarray(im,float)/255+fine*.045+micro*.035
    save(name,h)
    # Albedo has its own material tone and high-contrast narrow mortar joints.
    al=np.clip(np.asarray(im,dtype=float)*.94+fine*12+micro*9,0,255)
    tint=(1.,.98,.93) if name=='sidewalk_slab' else (.88,.84,.79) if name=='parking_setts' else (1.,.99,.96)
    Image.fromarray(np.uint8(np.clip(al[:,:,None]*np.array(tint),0,255))).save(out/(name+'.png'))
street_blocks('sidewalk_slab',4,7,210,47,True)
street_blocks('curbstone',2,1,187,78,False)
street_blocks('parking_setts',12,10,170,54,True)
Image.new('RGB',(4,4),'white').save(out/'white.png');Image.new('RGB',(4,4),(128,128,255)).save(out/'flat_normal.png')

