import numpy as np, wave,pathlib
out=pathlib.Path('unreal/Data/Audio');out.mkdir(parents=True,exist_ok=True)
sr=24000;rng=np.random.default_rng(42)
def save(name,a):
    a=np.asarray(a);a=np.clip(a,-1,1)
    with wave.open(str(out/(name+'.wav')),'wb') as f:f.setnchannels(1);f.setsampwidth(2);f.setframerate(sr);f.writeframes(np.asarray(a*32767,dtype='<i2').tobytes())
def noise(t,window=13):
    n=rng.normal(size=len(t));return np.convolve(n,np.ones(window)/window,mode='same')
t=np.arange(sr*4)/sr
# Integer-frequency loop components avoid periodic phase clicks; fade broadband boundaries.
engine=(np.sin(2*np.pi*36*t)+.38*np.sin(2*np.pi*72*t)+.2*np.sin(2*np.pi*108*t))*0.16
save('engine',engine+noise(t,9)*.08*np.sin(np.pi*t/4)**2)
save('wind',noise(t,190)*.8*np.sin(np.pi*t/4)**2)
save('rain',noise(t,5)*.24*np.sin(np.pi*t/4)**2)
for name,w,h in [('step_asphalt',8,.55),('step_grass',25,.50),('step_cobbles',4,.65),('step_gravel',3,.52)]:
    t=np.arange(int(sr*.19))/sr;save(name,noise(t,w)*h*np.exp(-t*24)*np.minimum(1,t*180))
t=np.arange(sr*2)/sr;save('bird',np.sin(2*np.pi*(1700*t+80*np.sin(t*7)))*.10*np.maximum(0,np.sin(6*np.pi*t))**12*np.sin(np.pi*t/2)**2)
