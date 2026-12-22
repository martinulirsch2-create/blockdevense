"""Kutschpferde neu aufgebaut: Hinterteil aus dem Wagen herausgelöst, fünftes Bein entfernt, Beine mit Knie und Fessel,
Schweif, Gangzyklus (Schritt im Viertakt) direkt in caravan_rig.glb. Aufruf: python horses.py W  (liest W/old, schreibt W/try)"""
import sys; S=sys.argv[1]; sys.path.insert(0,S); from riglib import *
g=Glb(S+"/old/caravan_rig.glb"); j=g.j
def load(k):
    p=j["meshes"][k]["primitives"][0]; a=p["attributes"]; return p,g.acc(a["POSITION"]),g.acc(a["NORMAL"]),g.acc(a["TEXCOORD_0"]),g.acc(p["indices"]).reshape(-1,3).astype(int)
def comps(v,F):
    _,inv=np.unique(np.round(v/1e-4).astype(int),axis=0,return_inverse=True); inv=inv.ravel(); f=inv[F]; l=np.arange(inv.max()+1)
    while True:
        o=l.copy(); m=l[f].min(1)
        for k in range(3): np.minimum.at(l,f[:,k],m)
        l=l[l]
        if (l==o).all(): return l[inv]
pc,v0,n0,u0,F0=load(0); ph,v1,n1,u1,F1=load(1)
c=comps(v0,F0); rump=np.zeros(len(v0),bool)
for k in np.unique(c):
    q=v0[c==k]; rump[c==k]=q[:,2].max()>.6 and np.abs(q[:,0]).min()>.25 and q[:,1].max()<1.6
def cutmesh(v,F,*at): i=np.unique(F); r=np.full(len(v),-1); r[i]=np.arange(len(i)); return [r[F]]+[a[i] for a in at]
def store(p,F,v,n,u,extra={}):
    A=dict(POSITION=g.add(v.astype(np.float32),"VEC3"),NORMAL=g.add(n.astype(np.float32),"VEC3"),TEXCOORD_0=g.add(u.astype(np.float32),"VEC2"),**extra); g.j["accessors"][A["POSITION"]].update(min=v.min(0).tolist(),max=v.max(0).tolist()); p["attributes"]=A; p["indices"]=g.add(F.astype(np.uint32).reshape(-1,1),"SCALAR")
fr=rump[F0].all(1); store(pc,*cutmesh(v0,F0[~fr],v0,n0,u0)); R=cutmesh(v0,F0[fr],v0,n0,u0)
F=np.vstack([F1,R[0]+len(v1)]); v=np.vstack([v1,R[1]]).astype(float); n=np.vstack([n1,R[2]]); u=np.vstack([u1,R[3]])
# Gelenke je Bein (x als Betrag, beide Pferde gespiegelt): Hüfte/Schulter, Knie/Sprunggelenk, Fessel, Huf
LEG={"fo":((.84,.95,2.62),(.91,.60,2.66),(.89,.30,2.50),(.88,.10,2.36)),"fi":((.45,.95,2.50),(.46,.58,2.38),(.49,.32,2.20),(.48,.12,2.08)),
     "bo":((.76,1.0,1.22),(.77,.52,.97),(.77,.24,1.0),(.80,.03,1.09)),"bi":((.42,1.0,1.50),(.41,.52,1.40),(.39,.24,1.50),(.38,.03,1.64))}
def pd(q,a,b): d=b-a; t=np.clip((q-a)@d/(d@d),0,1); return np.linalg.norm(q-a-t[:,None]*d,axis=1)
sm=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
m=v*[1,1,1]; m[:,0]=np.abs(m[:,0])
# fünftes Bein (Mitte der Brust, senkrecht): flach an die Brust gelegt, so bleibt die Haut geschlossen
mid=(m[:,1]<.86)&(np.abs(m[:,0]-.61)<.125)&(m[:,2]>2.62)&(m[:,2]<3.0); v[mid,1]=.875; m[mid,1]=.875; F=F[~mid[F].all(1)|(np.abs(np.cross(v[F[:,1]]-v[F[:,0]],v[F[:,2]]-v[F[:,0]])[:,1])>1e-7)]; fifth=mid
B=[];par=[];H=[]; ex=np.array([1.,1,1])
for s,x in(("L",1),("R",-1)):
    b0=len(B); B+=["body."+s,"head."+s,"tail."+s]; par+=[-1,b0,b0]; H+=[(.585*x,1.21,2.25),(.585*x,1.45,2.85),(.62*x,1.42,.86)]
    for k,J in LEG.items():
        i=len(B); B+=[k+p+s for p in("_up.","_low.","_hoof.")]; par+=[b0,i,i+1]; H+=[(a*x,y,z) for a,y,z in J[:3]]
