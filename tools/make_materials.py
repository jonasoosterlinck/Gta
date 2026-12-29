"""Generate original seamless material maps for Aalst District. Requires numpy and Pillow."""
from pathlib import Path
import numpy as np
import os
from PIL import Image, ImageFilter
N=int(os.environ.get("AALST_MATERIAL_SIZE","1024"))
OUT=Path(__file__).resolve().parents[1]/"assets"/"materials"
OUT.mkdir(exist_ok=True)
rng=np.random.default_rng(832791)
Y,X=np.mgrid[0:N,0:N].astype(np.float32)/N
def noise(res):
    a=rng.random((res,res),dtype=np.float32)
    a=np.pad(a,1,mode="wrap")
    im=Image.fromarray(np.uint8(a*255)).resize((N+2*N//res,N+2*N//res),Image.Resampling.BICUBIC)
    m=np.asarray(im,dtype=np.float32)[N//res:N//res+N,N//res:N//res+N]/255
    return m
n1=noise(16); n2=noise(64); n3=noise(256); n4=rng.random((N,N),dtype=np.float32)
detail=(n1-.5)*.11+(n2-.5)*.10+(n3-.5)*.07+(n4-.5)*.065
def grid(nx,ny,gap=.035,stagger=True,shape=4,warp=.015):
    yy=Y*ny+(n2-.5)*warp
    row=np.floor(yy).astype(int)
    xx=X*nx+(row%2)*.5*stagger+(n2-.5)*warp
    col=np.floor(xx).astype(int)
    fx=xx-np.floor(xx); fy=yy-np.floor(yy)
    # Rounded edges and imperfect mortar lines.
    dx=np.abs(fx-.5);dy=np.abs(fy-.5)
    sdf=(np.power(dx,shape)+np.power(dy,shape))**(1/shape)
    face=np.clip((.5-gap-sdf)*39,0,1)
    ids=(col%nx)+(row%ny)*nx
    variation=rng.uniform(-.13,.13,nx*ny)[ids]
    return face,variation,fx,fy
def save(name,base,height):
    base=np.clip(base,0,1)
    if base.ndim==2: base=np.repeat(base[:,:,None],3,axis=2)
    Image.fromarray(np.uint8(base*255)).save(OUT/(name+'.jpg'),quality=87,optimize=True,subsampling=0)
    # Wrapped finite differences keep normal map repeat seamless.
    hx=(np.roll(height,-1,axis=1)-np.roll(height,1,axis=1))*3.8
    hy=(np.roll(height,-1,axis=0)-np.roll(height,1,axis=0))*3.8
    normals=np.dstack((-hx,-hy,np.ones_like(hx)))
    normals/=np.linalg.norm(normals,axis=-1,keepdims=True)
    Image.fromarray(np.uint8(np.clip(normals*.5+.5,0,1)*255)).save(OUT/(name+'_n.jpg'),quality=87,optimize=True,subsampling=0)
def block(name,nx,ny,gap,base,mortar,shape=5,warp=.02):
    f,v,fx,fy=grid(nx,ny,gap,True,shape,warp)
    lit=base+v+detail + .03*np.sin(fx*17+fy*13)
    h=f*(.48+(n2-.5)*.16+(n3-.5)*.07)+detail*.22
    c=np.asarray([1.0,.98,.95])[None,None,:]*(mortar+(lit-mortar)*f)[:,:,None]
    save(name,c,h)
block('brick',8,20,.018,.82,.52,10,.065)
block('limestone',5,9,.012,.89,.65,13,.065)
block('flagstone',4,5,.018,.83,.37,9,.04)
block('cobble',11,13,.025,.78,.47,7,.23)
# Interleaving slate courses: subtle tile overlaps, horizontal striations.
f,v,fx,fy=grid(6,14,.019,True,12,.025)
c=(.47+.28*f+v+detail+.06*fy)*np.ones_like(X)
h=f*(.15+.34*fy)+detail*.17
save('slate',c,h)
save('asphalt',.70+detail*.85+(n4-.5)*.10,.18+detail*.48)
grain=np.sin((X*64+np.sin(Y*17)*.9+n1*.5)*np.pi*2)*.038
save('wood',.76+grain+detail+(n2-.5)*.1,.10+grain*.55+detail*.17)
save('bark',.63+grain*2+detail+(n2-.5)*.17,.23+grain*2+detail*.8)
save('foliage',.76+detail*1.6+(n2-.5)*.19,.25+detail*1.2)
save('fabric',.85+detail*.5+np.sin(X*180*2*np.pi)*.018+np.sin(Y*180*2*np.pi)*.018,.14+detail*.3)
save('ground',.67+detail*1.7+(n2-.5)*.10,.22+detail*.8)
print('material maps:', len(list(OUT.glob('*.jpg'))), 'total bytes', sum(p.stat().st_size for p in OUT.glob('*.jpg')))

# Horizon-aware panoramic clouds over the procedural blue sky.
W,H=2048,1024
def pano_noise(xres,yres):
    a=rng.random((yres,xres),dtype=np.float32)
    a=np.concatenate([a[:,-1:],a,a[:,:1]],axis=1)
    im=Image.fromarray(np.uint8(a*255)).resize((W+2*W//xres,H),Image.Resampling.BICUBIC)
    return np.asarray(im,dtype=np.float32)[:,W//xres:W//xres+W]/255
cloud=.46*pano_noise(16,8)+.26*pano_noise(32,16)+.16*pano_noise(64,32)+.08*pano_noise(128,64)+.04*pano_noise(256,128)
lat=1-np.arange(H,dtype=np.float32)[:,None]/(H/2)
fade=np.clip(lat*5,0,1)*np.clip((1.05-lat)*5,0,1)
a=np.clip((cloud-.51)*5.5,0,1)*fade
a=a*a*(3-2*a)
bright=(.30+.55*np.clip((cloud-.55)*4,0,1))*a
sky=np.dstack((bright,bright*.98,bright*.96))
Image.fromarray(np.uint8(np.clip(sky,0,1)*255)).save(OUT/'clouds.jpg',quality=90,optimize=True)
