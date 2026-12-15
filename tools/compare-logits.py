import argparse, math
from itertools import zip_longest
p=argparse.ArgumentParser(); p.add_argument('reference'); p.add_argument('actual'); p.add_argument('--vocab',type=int,default=32000); p.add_argument('--atol',type=float,default=1e-4); p.add_argument('--rtol',type=float,default=1e-4); a=p.parse_args()
assert a.vocab>0 and a.atol>=0 and a.rtol>=0
bad=0; count=0; r=[]; s=[]
with open(a.reference) as f, open(a.actual) as g:
    for x,y in zip_longest(f,g):
        if x is None or y is None: raise SystemExit('length mismatch')
        px,ix,v=x.split(); py,iy,w=y.split(); v,w=float(v),float(w)
        if (int(px),int(ix)) != divmod(count,a.vocab) or (px,ix)!=(py,iy): raise SystemExit('index mismatch')
        if not all(map(math.isfinite,(v,w))): raise SystemExit('nonfinite logits')
        r.append(v); s.append(w); count+=1
        if len(r)==a.vocab:
            d=[abs(x-y) for x,y in zip(r,s)]; failures=sum(z>a.atol+a.rtol*abs(x) for z,x in zip(d,r)); bad+=failures
            ri=max(range(len(r)),key=r.__getitem__); si=max(range(len(s)),key=s.__getitem__)
            den=math.sqrt(sum(x*x for x in r)*sum(x*x for x in s)); cos=sum(x*y for x,y in zip(r,s))/den if den else float(r==s)
            print(f'pos={int(px)} max={max(d):.8g} rmse={math.sqrt(sum(x*x for x in d)/len(d)):.8g} cosine={cos:.10f} argmax={ri}/{si} failures={failures}')
            r=[]; s=[]
if not count or r: raise SystemExit('empty or incomplete position')
raise SystemExit(bool(bad))
