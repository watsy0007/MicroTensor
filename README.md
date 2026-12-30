# MicroTensor

A minimal MicroHs inference engine: Haskell expresses models, tensor operations,
compiler passes and execution plans; C and Metal implement hardware kernels.
Supports GGUF, quantized CPU inference, persistent KV cache and generated kernels.

## Build and run

In the Docker/Nix development shell, run `make toolchain` if needed and
`make toolchain-info` to inspect the compiler and RTS. The flake lock pins the
source revision; the installed MicroHs version is detected automatically.
Set `QWEN` and `SMOL` to the respective GGUF model paths.

```sh
make cpu
./build/generate-gguf "$QWEN" --prompt 'Artificial intelligence is' --steps 64 --mode dual
make metal-export
```

On the Apple Silicon host (macOS 15 or later), install `pkgconf`, `pcre2` and
`icu4c` with Homebrew. MicroHs is not required on the host.

```sh
make metal
./build/macos/generate-gguf "$SMOL" --prompt 'Once upon a time' --steps 64 --backend metal
```

Repeat `make metal-export` after changing Haskell sources or generated widths.
`MT_KERNELS=native` (default) or `generated` selects the operator implementation.
Leave `MT_GENERATED_OPS` unset for normal use. `WIDTHS` defaults to
64, 128, 576 and 1024; other models may require additional widths.
The default transformer plan is unified; split and legacy paths are retained
for independent parity checks.

## Prefill scheduling

Generation requests only the final prompt logits (`LastLogits`). The session
API also supports `AllLogits` for validation and callers needing every row.
CPU defaults to layer-major prefill (up to 32 tokens per chunk); Metal defaults
to token-major command-buffer batching (8 tokens per chunk, LastLogits only).
Metal AllLogits and both backends' decode retain the single-token execution path.
Set `MT_CPU_PREFILL=token` or `MT_METAL_PREFILL=token` for reference scheduling.
Explicit `layer` (CPU) and `chunk` (Metal) select the optimized schedules.
Benchmark scripts default to all logits for historical comparisons; pass
`--logits last` for generation-style prefill.

## Architecture

- `src/`: tensor expressions, model compiler, GGUF, runtime and backends.
- `native/`: C kernels, Metal execution and tokenizer support.
- `app/`: generation, code generation and validation entry points.
- `tests/`, `tools/`: correctness and performance checks.
- `mk/`: production build rules; `mk/reference/` retains independent historical checks.

## Validation and performance

See [C3 acceptance](docs/c37-acceptance.md) for the Docker and macOS stages.
Run `python3 tools/final-c3.py core` for the model-free suite.

