"""Mumbling syllables: five vowels in four timbres, 8-bit flavour. voice.py -> art/audio/voice/<timbre><vowel>.wav"""
import numpy as np, wave
R=22050
V={'a':(730,1090),'e':(530,1840),'i':(300,2250),'o':(570,840),'u':(320,800)}
T={'m':(135,1.0,.0),'f':(235,1.17,.0),'r':(105,.94,.35),'k':(300,1.3,.0)}      # pitch, formant scale, roughness
rng=np.random.default_rng(3)
for t,(f0,fs,rough) in T.items():
    for v,(f1,f2) in V.items():
        n=int(R*.085); x=np.arange(n)/R
        f=f0*(1.10-.9*x)*(1+rough*.25*np.sin(2*np.pi*31*x)); ph=np.cumsum(f)/R%1
        s=np.where(ph<.28,1.,-.38)+rough*.35*rng.standard_normal(n)
        out=np.zeros(n)
        for fr,bw,g in((f1*fs,110,1.),(f2*fs,150,.55),(2700*fs,220,.18)):
            r=np.exp(-np.pi*bw/R); a1=2*r*np.cos(2*np.pi*fr/R); a2=-r*r; y1=y2=0.
            for i in range(n):
                y=s[i]*(1-r)+a1*y1+a2*y2; out[i]+=g*y; y2=y1; y1=y
        env=np.minimum(1,x/.006)*np.minimum(1,(x[-1]-x)/.030); out*=env; out/=abs(out).max()
        out=np.round(out*30)/30*.62                                  # crunchy steps
        w=wave.open(f'art/audio/voice/{t}{v}.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((out*32767).astype('<i2').tobytes()); w.close()
