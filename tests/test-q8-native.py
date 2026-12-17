import ctypes as C
import math
import struct
import sys
lib = C.CDLL(sys.argv[1])
f = lib.mt_fp16_to_f32
f.argtypes = [C.c_uint16]
f.restype = C.c_float
for h in range(65536):
    expected = struct.unpack('<e', struct.pack('<H', h))[0]
    actual = f(h)
    assert (math.isnan(actual) if math.isnan(expected) else actual == expected and math.copysign(1, actual) == math.copysign(1, expected)), h
q = lib.mt_q8_dequant
q.argtypes = [C.c_void_p, C.c_int64, C.c_void_p, C.c_int64]
q.restype = C.c_int
values = list(range(-128,128))
scales = [0.5,-2,0,2**-24,65504,1,0.25,-0.5]
raw = b''.join(struct.pack('<e32b', s, *values[i*32:(i+1)*32]) for i,s in enumerate(scales))
src = C.create_string_buffer(raw)
dst = (C.c_float * 258)(*([12345]*258))
assert q(src,len(raw),C.byref(dst,4),256) == 0
assert list(dst)[1:-1] == [v*scales[i//32] for i,v in enumerate(values)]
assert dst[0] == dst[257] == 12345
for size,n in [(33,32),(35,32),(34,31),(-1,32),(34,-32),(0,2**63-32)]:
    before = bytes(dst)
    assert q(src,size,dst,n) != 0
    assert bytes(dst) == before
assert q(None,34,dst,32) != 0
assert q(src,34,None,32) != 0
assert q(None,0,None,0) == 0
print('M4.2.1 native: 65536 FP16 patterns and Q8_0 tests passed')
