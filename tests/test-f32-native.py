import ctypes as c
import struct, sys, random
lib = c.CDLL(sys.argv[1])
f = lib.mt_f32_read
f.argtypes = [c.c_void_p,c.c_int64,c.c_void_p,c.c_int64]
f.restype = c.c_int
rng = random.Random(423)
bits = [0,0x80000000,0x7f800000,0xff800000,0x7fc00001,1,0x7f800001] + [rng.getrandbits(32) for _ in range(4096)]
raw = struct.pack('<%dI'%len(bits), *bits)
src = c.create_string_buffer(b'x'+raw)
out = (c.c_uint32*(len(bits)+2))()
out[0]=out[-1]=0xdeadbeef
assert f(c.byref(src,1),len(raw),c.byref(out,4),len(bits)) == 0
assert list(out)[1:-1] == bits
assert out[0]==out[-1]==0xdeadbeef
for b,n in [(3,1),(4,2),(-4,1),(4,-1),(2**63-1,2**63-1)]:
    assert f(src,b,out,n) != 0
assert f(None,4,out,1) != 0
assert f(src,4,None,1) != 0
assert f(None,0,None,0) == 0
print('M4.2.3 native F32 bit patterns and bounds passed')
