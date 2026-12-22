import sys,json; sys.path.insert(0,sys.argv[1]); import numpy as np; from riglib import *; from viz import poses_of,sheet
S=sys.argv[1]; TAG=sys.argv[2]
def pdist(p,a,b): d=b-a; t=np.clip((p-a)@d/max(d@d,1e-12),0,1); return np.linalg.norm(p-a-t[:,None]*d,axis=1)
def treed(par):
    n=len(par); D=np.full((n,n),99,int)
    def up(i):
        o=[i]
        while par[o[-1]]>=0: o.append(par[o[-1]])
        return o
    for i in range(n):
        A=up(i)
        for j in range(n):
            B=up(j); c=next((x for x in A if x in B),None); D[i,j]=A.index(c)+B.index(c) if c is not None else 99
    return D
def avg(f,W,wt,free):
    N=np.zeros_like(W); np.add.at(N,f.e[:,0],W[f.e[:,1]]*wt[:,None]); np.add.at(N,f.e[:,1],W[f.e[:,0]]*wt[:,None]); s=np.zeros(len(W)); np.add.at(s,f.e[:,0],wt); np.add.at(s,f.e[:,1],wt)
    return np.where((s>0)[:,None],N/np.maximum(s,1e-12)[:,None],W)
def dom(f): return f.w.argmax(1)
class T:   # Zerlegung: welche Ecke jedes Dreiecks zu welchem Punkt gehört
    def __init__(s,f): f.cor=f.inv[f.F].copy(); f.src=np.arange(len(f.p))
def rebuild(f):
    c=f.cor; g=c[(c[:,0]!=c[:,1])&(c[:,1]!=c[:,2])&(c[:,0]!=c[:,2])]; f.f=g; e=np.vstack([g[:,[0,1]],g[:,[1,2]],g[:,[2,0]]]); f.e=np.unique(np.sort(e,1),axis=0)
def tear(f,P,D,mind,rig,abs_=.015):
    m,a=strain(f,P); d=dom(f); bad=(m>1.8)&(a>abs_)&((D[d[f.e[:,0]],d[f.e[:,1]]]>=mind)|(rig[f.e[:,0]]!=rig[f.e[:,1]])&(D[d[f.e[:,0]],d[f.e[:,1]]]>=2))
    if not bad.any(): return rig,0
    n=len(f.p); key=np.sort(f.e[bad],1)@np.array([n,1]); c=f.cor; hit=np.zeros(len(c),bool)
    for i,j in ((0,1),(1,2),(2,0)): hit|=np.isin(np.sort(c[:,[i,j]],1)@np.array([n,1]),key)
    new={}; ps=[];ws=[];rs=[];ss=[]
    for t in np.where(hit)[0]:
        q=c[t].copy(); dd=d[q]; A=np.array([(D[dd[k],dd]<mind).sum()+.5*(~rig[q[k]]) for k in range(3)]); k=A.argmax(); g=dd[k]
        for x in range(3):
            if D[g,dd[x]]>=mind or rig[q[x]]!=rig[q[k]]:
                kk=(q[x],g,bool(rig[q[k]]))
                if kk not in new: new[kk]=n+len(new); ps.append(f.p[q[x]]); ws.append(f.w[q[k]]); rs.append(rig[q[k]]); ss.append(f.src[q[x]])
                c[t,x]=new[kk]
    if new: f.p=np.vstack([f.p,ps]); f.w=np.vstack([f.w,ws]); rig=np.r_[rig,rs]; f.src=np.r_[f.src,ss]
    rebuild(f); return rig,int(hit.sum())
def relax(f,P,rig,n=40,lim=1.3,hold=.12):
    W0=f.w.copy()
    if not n: return
    L=np.linalg.norm(f.p[f.e[:,0]]-f.p[f.e[:,1]],axis=1); wt=1/np.maximum(L,f.H*.002); best=None
    for k in range(n):
        if k%4==0:
            m,a=strain(f,P); s=np.zeros(len(f.p)); v=np.clip((m-lim)/.5,0,1)*np.clip(a/f.H*0+a/.004,0,1); np.maximum.at(s,f.e[:,0],v); np.maximum.at(s,f.e[:,1],v)
            for _ in range(2):
                s2=s.copy(); np.maximum.at(s2,f.e[:,0],s[f.e[:,1]]*.8); np.maximum.at(s2,f.e[:,1],s[f.e[:,0]]*.8); s=s2
            s[rig]=0; q=np.maximum(a-.004,0).sum()
            if best is None or q<best[0]: best=(q,f.w.copy())
        A=avg(f,f.w,wt,None); al=(.6*s)[:,None]; f.w=f.w*(1-al)+A*al; f.w+=(W0-f.w)*hold*al
    f.w=best[1]; o=np.argsort(-f.w,1); np.put_along_axis(f.w,o[:,4:],0,1); f.w/=f.w.sum(1,keepdims=True)
def caps(f,segs,k=3.0,only=None):
    G=np.full((len(f.p),len(f.bones)),-1e9); q=f.p/f.H
    for b,a,e,r in segs:
        i=f.bones.index(b); x=-k*(pdist(q,np.array(a,float),np.array(e,float))/r)**2
        if b[-2:] in(".L",".R") and b[:2] in("hl","fl","th","sh","fo"): x=x-np.maximum(0,-(q[:,0]-f.mid)*(1 if b[-1]=="L" else -1))*400   # Beine nur auf ihrer Seite
        G[:,i]=np.maximum(G[:,i],x)
    G-=G.max(1,keepdims=True); W=np.exp(G); return W/W.sum(1,keepdims=True)