| Command | Purpose |
| --- | --- |
| `make test-ad` | Public expressions, reference compilation and autodiff |
| `make test-training` | [Native CPU training](docs/training.md), gradients, optimizer state and XOR convergence |
| `make test-lm` | [Character LM training](docs/training.md#m145--character-language-model-training), UTF-8 batches and bitwise resume |
| `make test-lm-export` | [FP32 GGUF export and generation](docs/training.md#m146--gguf-export-and-generation), Unicode and rolling context |
| `make check-m14` | [Tiny Transformer acceptance](docs/training.md#m147--profiling-and-acceptance), serial profiling, resume, export and CPU inference |
| `make bench-lm` | Benchmark six CPU presets and check checkpoint parity. See [M15 results](docs/training.md#m15-acceptance-results) for the Mac comparison. |
| `make test-mnist` | Offline training and IDX contracts |
| `make check-mnist` | Download or verify MNIST and train both CPU classifiers |
| `make check-resume` | Compare uninterrupted and resumed MNIST checkpoints byte for byte |
| `make inspect-training` | Static MNIST training plans, no dataset required |
| `make profile-training` | Native CPU stage timings and checkpoint parity |
| `make compare-adam` | Paired reference and specialized MNIST training with exact checkpoint comparison |
| `make compare-multi-output` | Compare separate and fused Adam loops with direct output binding |
| `make test-native-compile` | Persistent native CPU sessions and FFN parity |
| `make test-aot` | Generated C parity and Metal test artifacts in Docker |
| `make test-aot-metal` | Run exported kernels on macOS after test-aot |
| `make test` | Compiler and plan contracts, no models |
| `make smoke-cpu` / `make smoke-metal` | Short native/generated sequence parity |
| `make check-cpu` / `make check-metal` | Full logits, reset, sequence and plan parity |
| `make metal-check` | Six independent native Metal tests |
| `make bench-cpu` / `make bench-metal` | Runtime performance measurements |

Full runtime validation writes a fresh directory under `benches/validation` with
`summary.json`. Use `python3 tools/validate-runtime.py --backend cpu --dry-run`
to inspect the matrix. Benchmarks reuse default output paths; preserve previous
results before rerunning.

Historical standalone tests are not part of the production build or full runtime
matrix. Run them from the repository root using their recipes in `mk/reference/`.
Use a separate checkout for historical builds to avoid shared build artifacts.
See `DESIGN.md` and `docs/` for design history; retired experiments can be recovered
from Git.

## Code navigation

See also the [native interfaces](native/README.md), [validation tools](tools/README.md)
and [reference build rules](mk/reference/README.md).

See [current architecture](DESIGN.md), [compiler and mathematics](docs/compiler-and-math.md),
and [historical records and renamed modules](docs/history/README.md).
The model-free compiler test entry point is `tests/TestCompilerContracts.hs`;
its fixtures are in `tests/CompilerCases.hs`, and its AOT generator is
`app/GenerateCompilerTestKernels.hs`. Historical target names, binary paths,
log labels and native ABI symbols remain stable.

C2 runtime acceptance is recorded in [C2 history](docs/history/C2.md).
Generated source byte parity and controlled performance parity remain unverified.
The archived summary IDs in this snapshot differ from that report.

## M8.4 validation

Run `make test-gemm` for model-free CPU projection checks. Full checks include
one unified schedule comparison per backend (35 + 8 prompt tokens and one
decode), for 76 model processes total. Smoke stays at four. Full checks hash
the two GGUF files and binaries before testing. Runtime host tools are recorded
when available. The host compiler version alone cannot identify exported C.
Successful runs retain benchmark.log and summary.json. Failures retain diagnostic
files. Use `--keep-outputs` with validate-runtime.py for cross-backend comparisons.

Run `make bench-last-cpu` or `make bench-last-metal` to measure generation-style
prefill separately from historical AllLogits runs. Archive the output before
repeating. Compare matched hardware, models, compiler options and schedules.

## M8.5 FFN prefill

FFN batching is opt-in. Use MT_CPU_FFN_BATCH=gemm for dense F32 CPU
layer-major prefill or MT_METAL_FFN_BATCH=1 for Metal chunked LastLogits.
Leave these unset for the reference FFN path. See benches/m85/{cpu,metal}
for measured ratios. CPU results cover Smol only. The final-m85.py scripts
overwrite these summaries when rerun.

## M9.1 Reverse-mode AD

Run `make test-ad` with MicroHs. No weights or Metal export are needed.
Build derivatives inside the same Graph, before running it or applying CSE.

```haskell
import Tensor
import Autodiff

example :: Graph Tensor
example = do
    x <- input [2] [2,3]
    loss <- mul x x >>= sumAlong 0 >>= reshape []
    grad loss x  -- [4,6]
```

Use `gradients loss xs` for multiple targets and `vjp y seed xs` for
non-scalar outputs. The seed must match the output shape exactly.
Sum and mean keep the reduced axis. Reshape a one-element loss to [].
Gradients are with respect to graph nodes, even when storage is shared.
The pass supports unary and binary arithmetic, broadcast, views (reshape,
expand, permute), sum, mean and rank-2 matmul. Maximum, slice and prefix
attention fail on active paths. Unconnected inputs receive zeros.
This initial implementation uses list lookups for small graphs. Tests run
on the reference CPU interpreter. No optimizer or training runtime is included.

## M9.2 Gradient checks

Run `make test-ad` for both exact contracts and numerical checks.
The helper in tests/GradientCheck.hs takes a name, input shape and values,
a graph function, output shape and a fixed seed. It checks every input
coordinate of the VJP against central differences of the scalar dot product
of the seed and the function output. This dot product uses host arithmetic
outside the tensor graph. Inputs should be small, smooth and away from
domain boundaries.

The FP32 step is 0.005 times max(1, abs(x)), using the actual rounded
endpoint distance as denominator. Each component must be finite and
satisfy abs(a-b) <= 1e-4 + 5e-4 * max(abs(a), abs(b)). A failure lists
the flat input index, AD value and numerical estimate. The reference CPU
executes both paths, so these checks do not establish backend parity.

## M10.1 Matrix expressions

Use one lower call for a whole formula so repeated terms can share graph
nodes. Shape checks run during lowering. The existing Graph API still works.

```haskell
import Tensor
import Expr (Expr(Ref), lower, (|@|), transposeE)
import NN (linearE, siluE)

-- x is [batch,in], w is [out,in].
project x w = lower (Ref x |@| transposeE (Ref w))

-- linearE takes weights first and accepts activations of shape [...,in].
ffn gate up down x =
    let h = siluE (linearE gate x) * linearE up x
    in x + linearE down h

block gate up down x = lower (ffn (Ref gate) (Ref up) (Ref down) (Ref x))
```

transposeE requires rank 2. See M10.4 for |@| shapes. For explicit views use
reshapeE, permuteE and expandE. These operations lower to existing graph
primitives and use the same reverse pass. Run make test-ad and make test.

## M10.2 Array literals and total reduction

```haskell
import MicroTensor

x = vector [1,2,3]
y = vector [4,5,6]
z = x * y + 2
loss = sumAll z

main = eval loss >>= print  -- Right [38.0]
```

Use scalar 2 for a scalar, matrix [[1,2],[3,4]] for a rectangular matrix,
or tensor [2,2] [1..4] for flat row-major data. Eval runs the reference
CPU and returns Either String [Float] in IO. Invalid sizes, ragged rows
and empty dimensions fail during lowering. Shape [] holds one scalar.
The total reduction sums in logical row-major order and returns shape [].

These constructors describe small immutable constants. Equal literals can
share a node within one lower call. For independent differentiation targets
create distinct Tensor.input handles and use Expr.Ref. Large model weights
should continue to use the existing storage path. Run make test-ad for
the expression and gradient tests.

## M10.3 Public math API

For unqualified formulas, hide the five overlapping Prelude names.

```haskell
import Prelude hiding (exp, log, sqrt, sum, maximum)
import MicroTensor

softmax x =
    let e = exp (x - maximum (-1) x)
    in e / sum (-1) e

main = eval (softmax (vector [1000,1001])) >>= print
```

Alternatively use `import qualified MicroTensor as M` and write
`M.eval (M.meanAll (M.vector [1,2,3]))`. This keeps Prelude names available.

Axis reductions sum, mean and maximum keep the reduced dimension at size 1.
Negative axes count from the right. sumAll and meanAll return shape [].
Use reshape, expand and permute for views. transpose requires rank 2. See M10.4 for matmul. Unsupported abs and signum now fail during
lowering through Left. Maximum supports forward evaluation only, so the
handwritten softmax example cannot be differentiated through its maximum.
Use MicroTensor.NN.softmax for a differentiable version.
See tests/TestPublicMath.hs for formulas exercised by make test-ad.

## M10.4 Vector and shared matrix products

Both `MicroTensor.matmul` and `|@|` contract the last left axis with the
first right axis. The right operand is shared across all leading dimensions.

| Left | Right | Result |
|---|---|---|
| [K] | [K] | [] |
| [M,K] | [K] | [M] |
| [K] | [K,N] | [N] |
| [M,K] | [K,N] | [M,N] |
| [...,M,K] | [K,N] | [...,M,N] |
| [...,M,K] | [K] | [...,M] |

```haskell
import MicroTensor

v = vector [1,2,3]
a = matrix [[1,2,3],[4,5,6]]
main = do
    eval (v |@| v) >>= print            -- Right [14.0]
    eval (matmul a v) >>= print         -- Right [14.0,32.0]
    eval (v |@| transpose a) >>= print  -- Right [14.0,32.0]
```

Only promoted vector axes are removed. Existing singleton axes stay intact.
Scalars, incompatible contraction sizes and batched right operands fail
during lowering. The low-level Tensor.matmul still takes two matrices.
Leading dimensions flatten into rows for one MatMul, then reshape back.
The existing reverse pass accumulates shared weight gradients over all rows.

## M10.5 Pure neural network expressions

```haskell
import MicroTensor
import MicroTensor.NN

ffn norm gate up down x =
    let h = rmsnorm 1e-6 norm x
        g = linear gate h
        u = linear up h
    in x + linear down (swiglu g u)
```

Here ffn is a user-defined example. Use norm [d], gate and up [hidden,d],
down [d,hidden] and input [...,d]. The expression follows ordinary
broadcasting rules. It does not enforce the stricter shape checks of
Model.FFN.ffn. The optimized model plan is unchanged.

- linear takes weights [out,in] first, then activations [...,in].
- swiglu takes projected activations and computes silu gate * up.
- rmsnorm takes epsilon, scale and input. Use scalar eps for a Float variable.
- softmax takes an axis and input. Use softmax (-1) for the final axis.
  Its common shift is detached during AD. Ordinary maximum is forward-only.

Run make test-ad to compare this formula with the Graph reference and check
the input and gate gradients using central differences.

## M10.6 Functional reverse-mode differentiation

```haskell
import MicroTensor
import MicroTensor.Autodiff
import MicroTensor.NN (linear)

square x = sumAll (x * x)

loss w =
    let d = linear w (vector [1,2]) - vector [1,2]
    in meanAll (d * d)

main = do
    let x = vector [1,2,3]
        w = matrix [[1,1],[2,2]]
    eval (grad square x) >>= print       -- Right [2.0,4.0,6.0]
    valueAndGrad loss w >>= print        -- Right (10.0,[2.0,4.0,4.0,8.0])
    eval (w - 0.01 * grad loss w) >>= print
```

Both functions differentiate one argument and require a scalar result
(shape [], including for a single-element vector reduced with sumAll).
Only uses of the bound argument contribute to its derivative. Equal
literals captured by the function remain independent.

- grad returns an expression with the argument's shape. Errors surface at
  lowering. Within one scope, repeated gradients with structurally equal
  arguments and bodies can reuse the same result.
- valueAndGrad executes one reference CPU graph and returns
  IO (Either String (Float, [Float])). The gradient is flat and row-major.
- Use MicroTensor.NN.softmax, logSoftmax and crossEntropy for differentiable
  classification. For multiple targets or a custom seed use
  Autodiff.gradients or Autodiff.vjp in the lower-level Graph API.

Run make test-ad for the functional examples and make test for graph contracts.

## M10.7 Explicit sharing and reusable CPU graphs

```haskell
import MicroTensor
import MicroTensor.Autodiff (grad)
import qualified MicroTensor.Compile as C

loss x = sumAll (x*x)
twice x = share x (\y -> y + y)

main = case C.compile [3] (twice . grad loss) of
    Left err -> putStrLn err
    Right p -> do
        C.run p [1,2,3] >>= print   -- Right [4.0,8.0,12.0]
        C.run p [-1,0,4] >>= print  -- Right [-4.0,0.0,16.0]
```

Since C3.2, a repeated expression such as `let y = model x in meanAll (y*y)`
can share a sequential model without a final explicit binding. The compiler
compares share and grad bodies using lexical variable levels. Captured
variables retain their original levels. Each grad argument still gets a
fresh differentiation target when lowered.

C3.3.4 stores one operand for structurally equal sides of elementwise
`+`, `-`, `*` and `/` when equality is known without opening a binding.
Lowering still emits the original binary operation with two edges. Both
edges contribute to reverse mode. Signed zeros remain distinct and NaN
literals do not compare equal.

Explicit share evaluates its input at graph construction even when unused
and starts a fresh cache for its body. Keep it at layer boundaries and for
deep fan-out involving share or grad. Those bodies are compared only during
lowering, when their scope is known. Sharing can change FP32 adjoint
accumulation relative to a previously duplicated graph.

C.compile lowers and validates a single-input function once. Keep the opaque
Program and call C.run with flat row-major values matching the fixed shape.
Each call binds new data and allocates fresh reference CPU buffers. There
is no native code generation, global cache or model runtime change here.

Run make test-ad for correctness and make bench-expr for model-free timings.
The benchmark checks output ids and node counts. It reports the median of
five runs after one warm-up, including process startup, graph construction
and validation. It does not execute tensor kernels. Compare tree and gradient
cases with their shared variants on the same machine. The array case compares
equal 32768-element literals during structural sharing.

## M10.8 Multi-layer FFN validation

Use sequential from MicroTensor.NN for a stack of pure layers. It applies
the functions from left to right. For example, given the M10.5 ffn and
weights, define a repeated block as follows.

```haskell
block = ffn norm gate up down
model = sequential (replicate 8 block)
```

Each layer receives a reference to the previous result through share.
This bounds repeated structural comparison across layers. Sharing is
strict during lowering, even if a layer ignores its input. Equal constants
can occupy separate nodes across layers. The empty sequence is identity.

Run the following from the project root with MicroHs and Python + NumPy.

```sh
make test-ad
make test
make validate-m10
```

The last target runs a small dense residual FFN on two alternating [2,2]
inputs, with hidden size 3 and identical weights across layers. Raw
composition is limited to 1, 2 and 4 layers because structural comparison
can become expensive. The sequential cases also cover depth 8.

- Forward outputs use a NumPy float64 reference. Input gradients of the
  mean squared output use central differences with step 1e-5. Tolerances
  are 2e-5 absolute and 2e-4 relative. Direct and compiled CPU outputs
  must also agree exactly as Haskell Float values.
- The suite checks output shape, three forward projections per layer,
  and at most a doubling of sequential graph nodes as depth doubles.
  Node counts do not bound the time taken by list-based graph passes.
- build_ms measures one graph build and validation. eval_ms includes
  lowering and reference execution. run_ms uses a previously prepared
  graph with a fresh input. Both execution columns show median process
  CPU times over five calls after one warm-up. Timings are diagnostic,
  with no speed threshold. They do not measure native kernels or Metal.

## C3.5.1 Native CPU sessions for expressions

Use `MicroTensor.Compile` for reference execution. Its optional `compileArena`
plans FP32 buffer reuse and keeps the same `run` interface. For repeated native
execution, link the storage, session and kernels C objects as shown by
`make test-native-compile`. Reference-only programs keep their existing build.

```haskell
import MicroTensor
import MicroTensor.Autodiff (grad)
import qualified MicroTensor.Compile.NativeCPU as N

main = case N.compile [3] (grad (\x -> sumAll (x*x))) of
    Left err -> putStrLn err
    Right p -> N.withSession p $ \s -> do
        N.run s [1,2,3] >>= print    -- Right [2.0,4.0,6.0]
        N.run s [-1,0,4] >>= print   -- Right [-2.0,0.0,8.0]
```

Compile once per input shape. The immutable program holds a StorageCPU plan.
Each session owns a separate input buffer and prepared commands. Use the session
only inside its callback. Each run checks the flat input length, copies it into
the session and returns a flat row-major result. An input length error leaves
the session reusable. Calls on one session are serialized.

This path uses the existing fused CPU interpreter and native kernels. It does
not emit model-specific C or Metal code. FP32 arithmetic may differ from the
reference backend. The test compares two inputs per FFN case with an absolute
tolerance of 2e-5, including the first native result.

### C3.5.2 Native timing breakdown

Run `make test-native-compile`, then repeat `./build/obj/tests/native-compile`
to compare independent processes. Times are CPU milliseconds. Each case uses
a fresh program and session. The first three measurements are single samples.

| Column | Work measured |
|---|---|
| compile_ms | Lower the expression, optimize and force the native plan |
| setup_ms | Enter the prepared session, including bindings and command setup |
| first_ms | First native call, including any deferred work |
| reference_ms | Median of five subsequent reference calls |
| native_ms | Median of five subsequent native calls |

Execution includes list input and output copies. Session teardown and reference
compilation are excluded. Compare the sum of the first three columns for a
single request. Use native_ms for repeated calls within the same session.

### C3.5.3 Program shapes and input binding

Both compiler modules export `inputShape` and `outputShape` on their opaque
programs. These queries use validated graph metadata and require no session
or sample data. An unused argument still has its declared shape.

```haskell
import MicroTensor
import qualified MicroTensor.Compile as C

main = case C.compile [2,3] transpose of
    Left err -> putStrLn err
    Right p -> print (C.inputShape p, C.outputShape p)  -- ([2,3],[3,2])
```

| Entry point | Inspect | Execute |
|---|---|---|
| C.compile | C.inputShape p, C.outputShape p | C.run p xs |
| C.compileArena | C.inputShape p, C.outputShape p | C.run p xs |
| N.compile | N.inputShape p, N.outputShape p | N.withSession p (\s -> N.run s xs) |

Here N denotes `MicroTensor.Compile.NativeCPU`. For repeated native calls keep
the session open as shown above. A scalar has shape `[]` and takes one element.
A single-element vector has shape `[1]`. Each run accepts exactly the product
of the input dimensions in row-major order. Short and long lists return
`Left "compiled input size mismatch"` before execution. Excess input is
detected at the first extra cell, without consuming the rest of the list.

### C3.5.4 Ahead-of-time Expr kernels

`make test-aot` builds the source generator, compiles its C output, links an
independent kernel table and checks generated execution against the reference
CPU. It also writes `build/obj/tests/expr.metal` for inspection on macOS.
The generator and consumer share the program definitions in `tests/AOTCases.hs`.

```haskell
import qualified MicroTensor as M
import qualified MicroTensor.Compile.AOT as A

program = A.compile [2,3] (\x -> x + M.sum 1 (x*x))

main = case program of
    Left msg -> error msg
    Right p -> putStr (A.emitC [p])
```

Emit all programs for one binary together. Compile the resulting C file with
`-ffp-contract=off` and link that object once with the CPU storage runtime.
Include `native/generated_elementwise.h` when compiling the MicroHs consumer.
See the TestAOT recipe in `mk/tests.mk`. In the consumer, import
`MicroTensor.Compile.GeneratedCPU` qualified as G and reuse the same definition.

```haskell
runExample p = do
    available <- G.linked p
    if available then G.withSession p $ \s -> do
        G.run s [1..6] >>= print
        G.run s [6,5..1] >>= print
    else error "regenerate the C kernel table"
```

A.compile constructs the host plan. A.launchCount counts generated calls
before deduplication. A program consisting only of views or MatMul can have
zero launches. The linked table uses structural kernel keys. Missing keys
fail during preparation. Plain tasks continue using StorageCPU. The generator
and ordinary NativeCPU applications do not link the generated symbols.

| Operation | Route |
|---|---|
| Fused elementwise expressions | Generated scalar kernels |
| Eligible rank-two last-axis reductions and row epilogues | Generated reduction or row kernels |
| MatMul, copies, fills and remaining reductions | Existing CPU commands |
| Aliased views | Host layout metadata |

A.emitMetal emits the same kernel subset as Metal source. The current Expr
API does not provide a Metal host runner, bindings or a complete GPU schedule.
Row kernels require one SIMD group per row. Device buffer limits and 32-bit
index bounds need checking before dispatch. This export is independent of
the existing transformer Metal path.

### C3.5.5 Run the generated Metal kernels on macOS

Run `make test-aot` in Docker. It exports expr.c, expr.metal and
expr-launches.h to build/obj/tests from the same plans. On the Mac, run
`make test-aot-metal` in that checkout. The host needs Xcode's Metal tools.
The target rebuilds AIR, links a metallib and loads that file on the GPU.
Host objects use separate filenames so the Linux objects remain usable.

The test compares every dispatch against the matching generated C function
on two bounded positive input patterns. It checks GPU completion, finite
outputs, an output guard and absolute error <= 2e-5 + 2e-5 * abs(reference).
The current fixtures contain 23 distinct kernels and 57 calls, giving 114
comparisons. This checks dispatch and arithmetic in isolation. It does not
exercise a complete GPU graph, model weights, exceptional values or timing.

The M5 host run for C3.5.5 passed all 114 checks across 57 launches and
23 unique kernels. The maximum absolute difference from generated C was
`1.1920929e-07`. This is an observed result for these fixtures, not a new
acceptance threshold.
