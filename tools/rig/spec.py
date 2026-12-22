import numpy as np
def ln(a,b,r):
    a=np.array(a,float); b=np.array(b,float)
    def m(q,f): d=b-a; t=np.clip((q-a)@d/(d@d),0,1); return np.linalg.norm(q-a-t[:,None]*d,axis=1)<r
    return m
def far(b,r):
    return lambda q,f:(f.w.argmax(1)==f.bones.index(b))&(np.linalg.norm(q-f.head[f.bones.index(b)]/f.H,axis=1)>r)
def sword(q,f): return q[:,0]<-.345
def hilt(q,f):   # Griff am Gürtel gehört zur Hüfte
    i=[f.bones.index(b) for b in ("forearm.R","hand.R") if b in f.bones] or [f.bones.index(b) for b in ("lowerarm01.R","wrist.R")]; a,b=f.head[i[0]]/f.H,f.head[i[1]]/f.H; d=b-a; t=np.clip((q-a)@d/(d@d),0,3); return np.isin(f.w.argmax(1),i)&(np.linalg.norm(q-a-t[:,None]*d,axis=1)>.085)&(q[:,0]>-.33)
SPEC={
 "orc_chief":{"rigid":[("hand.L",lambda q,f:(q[:,0]>.2)&(q[:,1]>.62)&(q[:,2]>.0)|far("hand.L",.1)(q,f))]},
 "dark_knight":{"rigid":[("hand.R",sword)],"set":[("hips",hilt)]},
 "worker_knight":{"rigid":[("wrist.R",sword)],"set":[("hips",hilt)]},
 "troll":{"rigid":[("hand.R",lambda q,f:far("hand.R",.1)(q,f))]},
 "skeleton":{"tear":2,"rigid":[("hand.R",lambda q,f:f.w[:,f.bones.index("hand.R")]>.6),("forearm.L",lambda q,f:far("forearm.L",.12)(q,f))]},
 "skeleton_small":{"tear":2,"rigid":[("hand.R",lambda q,f:f.w[:,f.bones.index("hand.R")]>.6)]},
}
def quad(torso,rl,tail=None,toe=.07,snout=(0,-.1,.15),legtop=1.0):
    def c(f):
        h={b:f.head[i]/f.H for i,b in enumerate(f.bones)}; rh,rs,rn,rk=torso
        s=[("hips",h["hips"]+[0,-.05,-.03],h["spine"],rh),("spine",h["spine"],(h["spine"]+h["neck"])/2+[0,-.08,.02],rs),("neck",h["neck"]*.75+h["head"]*.25,h["head"],rn),("head",h["head"],h["head"]+np.array(snout),rk)]
        for l in ("hl","fl"):
            for sd in (".L",".R"):
                u,w=h[l+"_up"+sd],h[l+"_low"+sd]; p=h.get(l+"_paw"+sd)
                s.append((l+"_up"+sd,u*legtop+w*(1-legtop),w,rl))
                if p is not None: s+=[(l+"_low"+sd,w,p,rl*.8),(l+"_paw"+sd,p,np.array([p[0],.015,p[2]+toe]),rl*.7)]
                else: s.append((l+"_low"+sd,w,np.array([w[0],.03,w[2]+toe]),rl))
        if tail: s.append(("tail",h["tail"],h["tail"]+np.array(tail[0]),tail[1]))
        return s
    return c
def spider(f):
    s=[("abdomen",(0,.5,-.25),(0,.5,-.6),.36),("body",(0,.6,.1),(0,.68,.3),.14),("head",(0,.71,.38),(0,.76,.6),.13)]
    h={b:f.head[i]/f.H for i,b in enumerate(f.bones)}; p=f.p/f.H
    tip={"a":(1.2,.8,1.45),"b":(.27,.68,1.63),"c":(1.25,.45,.05),"d":(.68,.42,-1.25)}
    for k in "abcd":
        for sd,g in ((".L",1),(".R",-1)):
            t=np.array(tip[k])*[g,1,1]; t=p[np.argmin(np.linalg.norm(p-t,axis=1))]; s+=[(k+"1"+sd,h[k+"1"+sd],h[k+"2"+sd],.055),(k+"2"+sd,h[k+"2"+sd],t,.055)]
    return s