def write(f,path):
    n0=0; W=f.w
    for p,o,n in f.prims:
        fr=np.where((f.F[:,0]>=o)&(f.F[:,0]<o+n))[0]; F=f.F[fr]; C=f.cor[fr]; ky=F.astype(np.int64)*len(f.p)+C; u,iv=np.unique(ky,return_inverse=True); iv=iv.reshape(ky.shape); vo=(u//len(f.p)).astype(int); vw=(u%len(f.p)).astype(int)
        for a in list(p["attributes"]):
            if a[:6] in("JOINTS","WEIGHT"): del p["attributes"][a]; continue
            ac=f.g.j["accessors"][p["attributes"][a]]; x=f.g.acc(p["attributes"][a])[vo-o]; k=f.g.add(x,ac["type"]); 
            if ac.get("normalized"): f.g.j["accessors"][k]["normalized"]=True
            if a=="POSITION": f.g.j["accessors"][k].update(min=[float(q) for q in x.min(0)],max=[float(q) for q in x.max(0)])
            p["attributes"][a]=k
        w=W[vw]; k=np.argsort(-w,1)[:,:4]; q=np.take_along_axis(w,k,1); q/=q.sum(1,keepdims=True); k[q<=0]=0
        p["attributes"]["JOINTS_0"]=f.g.add(k.astype(np.uint8),"VEC4"); p["attributes"]["WEIGHTS_0"]=f.g.add(q.astype(np.float32),"VEC4")
        p["indices"]=f.g.add(iv.astype(np.uint32).reshape(-1,1),"SCALAR")
    compact(f.g); f.g.save(path)
def islands(f,rig,part):   # kleine lose Inseln folgen starr dem nächsten großen Teil, statt frei zu schweben
    n=len(f.p); l=np.arange(n); C=f.cor
    while True:
        o=l.copy(); m=l[C].min(1)
        for k in range(3): np.minimum.at(l,C[:,k],m)
        l=l[l]
        if (o==l).all(): break
    used=np.zeros(n,bool); used[C.ravel()]=True; c=np.bincount(l[used],minlength=n); big=used&(c[l]>=part*used.sum()); B=np.where(big)[0]
    if not len(B): return
    for r in np.unique(l[used&~big]):
        v=np.where(used&(l==r))[0]
        if rig[v].any() and len(v)>=20: continue
        s=v[::max(1,len(v)//12)]; d=np.linalg.norm(f.p[s][:,None]-f.p[B][None],axis=2); f.w[v]=f.w[B[np.unravel_index(d.argmin(),d.shape)[1]]]
from spec import SPEC
d=json.load(open(S+"/rigs%s.json"%TAG)); import os
for n in sys.argv[3].split(","):
    src=S+"/try0/"+n+".glb"; f=Fig(n,src if os.path.exists(src) else S+"/old/"+n+".glb"); P=poses_of(d,f,n); m0,a0=strain(f,P); T(f); f.mid=0.0
    sp=SPEC.get(n,{}); rig=np.zeros(len(f.p),bool); q=f.p/f.H; mind=sp.get("tear",5 if len(f.bones)==20 else 3)
    if "mid" in sp: f.mid=sp["mid"]
    if "caps" in sp:
        o=f.w.copy(); f.w=caps(f,sp["caps"](f),sp.get("k",3.0))
        if sp.get("legs"):   # nur die Beine neu, Rumpf und Kopf behalten ihre Gewichte
            lg=np.array([b[:3] in("hl_","fl_") for b in f.bones]); t=np.where(lg,0,o)+np.where(lg,0,f.w)*.05; t/=np.maximum(t.sum(1,keepdims=True),1e-9); L=f.w[:,lg].sum(1,keepdims=True); f.w=np.where(lg,f.w,t*(1-L)); f.w/=f.w.sum(1,keepdims=True)
    if "pre" in sp: sp["pre"](f)
    for bone,mask in sp.get("rigid",[]):
        m=mask(q,f); f.w[m]=0; f.w[m,f.bones.index(bone)]=1; rig|=m
    for bone,mask in sp.get("set",[]): m=mask(q,f)&~rig; f.w[m]=0; f.w[m,f.bones.index(bone)]=1
    if "drop" in sp:   # Bodenplatte zwischen den Füßen: gehört zu keiner Figur
        k=~sp["drop"](q,f)[f.cor].all(1); f.F=f.F[k]; f.cor=f.cor[k]; rebuild(f)
    D=treed(f.parent); tt=0
    for r in range(3):
        rig,t=tear(f,P,D,mind,rig); tt+=t; relax(f,P,rig,sp.get("n",60),sp.get("lim",1.12),sp.get("hold",.02))
    rig,t=tear(f,P,D,mind,rig); tt+=t
    islands(f,rig,sp.get('isl',.02))
    m,a=strain(f,P); write(f,S+"/try/"+n+".glb"); sheet(f,P,S+"/w_%s.png"%n,show=sp.get("show",("walk_0.25","attack_0.38","attack_0.48","run_0.05")))
    print("%-15s >1.5 %5.2f->%5.2f%%  >2%%H %4d->%4d  >5%%H %4d->%4d  getrennt %d"%(n,(m0>1.5).mean()*100,(m>1.5).mean()*100,(a0>.02).sum(),(a>.02).sum(),(a0>.05).sum(),(a>.05).sum(),tt),flush=True)