H=np.array(H,float); W=np.zeros((len(v),len(B)))
for s,x in(("L",1),("R",-1)):
    o=np.where(v[:,0]*x>0)[0]; q=m[o]; D=[]; T=[]
    for k,J in LEG.items():
        J=np.array(J); d=np.min([pd(q,J[i],J[i+1]) for i in range(3)],0); D.append(d)
        def blend(jt,a,b,r): ax=(b-jt)/np.linalg.norm(b-jt)+(jt-a)/np.linalg.norm(jt-a); return sm(-r,r,(q-jt)@(ax/np.linalg.norm(ax)))
        k1=blend(J[1],J[0],J[2],.07); k2=blend(J[2],J[1],J[3],.05); T.append(np.stack([1-k1,k1*(1-k2),k1*k2],1))
    D=np.array(D); near=D.argmin(0); top=np.where(near<2,.93,.98); wl=(1-sm(top-.24,top,q[:,1]))*(1-np.where(q[:,1]<.6,sm(.22,.3,D.min(0)),sm(.13,.19,D.min(0))))*~fifth[o]
    tail=(q[:,1]<.8)&(q[:,1]>.32)&(q[:,2]<1.02)&(D[2]>.075+.05*sm(.45,.7,q[:,1]))&((q[:,0]<.70)|(q[:,2]<.86)); wt=np.where((q[:,2]<.95)&(D[2]>.11),sm(.0,.16,.95-q[:,2]),0)*(wl<.5); wt[tail]=1; wl[tail]=0
    wh=sm(2.70,3.05,q[:,2]+.45*(q[:,1]-1.45))*(q[:,1]>1.15); rein=q[:,0]<.2; wh[rein]=0
    wl=np.where(wt>0,wl*(1-wt),wl); rest=np.maximum(0,1-wl-wt-wh); b0=B.index("body."+s); W[o,b0]=rest; W[o,b0+1]=wh; W[o,b0+2]=wt
    for i in range(4):
        for t in range(3): W[o,b0+3+3*i+t]=np.where(near==i,wl*T[i][:,t],0)
W/=W.sum(1,keepdims=True)
# Schweif und Beine sind im Modell verwachsen: diese Flächen fallen weg, sonst spannen sie sich beim Gehen
kind=np.array([0 if b[:4] in("body","head") else 1 if b[:4]=="tail" else 2+"fo fi bo bi".split().index(b[:2]) for b in B])[W.argmax(1)]; kd=kind[F]; low=v[F][:,:,1].max(1)<.86
F=F[~(low&(kd.max(1)>=2)&(kd.min(1)!=kd.max(1))&~((kd.min(1)==0)&(v[F][:,:,1].min(1)>.7)))]
ix=np.argsort(-W,1)[:,:4]; w4=np.take_along_axis(W,ix,1); w4/=w4.sum(1,keepdims=True); ix[w4<=0]=0
F,v,n,u,ix,w4,W=cutmesh(v,F,v,n,u,ix,w4,W)
store(ph,F,v,n,u,{"JOINTS_0":g.add(ix.astype(np.uint8),"VEC4"),"WEIGHTS_0":g.add(w4.astype(np.float32),"VEC4")})
# Skelett: Knochen ohne eigene Drehung, alles dreht um X
N=j["nodes"]; old=j["skins"][0]["joints"]; rig=next(x for x in N if x.get("name")=="HorseRig"); me=next(i for i,x in enumerate(N) if x.get("name")=="Horses")
free=list(old)+[None]*(len(B)-len(old)); J=[]
for i,b in enumerate(B):
    nd={"name":b,"translation":(H[i]-(H[par[i]] if par[i]>=0 else 0)).tolist()}
    if free[i] is None: N.append(nd); J.append(len(N)-1)
    else: N[free[i]]=nd; J.append(free[i])
