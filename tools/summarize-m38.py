"""Summarize paired process-level warm means; no automatic performance verdict."""
import pathlib, re, statistics, sys
root = pathlib.Path(sys.argv[1])
for p in (128,224):
    for b in (1,16,32):
        for metric in ('prefill_tok_s','decode_tok_s'):
            values = {}
            for mode in ('on','off'):
                means=[]
                for r in (1,2,3):
                    s=(root/f'r{r}-{mode}-p{p}-b{b}.txt').read_text()
                    v=[float(x) for x in re.findall(r'^'+metric+r'=([^\s]+)',s,re.M)]
                    if len(v)!=4 or min(v)<=0: raise ValueError((p,b,mode,r,metric,v))
                    means.append(statistics.mean(v[1:]))
                values[mode]=means
            ratios=[a/b for a,b in zip(values['on'],values['off'])]
            print(f'P{p} B{b} {metric}: on={statistics.median(values["on"]):.2f} off={statistics.median(values["off"]):.2f} paired_gain={(statistics.median(ratios)-1)*100:+.2f}% rounds={ratios}')
