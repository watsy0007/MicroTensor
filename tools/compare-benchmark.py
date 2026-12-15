import argparse, math, statistics, json
from pathlib import Path

def read(path):
    trials, meta, current = {}, {}, None
    for line in Path(path).read_text().splitlines():
        if '=' not in line: continue
        k,v=line.split('=',1)
        if k=='trial':
            i=int(v)
            if i in trials: raise ValueError('duplicate trial')
            current=trials[i]={}
        elif k=='peak_rss_bytes' or current is None: meta[k]=float(v)
        else: current[k]=float(v)
    if sorted(trials)!=[0,1,2,3]: raise ValueError('expected warmup + three trials')
    out={}
    for k in ('prefill_s','decode_s','prefill_tok_s','decode_tok_s'):
        vals=[trials[i][k] for i in (1,2,3)]
        if not all(math.isfinite(x) and x>0 for x in vals): raise ValueError(k)
        out[k]=statistics.median(vals)
    out['peak_rss_bytes']=int(meta['peak_rss_bytes'])
    if out['peak_rss_bytes']<=0: raise ValueError('invalid RSS')
    return out

def main():
    p=argparse.ArgumentParser(); p.add_argument('directory',type=Path); a=p.parse_args()
    results={}
    for n in (8,32,128):
        m=read(a.directory/f'mt-{n}.txt'); c=read(a.directory/f'ref-{n}.txt')
        results[n]={'microtensor':m,'llama2_c':c,'reference_decode_speedup':c['decode_tok_s']/m['decode_tok_s'],'reference_prefill_speedup':c['prefill_tok_s']/m['prefill_tok_s']}
    print(json.dumps(results,indent=2))
if __name__=='__main__': main()
