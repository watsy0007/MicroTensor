"""Small independent GGUF v3 fixtures; no external packages."""
import struct
import subprocess
import sys
import tempfile
from pathlib import Path


def pack(fmt, *values):
    return struct.pack('<' + fmt, *values)


def string(s):
    b = s.encode()
    return pack('Q', len(b)) + b


def fixture(path, arch, fault=None):
    d, f, h, j, k, n = 32, 64, 2, 1, 32 if arch == 'qwen3' else 16, 8
    meta = [('general.architecture', 8, string(arch))]
    for key, val in [('embedding_length', d), ('feed_forward_length', f), ('block_count', 1), ('attention.head_count', h), ('attention.head_count_kv', j), ('attention.key_length', k), ('attention.value_length', k), ('context_length', 64)]:
        meta.append((arch+'.'+key, 4, pack('I', val)))
    meta += [(arch+'.attention.layer_norm_rms_epsilon', 6, pack('f', 1e-5)), ('tokenizer.ggml.tokens', 9, pack('IQ', 8, n)+b''.join(string(str(i)) for i in range(n)))]
    weights = [('token_embd.weight', [d,n]), ('output_norm.weight',[d])]
    if arch == 'qwen3':
        weights += [('output.weight',[d,n])]
    weights += [('blk.0.'+name+'.weight', shape) for name,shape in [('attn_norm',[d]),('attn_q',[d,h*k]),('attn_k',[d,j*k]),('attn_v',[d,j*k]),('attn_output',[h*k,d]),('ffn_norm',[d]),('ffn_gate',[d,f]),('ffn_up',[d,f]),('ffn_down',[f,d])]]
    if arch == 'qwen3':
        weights += [('blk.0.attn_q_norm.weight',[k]),('blk.0.attn_k_norm.weight',[k])]
    if fault == 'missing': weights.pop()
    if fault == 'extra': weights.append(('extra.weight',[32]))
    if fault == 'shape': weights[0] = (weights[0][0],[d,n+1])
    desc, payload = b'', bytearray()
    for name, shape in weights:
        import math
        ty = 1 if fault == 'type' and name == 'token_embd.weight' else (8 if arch == 'qwen3' and len(shape)==2 and shape[0]%32==0 else 0)
        payload.extend(bytes((-len(payload))%32))
        desc += string(name)+pack('I',len(shape))+pack('Q'*len(shape),*shape)+pack('IQ',ty,len(payload))
        size = math.prod(shape)
        payload.extend(bytes(size*2 if ty==1 else size//32*34 if ty==8 else size*4))
    header = b'GGUF'+pack('IQQ',3,len(weights),len(meta))
    body = header+b''.join(string(key)+pack('I',ty)+val for key,ty,val in meta)+desc
    path.write_bytes(body+bytes((-len(body))%32)+payload)


with tempfile.TemporaryDirectory() as tmp:
    for arch in ('llama','qwen3'):
        for fault in (None,'missing','extra','shape','type'):
            path = Path(tmp)/'model.gguf'
            fixture(path,arch,fault)
            result = subprocess.run([sys.argv[1],str(path)],capture_output=True,text=True)
            expected = fault is None
            assert (result.returncode == 0) == expected, (arch,fault,result.stdout,result.stderr)
            if expected:
                assert 'schema_validation=passed' in result.stdout
            else:
                assert {'missing':'missing:', 'extra':'unexpected:', 'shape':'shape:', 'type':'storage:'}[fault] in result.stdout
            print(arch,fault or 'valid','passed')
