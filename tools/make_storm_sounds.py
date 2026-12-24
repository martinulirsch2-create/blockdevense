import numpy as np, wave, sys   # Aufruf: python make_storm_sounds.py ZIELORDNER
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
n=R*21; t=np.arange(n)/R   # Brandung: drei Wellen je Schleife, anrollen und zurücklaufen
s=.12*band(n,200,3000,-.4)
for d,g in ((1.0,1.0),(8.3,.75),(14.9,.9)):
    u=(t-d)%21; e=np.where(u<7,np.minimum(1,u/2.0)**2*np.exp(-np.maximum(u-2.0,0)*.75),0)
    s+=g*(e*band(n,110,2600,-.45)+.55*np.where(u<8,np.clip((u-2.2)/1.2,0,1)*np.exp(-np.maximum(u-3.4,0)*.8),0)*band(n,1500,8000,-.2))
save('surf_loop.wav',s,.6)
def cry(notes,name):   # Möwe: gezogene, raue Rufe
    n=int(R*(sum(l+g for l,g,_ in notes)+.25)); x=np.zeros(n); at=0
    for l,g,p in notes:
        m=int(R*l); u=np.arange(m)/m; f=p*(1+.42*np.sin(np.pi*np.minimum(u*1.6,1))-.33*np.maximum(u-.55,0)/.45)*(1+.012*np.sin(2*np.pi*31*u*l))
        ph=2*np.pi*np.cumsum(f)/R; v=sum(np.sin(k*ph)*a for k,a in ((1,.55),(2,1),(3,.75),(4,.35),(5,.2)))
        x[at:at+m]+=v*np.minimum(1,u*14)*np.minimum(1,(1-u)*3.5)*(1+.35*band(m,40,140)*.4); at+=int(R*(l+g))
    for d in (.09,.16): k=int(R*d); x[k:]+=.18*x[:-k]
    save(name,x,.6)
cry([(.42,.12,760),(.3,.07,820),(.26,.06,810),(.24,.06,780),(.26,.1,720)],'gull_0.wav')
cry([(.55,.2,700),(.6,.1,740)],'gull_1.wav')
cry([(.2,.09,900),(.2,.09,930),(.42,.1,840)],'gull_2.wav')
