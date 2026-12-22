import json,struct,numpy as np
D="C:/Users/marti/Documents/blockdevense/assets/models/"
CT={5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32}
NC={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4,"MAT4":16}
class Glb:
    def __init__(s,path):
        b=open(path,"rb").read(); n=struct.unpack_from("<I",b,12)[0]
        s.j=json.loads(b[20:20+n]); m=struct.unpack_from("<I",b,20+n)[0]; s.bin=bytearray(b[28+n:28+n+m]); s.path=path
    def acc(s,i):
        a=s.j["accessors"][i]; v=s.j["bufferViews"][a["bufferView"]]; t=CT[a["componentType"]]; c=NC[a["type"]]
        o=v.get("byteOffset",0)+a.get("byteOffset",0); st=v.get("byteStride",0); sz=np.dtype(t).itemsize*c
        if st and st!=sz:
            r=np.frombuffer(bytes(s.bin),np.uint8,offset=o,count=st*(a["count"]-1)+sz); ix=np.arange(a["count"])[:,None]*st+np.arange(sz)
            return r[ix].reshape(-1).view(t).reshape(a["count"],c).copy()
        return np.frombuffer(bytes(s.bin),t,offset=o,count=a["count"]*c).reshape(a["count"],c).copy()
    def add(s,arr,typ):
        while len(s.bin)%4: s.bin.append(0)
        o=len(s.bin); s.bin+=arr.tobytes(); s.j["bufferViews"].append({"buffer":0,"byteOffset":o,"byteLength":arr.nbytes})
        ct=[k for k,v in CT.items() if v==arr.dtype.type][0]
        s.j["accessors"].append({"bufferView":len(s.j["bufferViews"])-1,"componentType":ct,"count":len(arr),"type":typ}); return len(s.j["accessors"])-1
    def put(s,i,arr):   # gleich große Daten an Ort und Stelle ersetzen
        a=s.j["accessors"][i]; v=s.j["bufferViews"][a["bufferView"]]; assert CT[a["componentType"]]==arr.dtype.type and not v.get("byteStride")
        o=v.get("byteOffset",0)+a.get("byteOffset",0); s.bin[o:o+arr.nbytes]=arr.tobytes()
    def save(s,path=None):
        while len(s.bin)%4: s.bin.append(0)
        s.j["buffers"][0]["byteLength"]=len(s.bin); t=json.dumps(s.j,separators=(",",":")).encode(); t+=b" "*(-len(t)%4)
        open(path or s.path,"wb").write(struct.pack("<4sII",b"glTF",2,28+len(t)+len(s.bin))+struct.pack("<I4s",len(t),b"JSON")+t+struct.pack("<I4s",len(s.bin),b"BIN\0")+bytes(s.bin))
