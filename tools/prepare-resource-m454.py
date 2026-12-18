from pathlib import Path
import shutil

root = Path("resource-src")
if root.exists():
    shutil.rmtree(root)

shutil.copytree("src", root)


def replace_once(text, old, new):
    count = text.count(old)
    if count != 1:
        raise RuntimeError(
            f"expected one match, got {count}: {old}"
        )
    return text.replace(old, new, 1)


def instrument_haskell(path, kind, expected_allocs, expected_frees):
    p = root / path
    s = p.read_text()

    s = replace_once(
        s,
        "import Foreign.Marshal.Alloc (mallocBytes, free)\n",
        "",
    )

    # Rename only the allocation calls in this module.
    import re

    s, allocs = re.subn(
        r"\bmallocBytes\b", "trackedMalloc", s
    )
    s, frees = re.subn(
        r"\bfree\b", "trackedFree", s
    )

    assert allocs == expected_allocs, (path, allocs)
    assert frees == expected_frees, (path, frees)

    s += f'''

-- M454 test-only resource instrumentation.
foreign import ccall "mt454_alloc"
    resourceAlloc :: Int -> CInt -> IO (Ptr a)

foreign import ccall "mt454_free"
    resourceFree :: Ptr a -> CInt -> IO ()

trackedMalloc :: Int -> IO (Ptr a)
trackedMalloc n = resourceAlloc n {kind}

trackedFree :: Ptr a -> IO ()
trackedFree p = resourceFree p {kind}
'''

    p.write_text(s)

    print(
        path,
        "alloc_sites=", allocs,
        "free_sites=", frees,
    )


instrument_haskell(
    "GGUF/Operations.hs",
    kind=0,
    expected_allocs=1,
    expected_frees=1,
)

instrument_haskell(
    "GGUF/Activation.hs",
    kind=1,
    expected_allocs=3,
    expected_frees=3,
)

s = Path("native/gguf_map.c").read_text()

s = replace_once(
    s,
    '#include "gguf_map.h"',
    '#include "gguf_map.h"\n'
    '#include "resource_m454.h"\n'
    '#include <assert.h>',
)

s = replace_once(
    s,
    "m->fd = fd;\n    return m;",
    "m->fd = fd;\n"
    "    mt454_acquire(2);\n"
    "    return m;",
)

s = replace_once(
    s,
    "munmap(m->data,m->size); close(m->fd); free(m);",
    """
    int unmap_rc = munmap(m->data,m->size);
    int close_rc = close(m->fd);
    if (unmap_rc != 0 || close_rc != 0)
        abort();
    free(m);
    mt454_release(2);
    """.strip(),
)

(root / "gguf_map.c").write_text(s)

print("GGUF Mapping instrumentation: OK")
print("M454 RESOURCE SOURCE: READY")
