import pathlib, re, sys, statistics
root = pathlib.Path(sys.argv[1] if len(sys.argv)>1 else 'benches/m401')
groups = {}
for p in sorted(root.glob('H*-*.log')):
    heap, mode, trial = p.stem.split('-')
    s = p.read_text(errors='replace')
    if 'stage=finished ' not in s:
        print('INCOMPLETE', p.name, file=sys.stderr); continue
    patterns = [r'([\d,]+) cells allocated',r'([\d,]+) max cells used',r'([\d,]+) foreign alloc\b',r'([\d,]+) GCs',r'([\d.]+)s gc expired time',r'([\d.]+)s total expired time']
    stdout = p.with_suffix('.stdout')
    stats = s + '\n' + (stdout.read_text(errors='replace') if stdout.exists() else '')
    matches = [re.search(r'^\s*' + x, stats, re.MULTILINE) for x in patterns]
    if not all(matches):
        print('MISSING RTS STATS',p.name,file=sys.stderr); continue
    groups.setdefault((heap,mode),[]).append([float(m[1].replace(',','')) for m in matches])
print('heap mode trials cells_alloc max_cells foreign_alloc GCs gc_s total_s')
for (heap,mode), rows in groups.items():
    print(heap,mode,len(rows),*(f'{statistics.median(col):.2f}'.rstrip('0').rstrip('.') for col in zip(*rows)))