def hare(f):
    s=[("hips",(0,.28,-.15),(0,.16,-.45),.2),("spine",(0,.34,-.1),(0,.42,.16),.19),("head",(0,.5,.24),(0,.62,.36),.13),("ears",(0,.78,.24),(0,1,.24),.09)]
    for sd,g in ((".L",1),(".R",-1)): s+=[("fl"+sd,(g*.06,.26,.2),(g*.07,.01,.24),.055),("thigh"+sd,(g*.12,.3,-.2),(g*.12,.1,-.33),.085),("foot"+sd,(g*.12,.06,-.36),(g*.12,.03,-.05),.055)]
    return s
def sleeve(q,f):
    return (q[:,0]<-.075)&(q[:,1]>.36)&(q[:,1]<.7)&(ln((-.09,.68,-.01),(-.11,.5,-.09),.085)(q,f)|ln((-.11,.5,-.09),(-.12,.37,-.07),.06)(q,f))
SPEC.update({
 "worker_warrior":{"tear":99},
 "dwarf":{"rigid":[("hand.R",far("hand.R",.09)),("hand.L",lambda q,f:far("hand.L",.09)(q,f)&(q[:,2]>.05)),("chest",lambda q,f:(f.w.argmax(1)==f.bones.index("clavicle.L"))&(q[:,1]>.8)&(q[:,0]>.15))]},
 "cultist":{"rigid":[("hand.L",lambda q,f:(q[:,0]>.04)&(f.w[:,f.bones.index("hand.L")]>.5)&((q[:,1]>.8)|(q[:,1]<.45)|(q[:,2]>.12))),("hand.R",lambda q,f:ln((-.28,.19,.05),(-.14,.34,-.09),.035)(q,f)|ln((-.1,.38,-.13),(0,.45,-.26),.04)(q,f)&(q[:,2]<-.2))],
   "set":[("upperarm.R",lambda q,f:sleeve(q,f)&(q[:,1]>=.52)),("forearm.R",lambda q,f:sleeve(q,f)&(q[:,1]<.52)&(q[:,1]>=.38)),("hand.R",lambda q,f:sleeve(q,f)&(q[:,1]<.38))]},
 "wolf":{"mid":.04,"caps":quad((.24,.25,.2,.17),.075,((0,-.35,-.12),.1)),"tear":3},
 "sheep":{"mid":-.005,"caps":quad((.28,.28,.2,.13),.075),"tear":3},
 "deer":{},
 "rat":{"mid":-.05,"caps":quad((.42,.42,.28,.25),.13,((0,-.1,-.12),.08),toe=.25,snout=(0,-.05,.5)),"rigid":[("tail",lambda q,f:(q[:,1]<.2)&(q[:,0]>.33)&((q[:,2]<-.9)|(q[:,0]>.55)))]},
 "spider":{"caps":spider,"tear":2,"show":("walk_0","walk_0.25","attack_0.38","attack_0.48")},
 "hare":{"caps":hare,"show":("walk_0","idle_0.0","idle_0.25","hop_0.05","attack_0.38")},
 "chicken":{"show":("walk_0.0","walk_0.25","graze_0.48","run_0.05")},
 "worker_fisher":{"tear":3},
})
# Pfoten für Reh/Bogenschütze: Gewicht unterhalb des neuen Gelenks wandert dorthin
def paws(pairs,y,b=.025):
    def g(f):
        t=np.clip((y+b-f.p[:,1]/f.H)/(2*b),0,1)
        for a,c in pairs:
            i,j=f.bones.index(a),f.bones.index(c); m=f.w[:,i]*t; f.w[:,i]-=m; f.w[:,j]+=m
    return g
