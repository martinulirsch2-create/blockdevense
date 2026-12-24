import numpy as np, wave, sys
R=44100; rng=np.random.default_rng(4); out=sys.argv[1]
def band(n,lo,hi,slope=0.0):   # Rauschen im Band, periodisch (FFT) -> Schleife ohne Naht
    f=np.fft.rfftfreq(n,1/R); m=np.zeros(len(f)); k=(f>0)
    m[k]=1/(1+(lo/f[k])**4)/(1+(f[k]/hi)**4)*(np.maximum(f[k],20)/1000)**slope
    x=np.fft.irfft(m*np.exp(2j*np.pi*rng.random(len(f))),n); return x/x.std()
def slow(n,cyc,depth):
    t=np.arange(n)/n; s=sum(np.sin(2*np.pi*(c*t+rng.random()))/len(cyc)**.5 for c in cyc); return 1+depth*s
def save(name,x,peak):
    x=x/np.abs(x).max()*peak; w=wave.open(out+'/'+name,'wb'); w.setparams((1,2,R,0,'NONE','')); w.writeframes((x*32767).astype('<i2').tobytes()); w.close(); print(name,len(x)/R, round(float(x.std()),3))
n=R*9
r=band(n,500,9000,-.35)*slow(n,[1,3,5],.08)+.35*band(n,120,600)*slow(n,[2,3],.15)
dr=np.zeros(n)
for i in rng.integers(0,n,2600):   # einzelne Tropfen
    l=int(R*rng.uniform(.002,.009)); t=np.arange(l)/R; g=np.sin(2*np.pi*rng.uniform(900,4200)*t)*np.exp(-t*rng.uniform(500,1100))*rng.uniform(.4,3.0)
    dr[(i+np.arange(l))%n]+=g
save('rain_loop.wav',r+dr*1.1,.55)
n=R*14
w=band(n,90,420,-.3)*np.maximum(slow(n,[1,2,3,5],.33),.1)**1.6
for f0 in (430,610,820):   # Pfeifen in den Böen
    w+=.28*band(n,f0*.93,f0*1.07)*np.maximum(slow(n,[2,3,5,7],.5)-.7,0)**1.5
save('wind_loop.wav',w,.5)
for k in range(2):   # nah: Knall und Grollen
    n=int(R*4.5); t=np.arange(n)/R
    x=band(n,150,9000,-.25)*np.exp(-t*16)*2.6
    for q in range(9):
        d=rng.uniform(.03,.7); x+=band(n,120,3500,-.4)*np.where(t>d,np.exp(-(t-d)*rng.uniform(9,24)),0)*rng.uniform(.3,1.3)
    x+=band(n,28,170,-.6)*(1-np.exp(-t*14))*np.exp(-t*1.1)*1.7
    save(f'thunder_{k}.wav',np.tanh(x*.5)*np.minimum(1,(n/R-t)*3),.92)
for k in range(3):   # fern: rollendes Grollen
    n=int(R*rng.uniform(5.5,7.5)); t=np.arange(n)/R; T=n/R; e=np.zeros(n)
    for q in range(8):
        d=rng.uniform(0,T*.55); e+=np.where(t>d,(1-np.exp(-(t-d)*7))*np.exp(-(t-d)*rng.uniform(1.2,2.6)),0)*rng.uniform(.3,1)
    save(f'thunder_far_{k}.wav',band(n,30,150+60*k,-.7)*e*np.minimum(1,(T-t)*1.2)*np.minimum(1,t*6),.8)