class Fig:
    def __init__(s,name,path=None):
        s.name=name; s.g=Glb(path or D+name+".glb"); j=s.g.j; s.prims=[]; P=[];F=[];W=[]; n=0
        s.nodes=[(k,x) for k,x in enumerate(j["nodes"]) if "mesh" in x and "skin" in x]
        sk=j["skins"][s.nodes[0][1]["skin"]]; s.bones=[j["nodes"][q]["name"] for q in sk["joints"]]; B=len(s.bones)
        par={c:k for k,x in enumerate(j["nodes"]) for c in x.get("children",[])}
        s.parent=[sk["joints"].index(par[q]) if par.get(q) in sk["joints"] else -1 for q in sk["joints"]]
        s.ibm=s.g.acc(sk["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1); s.head=np.linalg.inv(s.ibm)[:,:3,3]; s.UV=[]
        for k,x in s.nodes:
            for p in j["meshes"][x["mesh"]]["primitives"]:
                a=p["attributes"]; v=s.g.acc(a["POSITION"]).astype(float); jo=s.g.acc(a["JOINTS_0"]).astype(int); we=s.g.acc(a["WEIGHTS_0"]).astype(float)
                if s.g.j["accessors"][a["WEIGHTS_0"]]["componentType"]!=5126: we/=np.iinfo(CT[s.g.j["accessors"][a["WEIGHTS_0"]]["componentType"]]).max
                w=np.zeros((len(v),B)); np.add.at(w,(np.arange(len(v))[:,None],jo),we); f=s.g.acc(p["indices"]).reshape(-1,3).astype(int)
                s.prims.append((p,n,len(v))); P.append(v);F.append(f+n);W.append(w); n+=len(v)
                s.UV.append(s.g.acc(a["TEXCOORD_0"]) if "TEXCOORD_0" in a else np.zeros((len(v),2)))
        s.P=np.vstack(P); s.F=np.vstack(F); s.W=np.vstack(W); s.W/=np.maximum(s.W.sum(1,keepdims=True),1e-9); s.UV=np.vstack(s.UV)
        s.H=np.ptp(s.P[:,1]); s.weld()
    def weld(s,tol=2e-5):
        q=np.round(s.P/(s.H*tol)).astype(np.int64); _,s.ix,s.inv=np.unique(q,axis=0,return_index=True,return_inverse=True); s.inv=s.inv.ravel()
        f=s.inv[s.F]; s.f=f[(f[:,0]!=f[:,1])&(f[:,1]!=f[:,2])&(f[:,0]!=f[:,2])]; e=np.vstack([s.f[:,[0,1]],s.f[:,[1,2]],s.f[:,[2,0]]]); s.e=np.unique(np.sort(e,1),axis=0)
        s.p=s.P[s.ix]; s.w=s.W[s.ix].copy(); s.comp()
    def comp(s):
        n=len(s.p); l=np.arange(n)
        while True:
            m=l.copy(); np.minimum.at(m,s.e[:,0],l[s.e[:,1]]); np.minimum.at(m,s.e[:,1],l[s.e[:,0]]); m=m[m]
            if (m==l).all(): break
            l=m
        _,s.c=np.unique(l,return_inverse=True); s.nc=s.c.max()+1
    def write(s,path=None):
        W=s.w[s.inv]
        for p,o,n in s.prims:
            w=W[o:o+n]; k=np.argsort(-w,1)[:,:4]; q=np.take_along_axis(w,k,1); q/=np.maximum(q.sum(1,keepdims=True),1e-9); k[q<=0]=0
            p["attributes"]["JOINTS_0"]=s.g.add(k.astype(np.uint8 if len(s.bones)<256 else np.uint16),"VEC4"); p["attributes"]["WEIGHTS_0"]=s.g.add(q.astype(np.float32),"VEC4")
        s.g.save(path)
def skin(p,w,M):
    M=np.asarray(M).reshape(-1,3,4); A=np.einsum("nk,kij->nij",w,M); return np.einsum("nij,nj->ni",A[:,:,:3],p)+A[:,:,3]
def strain(f,poses,w=None):
    w=f.w if w is None else w; L=np.linalg.norm(f.p[f.e[:,0]]-f.p[f.e[:,1]],axis=1); ok=L>f.H*1e-4; out={}
    mx=np.zeros(len(f.e)); ab=np.zeros(len(f.e))
    for k,M in poses.items():
        q=skin(f.p,w,M); l=np.linalg.norm(q[f.e[:,0]]-q[f.e[:,1]],axis=1); mx=np.maximum(mx,np.where(ok,l/np.maximum(L,1e-9),1)); ab=np.maximum(ab,(l-L)/f.H)
    return mx,ab
def compact(g):
    j=g.j; used=set()
    for m in j["meshes"]:
        for p in m["primitives"]: used|=set(p["attributes"].values()); used.add(p["indices"]); [used.update(t.values()) for t in p.get("targets",[])]
    for s in j.get("skins",[]): used.add(s["inverseBindMatrices"])
    for a in j.get("animations",[]):
        for s in a["samplers"]: used|={s["input"],s["output"]}
    ac=sorted(used); am={o:n for n,o in enumerate(ac)}; bv=sorted({j["accessors"][i]["bufferView"] for i in ac}|{i["bufferView"] for i in j.get("images",[]) if "bufferView" in i}); bm={o:n for n,o in enumerate(bv)}
    nb=bytearray(); nv=[]
    for o in bv:
        v=dict(j["bufferViews"][o]); a=v.get("byteOffset",0)
        while len(nb)%4: nb.append(0)
        nb2=g.bin[a:a+v["byteLength"]]; v["byteOffset"]=len(nb); nb+=nb2; nv.append(v)
    j["bufferViews"]=nv; g.bin=nb; j["accessors"]=[dict(j["accessors"][o],bufferView=bm[j["accessors"][o]["bufferView"]]) for o in ac]
    for m in j["meshes"]:
        for p in m["primitives"]: p["attributes"]={k:am[v] for k,v in p["attributes"].items()}; p["indices"]=am[p["indices"]]
    for s in j.get("skins",[]): s["inverseBindMatrices"]=am[s["inverseBindMatrices"]]
    for a in j.get("animations",[]):
        for s in a["samplers"]: s["input"]=am[s["input"]]; s["output"]=am[s["output"]]
    for i in j.get("images",[]):
        if "bufferView" in i: i["bufferView"]=bm[i["bufferView"]]
def add_bones(g,new):   # new: [(Name, Elternknochen, Punkt im Netzraum)]
    j=g.j; sk=j["skins"][0]; I=g.acc(sk["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1).astype(float); nm=[j["nodes"][q]["name"] for q in sk["joints"]]
    for n,par,pt in new:
        if n in nm: continue
        P=np.linalg.inv(I[nm.index(par)]); G=P.copy(); G[:3,3]=pt; t=(I[nm.index(par)]@np.r_[pt,1])[:3]
        j["nodes"].append({"name":n,"translation":[float(x) for x in t]}); k=len(j["nodes"])-1
        j["nodes"][sk["joints"][nm.index(par)]].setdefault("children",[]).append(k); sk["joints"].append(k); nm.append(n); I=np.vstack([I,np.linalg.inv(G)[None]])
    sk["inverseBindMatrices"]=g.add(I.transpose(0,2,1).astype(np.float32).reshape(-1,16),"MAT4")
def aim_bones(g,spec):   # {Knochen: (Punkt, Richtung)} – Gelenk versetzen und Knochen ausrichten, Haut bleibt liegen
    j=g.j; sk=j["skins"][0]; I=g.acc(sk["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1).astype(float); G=np.linalg.inv(I); J=sk["joints"]; nm=[j["nodes"][q]["name"] for q in J]; old=G.copy()
    for n,(pt,d) in spec.items():
        i=nm.index(n); y=G[i,:3,1]/np.linalg.norm(G[i,:3,1]); d=np.array(d,float); d/=np.linalg.norm(d); v=np.cross(y,d); c=y@d; K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); G[i,:3,:3]=(np.eye(3)+K+K@K/(1+c))@G[i,:3,:3]; G[i,:3,3]=pt
    par={c:q for q in J for c in j["nodes"][q].get("children",[])}
    for i,q in enumerate(J):
        if q not in par: assert np.allclose(G[i],old[i]); continue
        L=np.linalg.inv(G[J.index(par[q])])@G[i]; n=j["nodes"][q]; n.pop("matrix",None); s=np.linalg.norm(L[:3,:3],axis=0); R=L[:3,:3]/s; w=np.sqrt(max(0,1+np.trace(R)))/2
        if w>.05: x=np.array([R[2,1]-R[1,2],R[0,2]-R[2,0],R[1,0]-R[0,1]])/(4*w); quat=[*x,w]
        else:
            k=int(np.argmax(np.diag(R))); a,b=(k+1)%3,(k+2)%3; t=np.sqrt(1+R[k,k]-R[a,a]-R[b,b])*2; z=[0]*4; z[k]=t/4; z[a]=(R[a,k]+R[k,a])/t; z[b]=(R[b,k]+R[k,b])/t; z[3]=(R[b,a]-R[a,b])/t; quat=z
        n["translation"]=[float(x) for x in L[:3,3]]; n["rotation"]=[float(x) for x in quat]
        if not np.allclose(s,1,atol=1e-4): n["scale"]=[float(x) for x in s]
    I=np.linalg.inv(G); sk["inverseBindMatrices"]=g.add(I.transpose(0,2,1).astype(np.float32).reshape(-1,16),"MAT4")
