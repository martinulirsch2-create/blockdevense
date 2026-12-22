import sys,json,zlib,struct; sys.path.insert(0,sys.argv[1]); import numpy as np; from riglib import *
def png(p,a):
    h,w,_=a.shape; r=b"".join(b"\0"+a[y].tobytes() for y in range(h)); c=lambda t,d:struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d))
    open(p,"wb").write(b"\x89PNG\r\n\x1a\n"+c(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+c(b"IDAT",zlib.compress(r,6))+c(b"IEND",b""))
PAL=np.array([[230,60,60],[60,160,230],[80,200,90],[240,180,40],[160,90,220],[250,120,190],[90,220,210],[170,120,70],[200,220,80],[120,120,250],[250,150,90],[60,120,80],[190,190,190],[150,40,90],[40,80,150],[220,200,160],[100,60,30],[0,200,150],[255,90,255],[110,140,30]],float)
def rend(p,tri,col,yaw,C,ctr,size,rng):
    a=np.radians(yaw); R=np.array([[np.cos(a),0,np.sin(a)],[0,1,0],[-np.sin(a),0,np.cos(a)]]); q=(p-ctr)@R.T
    A,B,D=q[tri[:,0]],q[tri[:,1]],q[tri[:,2]]; nn=np.cross(B-A,D-A); ar=np.linalg.norm(nn,axis=1); nz=np.abs(nn[:,2])/np.maximum(ar,1e-12)
    px=size/C; k=np.minimum(np.ceil(ar/2/(px*px)*2.5).astype(int)+1,4000); t=np.repeat(np.arange(len(tri)),k); u=rng.random((len(t),2)); fl=u.sum(1)>1; u[fl]=1-u[fl]
    P=A[t]+(B-A)[t]*u[:,:1]+(D-A)[t]*u[:,1:]; x=((P[:,0]/size+.5)*C).astype(int); y=((.5-P[:,1]/size)*C).astype(int); o=(x>=0)&(x<C)&(y>=0)&(y<C)
    c=(col[tri[t,0]]*(1-u.sum(1))[:,None]+col[tri[t,1]]*u[:,:1]+col[tri[t,2]]*u[:,1:])*(.45+.55*nz[t])[:,None]
    im=np.full((C,C,3),235,np.uint8); s=np.argsort(P[o][:,2],kind="stable"); im[y[o][s],x[o][s]]=c[o][s].clip(0,255); return im
def sheet(f,poses,out,C=330,show=("walk_0.25","attack_0.38","attack_0.48"),mark=None):
    rng=np.random.default_rng(1); lo,hi=f.p.min(0),f.p.max(0); ctr=(lo+hi)/2; size=max(hi-lo)*1.12; dc=PAL[f.w.argmax(1)%20]
    if mark is not None: dc=np.where(mark[:,None],[255,0,0],dc*.5+110)
    row1=[rend(f.p,f.f,dc,y,C,ctr,size,rng) for y in (0,-90,180,90)]; row2=[]
    for k,M in list(poses.items()):
        if not any(k==s for s in show): continue
        q=skin(f.p,f.w,M); L=np.linalg.norm(f.p[f.e[:,0]]-f.p[f.e[:,1]],axis=1); l=np.linalg.norm(q[f.e[:,0]]-q[f.e[:,1]],axis=1)
        s=np.zeros(len(q)); v=np.clip((l-L)/f.H/.03,0,1); np.maximum.at(s,f.e[:,0],v); np.maximum.at(s,f.e[:,1],v)
        row2+= [rend(q,f.f,np.array([170,180,190.])*(1-s[:,None])+np.array([255,0,0.])*s[:,None],y,C,ctr,size*1.1,rng) for y in ((-35,) if len(show)>2 else (-35,-90))]
    while len(row2)<4: row2.append(np.full((C,C,3),235,np.uint8))
    png(out,np.vstack([np.hstack(row1),np.hstack(row2[:4])]))
def poses_of(d,f,n):
    nm=[x.replace(".","_") for x in d[n]["bones"]]; ix=[nm.index(b.replace(".","_")) for b in f.bones]; return {k:np.array(v)[ix] for k,v in d[n]["poses"].items()}
if __name__=="__main__":
    d=json.load(open(sys.argv[1]+"/rigs%s.json"%sys.argv[2]))
    for n in sys.argv[3].split(","):
        f=Fig(n); sheet(f,poses_of(d,f,n),sys.argv[1]+"/v_%s.png"%n,show=("walk_0","walk_0.25","attack_0.38","attack_0.48","graze_0.48","hop_0.05","walk_0.0")); print(n,[(b,list(np.round(h/f.H,2))) for b,h in zip(f.bones,f.head)])
