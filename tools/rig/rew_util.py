import numpy as np
def pd(p,a,b): d=b-a; t=np.clip((p-a)@d/max(d@d,1e-12),0,1); return np.linalg.norm(p-a-t[:,None]*d,axis=1)
