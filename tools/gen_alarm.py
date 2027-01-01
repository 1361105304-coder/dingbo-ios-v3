"""Generate a non-musical, original pulse alarm (no system ringtone assets)."""
import math, struct, wave
from pathlib import Path
rate=22050
out=Path(__file__).resolve().parents[1]/'ios/DingBo/Resources'
# Three short bursts of a single frequency-modulated alarm per two-second cycle.
# Fade each burst to avoid clipping/clicking; 24 seconds meets notification sound duration limit.
def render(path,length):
    buf=bytearray()
    for i in range(round(length*rate)):
        t=i/rate; cycle=t%2.0
        local=next((cycle-start for start in (0.0,.42,.84) if start<=cycle<start+.30),None)
        if local is None: sample=0
        else:
            envelope=min(1,local/.018,(.30-local)/.025)
            phase=2*math.pi*(950*local+420*local*local)
            sample=.77*envelope*(.77*math.sin(phase)+.19*math.sin(2*phase)+.04*math.sin(3*phase))
        buf.extend(struct.pack('<h',round(32767*sample)))
    with wave.open(str(path),'wb') as w:
        w.setparams((1,2,rate,0,'NONE','not compressed'));w.writeframes(buf)
render(out/'DingBoAlert.wav',24)
render(out/'DingBoPreview.wav',4)
