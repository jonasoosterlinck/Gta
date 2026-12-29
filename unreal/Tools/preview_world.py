"""Generate cartographic diagnostics, not a game screenshot."""
import pathlib,gzip,json,sys
import rasterio,numpy as np
from PIL import Image,ImageDraw,ImageFont
from fetch_geo import BBOX
P=pathlib.Path('unreal/Data/raw');O=pathlib.Path('unreal/Reports/map-2026-12-29.jpg')
N=1120;left=50;top=105
with rasterio.open(P/'dtm.tif') as ds:
    z=ds.read(1,out_shape=(N,N),resampling=rasterio.enums.Resampling.bilinear)
gy,gx=np.gradient(z);shade=np.clip(.88+(.18*gx-.24*gy),.63,1.1);v=np.clip((z-5.61)/25.08,0,1)
a=np.stack((85+v*60,111+v*32,76+v*12),axis=2)*shade[:,:,None]
canvas=Image.new('RGB',(N+100,N+195),(20,28,33));canvas.paste(Image.fromarray(np.uint8(a)),(left,top));d=ImageDraw.Draw(canvas)
def pixel(p):return (left+(p[0]-BBOX[0])/3800*N,top+(BBOX[3]-p[1])/3800*N)
def polygons(g):
    if g['type']=='Polygon':yield g['coordinates']
    if g['type']=='MultiPolygon':yield from g['coordinates']
for layer,color in [('WTZ',(49,104,144)),('WBN',(155,158,153)),('GBG',(216,190,154))]:
    fs=json.load(gzip.open(P/(layer+'.json.gz')))['features']
    for f in fs:
        if not f['geometry']:continue
        for p in polygons(f['geometry']):
            d.polygon([pixel(q) for q in p[0]],fill=color)
# Crop features extending beyond the WFS query extent before adding the frame.
map_area=canvas.crop((left,top,left+N,top+N));canvas=Image.new('RGB',(N+100,N+195),(20,28,33));canvas.paste(map_area,(left,top));d=ImageDraw.Draw(canvas)
# Actual data extent and V11 border.
d.rectangle((left,top,left+N,top+N),outline=(225,232,231),width=2)
a,b=pixel((125540,182400)),pixel((128340,179600))
for i in range(0,int(b[0]-a[0]),18):
    for yy in (a[1],b[1]):d.line((a[0]+i,yy,min(a[0]+i+10,b[0]),yy),fill=(255,209,116),width=3)
for i in range(0,int(b[1]-a[1]),18):
    for xx in (a[0],b[0]):d.line((xx,a[1]+i,xx,min(a[1]+i+10,b[1])),fill=(255,209,116),width=3)
font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
f=lambda s:ImageFont.truetype(font,s)
d.text((left,23),'AALST DISTRICT  |  3,8 × 3,8 km',font=ImageFont.truetype(bold,30),fill=(244,246,247))
d.text((left,64),'GRB-voetafdrukken + werkelijk LiDAR-reliëf • Lambert 72 • 29-12-2026',font=f(19),fill=(171,189,193))
for name,p in [('Grote Markt',(126810,180950)),('Stadspark',(127410,179930))]:
    x,y=pixel(p);d.ellipse((x-6,y-6,x+6,y+6),fill=(255,220,110),outline=(20,28,33),width=2);d.text((x+10,y-12),name,font=f(17),fill=(255,240,184),stroke_width=2,stroke_fill=(25,32,31))
y=top+N+15
for x,c,label in [(left,(216,190,154),'Gebouwen'),(left+210,(155,158,153),'Wegen'),(left+380,(49,104,144),'Water'),(left+540,(255,209,116),'V11-grens')]:
    d.rectangle((x,y+3,x+25,y+18),fill=c);d.text((x+33,y),label,font=f(17),fill=(220,230,232))
d.text((left,y+35),'Datakaart, geen Unreal-screenshot · hoogte 5,61–30,69 m TAW · Digitaal Vlaanderen',font=f(16),fill=(171,189,193));canvas.save(O,quality=84,optimize=True)
