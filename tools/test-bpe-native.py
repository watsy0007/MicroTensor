import ctypes as c, random, struct,tempfile
l=c.CDLL(__import__('sys').argv[1]); P=c.c_void_p; I=c.c_int64
for name,args,ret in [('mt_tok_open',[c.c_char_p,I],P),('mt_tok_close',[P],None),('mt_tok_pair',[P,I,I],I),('mt_tok_score',[P,I],c.c_float),('mt_bpe_open',[P,c.POINTER(I),I],P),('mt_bpe_step',[P],I),('mt_bpe_collect',[P,c.POINTER(I)],I),('mt_bpe_close',[P],None)]:
 f=getattr(l,name);f.argtypes=args;f.restype=ret
r=random.Random(42); vocab=[bytes([i]) for i in range(256)]+[b'ab',b'ba',b'aa',b'bb',b'aba',b'bab',b'aaaa',b'abab',b'']; scores=[r.choice([-2.,0.,1.,2.]) for _ in vocab]
with tempfile.NamedTemporaryFile() as f:
 f.write(struct.pack('<I',4)+b''.join(struct.pack('<fI',s,len(v))+v for s,v in zip(scores,vocab)));f.flush();t=l.mt_tok_open(f.name.encode(),len(vocab));assert t
 for trial in range(2000):
  ids=[r.choice([97,98,256,257,258,259,264]) for _ in range(r.randrange(1,100))];ref=ids[:]
  while True:
   best=None
   for i,(a,b) in enumerate(zip(ref,ref[1:])):
    k=l.mt_tok_pair(t,a,b)
    if k>=0:
     s=l.mt_tok_score(t,k)
     if best is None or s>best[0]:best=(s,i,k)
   if best is None:break
   _,i,k=best;ref[i:i+2]=[k]
  arr=(I*len(ids))(*ids);w=l.mt_bpe_open(t,arr,len(ids));assert w
  while (k:=l.mt_bpe_step(w))==1:pass
  assert k==0;out=(I*len(ids))();n=l.mt_bpe_collect(w,out);assert list(out[:n])==ref,(ids,ref,list(out[:n]));l.mt_bpe_close(w)
 l.mt_tok_close(t)
print('2000 randomized native parity cases passed')
