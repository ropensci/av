# Demo audio

`demo-audio.mp3` contains two synthesized sine sweeps. The generated audio
is distributed under the same MIT license as av.

Generate the 30-second, stereo 44.1 kHz sample with FFmpeg and libmp3lame.

```sh
ffmpeg -f lavfi -i 'aevalsrc=0.16*sin(2*PI*(220*t+2*t*t))+0.05*sin(2*PI*660*t)|0.16*sin(2*PI*(330*t+3*t*t))+0.05*sin(2*PI*880*t):s=44100:d=30' \
  -af 'afade=t=in:d=0.15,afade=t=out:st=29.85:d=0.15' \
  -c:a libmp3lame -b:a 192k -map_metadata -1 demo-audio.mp3
```