SPEC["deer"]["pre"]=paws([(l+"_low."+s,l+"_paw."+s) for l in("fl","hl") for s in "LR"],.08)
SPEC["orc_archer"]={"tear":2,"pre":paws([("shin_"+s,"foot."+s) for s in "LR"],.07)}
for n in ("wolf","sheep","rat"): SPEC[n]["legs"]=True
C=np.array([0,.5,-.41])
def ball(q,f): d=np.linalg.norm(q-C,axis=1); return (d<.525)&(q[:,2]<.02)
SPEC["spider"]={"caps":lambda f:[x for x in spider(f) if x[0]!="abdomen"],"tear":3,"rigid":[("abdomen",ball)],"show":("walk_0","walk_0.25","attack_0.38","attack_0.48")}
for n in ("wolf","sheep","rat","deer","hare","chicken","spider"): SPEC[n].update(n=24,lim=1.3,hold=.12)
SPEC["spider"]={"show":("walk_0","walk_0.25","attack_0.38","attack_0.48"),"n":0,"tear":99}
SPEC["orc_archer"]["rigid"]=[("arms",lambda q,f:far("arms",.2)(q,f)&(q[:,2]>.2)|(np.abs(q[:,0])>.3)&(q[:,2]>.1)&(q[:,1]<.42))]
def ball(q,f): return (np.linalg.norm(q-np.array([-.04,.48,-.41]),axis=1)<.54)&(q[:,2]<.0)
SPEC["spider"]={"caps":lambda f:[x for x in spider(f) if x[0]!="abdomen"],"tear":3,"rigid":[("abdomen",ball)],"show":("walk_0","walk_0.25","attack_0.38","attack_0.48"),"n":24,"lim":1.3,"hold":.12}
from rew_util import pd
def arms_off(bones,R,sides="LR",keep=None):   # was weiter als R vom Arm weg liegt, gehört nicht zum Arm
    def g(f):
        q=f.p/f.H; h={b:f.head[i]/f.H for i,b in enumerate(f.bones)}
        for s in sides:
            u,a,w=[h[b+"."+s] for b in bones]; e=w+(w-a)/np.linalg.norm(w-a)*.07; d=np.min([pd(q,u,a),pd(q,a,w),pd(q,w,e)],0)
            ix=[f.bones.index(b+"."+s) for b in bones]; m=(d>R)&(f.w[:,ix].sum(1)>0)
            if keep is not None: m&=~keep(q,f)
            f.w[np.ix_(m,ix)]=0; z=np.where(m&(f.w.sum(1)<.25))[0]
            T=[b for b in("hips","back01","back02","chest","tail1") if b in h]+["thigh.L","thigh.R"]*("thigh.L" in h)
            c=np.array([h[b]+([0,-.1,0] if b[:5]=="thigh" else [0,.03,0]) for b in T])
            for v in z: f.w[v]=0; f.w[v,f.bones.index(T[int(np.linalg.norm(c-q[v],axis=1).argmin())])]=1
            f.w/=np.maximum(f.w.sum(1,keepdims=True),1e-9)
    return g
A=("upperarm","forearm","hand")
def femur(q,f): return ln((.075,.5,-.06),(.19,.3,-.04),.06)(q,f)&(q[:,1]<.5)&(q[:,1]>.32)&(q[:,2]<.035)
for n in("skeleton","skeleton_small"): SPEC[n]["set"]=[("thigh.L",femur)]
SPEC["skeleton"]["rigid"][1]=("forearm.L",lambda q,f:far("forearm.L",.12)(q,f)&~femur(q,f)&(q[:,0]>.12))
SPEC["skeleton_small"]["set"].append(("thigh.L",lambda q,f:(f.w.argmax(1)==f.bones.index("forearm.L"))&(q[:,1]<.5)))
SPEC["dwarf"]["pre"]=arms_off(A,.085,"R",lambda q,f:far("hand.R",.09)(q,f)); SPEC["dwarf"]["tear"]=4
SPEC["cultist"]["tear"]=5; SPEC["cultist"]["drop"]=lambda q,f:q[:,1]<.022
SPEC["wraith"]={"pre":arms_off(A,.05),"tear":2}
SPEC["orc_archer"]["tear"]=3
def trollleg(f):
    q=f.p/f.H; i=f.bones.index("hips"); m=(q[:,1]<.27)
    for s,k in((".L",q[:,0]>-.045),(".R",q[:,0]<=-.045)): v=m&k; f.w[v,f.bones.index("shin"+s)]+=f.w[v,i]; f.w[v,i]=0
SPEC["troll"]["pre"]=trollleg
SPEC["wraith"]["tear"]=99
def axe(q,f): return far("hand.R",.09)(q,f)&(q[:,0]<-.25)   # was weiter innen liegt, ist der Rock
SPEC["dwarf"]["rigid"][0]=("hand.R",axe); SPEC["dwarf"]["pre"]=arms_off(A,.085,"R",axe)