for i,p in enumerate(par):
    if p>=0: N[J[p]].setdefault("children",[]).append(J[i])
rig["children"]=[me]+[J[i] for i,p in enumerate(par) if p<0]
I=np.tile(np.eye(4,dtype=np.float32),(len(B),1,1)); I[:,:3,3]=-H; j["skins"][0]={"joints":J,"inverseBindMatrices":g.add(I.transpose(0,2,1).reshape(-1,16),"MAT4"),"name":"HorseRig"}
# Gang: Winkel zur Senkrechten (+ = nach vorn). Stand 62 % des Takts, danach hebt das Knie den Huf und schwingt vor
def ang(a,b): return np.degrees(np.arctan2(b[2]-a[2],a[1]-b[1]))
def leg(k,p,amp):
    p%=1; st=.62; f=k[0]=="f"
    if p<st: up=amp*(1-2*p/st); bend=0.
    else: t=(p-st)/(1-st); up=amp*(-1+2*sm(0,1,t)); bend=np.sin(np.pi*min(1,t*1.12))**1.3 if t<.893 else 0.
    return (up,up-bend*52,up-bend*78+(12 if p>=st else 0)*bend) if f else (up+10+bend*14,up-10-bend*30,up+6-bend*62)
def pose(b,ph,amp,walk=True):
    s=b[-1]; i0=B.index("body."+s); rot={}; low=[]
    off={"bo":0.,"fo":.25,"bi":.5,"fi":.75} if s=="L" else {"bo":.37,"fo":.62,"bi":.87,"fi":.12}
    for k,Jt in LEG.items():
        a=leg(k,ph+off[k] if walk else .31,amp); r=[ang(Jt[i],Jt[i+1]) for i in range(3)]; a=(a[0],a[1],a[2]+(35 if k[0]=="f" else 33)); d=[a[i]-r[i] for i in range(3)]; rot[k]=(d[0],d[1]-d[0],d[2]-d[1]); y=0
        L=[np.hypot(Jt[i+1][1]-Jt[i][1],Jt[i+1][2]-Jt[i][2]) for i in range(3)]; y=Jt[0][1]-sum(L[i]*np.cos(np.radians(a[i])) for i in range(3))-Jt[3][1]; low.append(y)
    return rot,-min(low)
fps=30; TAU=2*np.pi
def quat(deg,ax=0): h=np.radians(deg)/2; q=np.zeros((len(h),4)); q[:,ax]=np.sin(h); q[:,3]=np.cos(h); return q
def anim(name,L,walk):
    t=np.linspace(0,L,int(L*fps)+1); ti=g.add(t.astype(np.float32).reshape(-1,1),"SCALAR"); g.j["accessors"][ti].update(min=[0.0],max=[float(L)]); A={"name":name,"channels":[],"samplers":[]}
    def ch(b,path,arr): A["samplers"].append({"input":ti,"output":g.add(np.asarray(arr,np.float32),"VEC4" if path=="rotation" else "VEC3"),"interpolation":"LINEAR"}); A["channels"].append({"sampler":len(A["samplers"])-1,"target":{"node":J[B.index(b)],"path":path}})
    for s in "LR":
        o=0 if s=="L" else .4; ph=t/L; P=[pose("body."+s,p,21,walk) for p in ph]; up=np.array([x[1] for x in P]); i=B.index("body."+s)
        ch("body."+s,"translation",H[i]+np.c_[0*up,up,0*up])
        ch("head."+s,"rotation",quat(3.5*np.sin(2*TAU*(ph+o)) if walk else 5*np.sin(TAU*(ph+o))+2)); ch("tail."+s,"rotation",quat(5*np.sin(TAU*(ph+o)),2))
        for k in LEG:
            for z,nm in enumerate(("_up.","_low.","_hoof.")): ch(k+nm+s,"rotation",quat(-np.array([x[0][k][z] for x in P])))
    return A
j["animations"]=[anim("walk",1.0,True),anim("idle",4.0,False)]
compact(g); g.save(S+"/try/caravan_rig.glb"); print("Dreiecke",len(F),"entfernt",int(mid.sum()),"Knochen",len(B))
