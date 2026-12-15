# Independent scalar reference; standard library only.
import math
E = [[1.,2.],[3.,4.],[-1.,2.]]
def norm(x):
    r = math.sqrt(sum(v*v for v in x)/2 + 1e-5)
    return [v/r for v in x]
def rotate(x,p):
    a,b=x
    return [a*math.cos(p)-b*math.sin(p),a*math.sin(p)+b*math.cos(p)]
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def run(ids):
    x=[E[i][:] for i in ids]
    for layer in range(2):
        v=[norm(r) for r in x]
        q=[rotate(r,p) for p,r in enumerate(v)]
        y=[]
        for p,r in enumerate(x):
            scores=[dot(q[p],q[k])/math.sqrt(2) if layer else 0 for k in range(p+1)]
            weights=[math.exp(s-max(scores)) for s in scores]
            a=[sum(w*v[k][d] for k,w in enumerate(weights))/sum(weights) for d in range(2)]
            h=[u+b for u,b in zip(r,a)]
            y.append([u+b*b/(1+math.exp(-b)) for u,b in zip(h,norm(h))])
        x=y
    h=[norm(r) for r in x]
    return [dot(r,e) for r in h for e in E], [v for r in h for v in r]
if __name__ == '__main__':
    logits,h=run([0,1]); prefix,_=run([0]); print(logits); print(prefix); print(h)
