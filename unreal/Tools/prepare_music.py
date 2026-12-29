"""Decode the original soundtrack, crossfade its loop seam and verify PCM export."""
import hashlib, json, pathlib, subprocess, shutil, wave, numpy as np
root=pathlib.Path(__file__).resolve().parents[1]
src=root/'Data/Music/aalst_day.opus'
out=root/'Data/Audio/music_day.wav'
out.parent.mkdir(parents=True,exist_ok=True)
sr=48000
ffmpeg=shutil.which('ffmpeg')
if not ffmpeg:
    import imageio_ffmpeg
    ffmpeg=imageio_ffmpeg.get_ffmpeg_exe()
raw=subprocess.check_output([ffmpeg,'-v','error','-i',str(src),'-f','s16le','-ac','2','-ar',str(sr),'-'])
pcm=np.frombuffer(raw,dtype='<i2').reshape(-1,2).astype(np.float32)/32768
assert 89.9 < len(pcm)/sr < 90.1
n=sr*2
# Wrap crossfade: begin with blend of the tail and head, followed by the uninterrupted middle.
w=np.linspace(0,1,n,dtype=np.float32)[:,None]
loop=np.concatenate([pcm[-n:]*(1-w)+pcm[:n]*w,pcm[n:-n]])
# A seam of one sample interval compares the last middle sample and first tail sample.
loop=np.clip(loop,-.98,.98)
outpcm=np.round(loop*32767).astype('<i2')
with wave.open(str(out),'wb') as f:
    f.setnchannels(2);f.setsampwidth(2);f.setframerate(sr);f.writeframes(outpcm.tobytes())
with wave.open(str(out),'rb') as f:
    assert f.getnchannels()==2 and f.getsampwidth()==2 and f.getframerate()==sr and f.getnframes()==len(loop)
peak=float(np.max(np.abs(loop)));rms=float(np.sqrt(np.mean(loop**2)))
seam=float(np.max(np.abs(loop[0]-loop[-1])))
assert .05<peak<1 and .005<rms<.6 and seam<.1
report=dict(source='Original Sound-generated instrumental (not an existing song)',source_sha256=hashlib.sha256(src.read_bytes()).hexdigest(),duration_seconds=len(loop)/sr,channels=2,sample_rate=sr,peak_dbfs=20*np.log10(peak),rms_dbfs=20*np.log10(rms),seam_delta=seam,compressed_bytes=src.stat().st_size,pcm_bytes=out.stat().st_size,validation='PASS',ue_playback='NOT RUN')
(root/'Content/WorldData').mkdir(parents=True,exist_ok=True)
(root/'Content/WorldData/music-report.json').write_text(json.dumps(report,indent=2))
print(json.dumps(report,indent=2))
