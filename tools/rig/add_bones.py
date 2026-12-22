import sys; sys.path.insert(0,sys.argv[1]); from riglib import *; S=sys.argv[1]
for n in ("wolf","sheep","deer","orc_archer"):
    f=Fig(n,S+"/old/"+n+".glb"); new=[]; d=f.w.argmax(1); H=f.H
    for a,b,y in ([("shin_%s","foot.%s",.07)] if n=="orc_archer" else [("fl_low.%s","fl_paw.%s",.075),("hl_low.%s","hl_paw.%s",.085)]):
        for s in "LR":
            m=(d==f.bones.index(a%s))&(np.abs(f.p[:,1]/H-y)<.035); q=np.median(f.p[m],0); lo=(d==f.bones.index(a%s))&(f.p[:,1]<.03*H); new.append((b%s,a%s,[q[0],y*H,q[2]])); print(n,b%s,q/H,"sohle z",(f.p[lo][:,2]/H).min().round(2),(f.p[lo][:,2]/H).max().round(2),m.sum())
    add_bones(f.g,new); compact(f.g); f.g.save(S+"/try0/"+n+".glb"); g=Fig(n,S+"/try0/"+n+".glb"); print(g.bones[-4:],g.head[-2:]/H)
# Schaf steht im Modell mitten im Schritt: Hinterbeine genau auf die Knochen legen, dann stellt motion.gd sie gerade
f=Fig("sheep",S+"/try0/sheep.glb"); H=f.H; a=lambda *x:np.array(x)*H
B={"hl_up.L":((.09,.40,-.46),(.10,.22,-.455)),"hl_low.L":((.10,.22,-.455),(.14,.085,-.41)),"hl_up.R":((-.09,.40,-.52),(-.08,.23,-.60)),"hl_low.R":((-.08,.23,-.60),(-.1,.085,-.606))}
aim_bones(f.g,{k:(a(*p),np.subtract(q,p)) for k,(p,q) in B.items()}); compact(f.g); f.g.save(S+"/try0/sheep.glb"); print(Fig("sheep",S+"/try0/sheep.glb").head/H)
