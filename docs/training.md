# M12.1 · Native CPU training

Run `make test-training` with MicroHs. No model or dataset is needed.
The executable example in `tests/TestTraining.hs` fits y = 3x + 2.

```haskell
import MicroTensor (meanAll)
import MicroTensor.NN (linear)
import MicroTensor.Training

loss :: Loss
loss get =
    let r = linear (get "w") (get "x") + get "b" - get "y"
    in meanAll (r*r)

weights = [("w",[1,1]),("b",[1])]
inputs = [("x",[2,1]),("y",[2,1])]
program = compileSGD 0.25 weights inputs loss
```

- The two schemas declare parameters and batch inputs. Both use external
  tensors. Only parameters are differentiation targets. Use a captured Expr
  literal for a small constant or an input for frozen data supplied each step.
- Names are unique across both schemas. Reusing a name in the loss ties the
  parameter. Equal initial values never tie separate names. An unused
  parameter gets a zero gradient. The loss must have scalar shape `[]`.
- Bind flat row-major FP32 lists by name in any order. A session takes initial
  values once. Each step requires a full fixed-shape batch. Keep all uses
  inside the withSession callback. Check the outer Either for initialization
  errors and each step's Either for batch or numerical errors.
- The diagnostic valueAndGrad compiles a fresh multi-output plan per call.
  Use compile or compileSGD once for training. It lowers the loss once, uses a single
  reverse traversal, and appends simultaneous updates to the same graph.
  The session prepares two fixed bindings of that plan. They share one
  workspace. A step returns the pre-update loss and commits by swapping banks
  after checking the loss, proposed parameters and optimizer state for finiteness.
  This costs an extra scan. Initial values are checked for size only.
  Use parameters for an explicit snapshot.
- The SGD path has a constant learning rate and no optimizer slots.

## M12.2 · Classification

Use `MicroTensor.NN.crossEntropy logits targets` with raw logits of shape
`[..., classes]`. Targets must match exactly. Each row should be a one-hot
vector or a probability distribution. The caller is responsible for label
values and normalization. The reduction averages over examples.

```haskell
model v =
    let h = silu (linear (v "w1") (v "x") + v "b1")
    in linear (v "w2") h + v "b2"

loss v = crossEntropy (model v) (v "y")
```

For a row x, compute z = x - max(x), then log probabilities as
z - log(sum(exp(z))). A row-wide translation leaves both probabilities and
log probabilities unchanged, so the derivative of the stabilizing shift
can be omitted even at ties. Direct differentiation of maximum still fails.

Run `make test-training` to check extreme logits, tied maxima, rejected
broadcast targets, all 22 MLP derivatives against reference CPU central
differences, and full-batch SGD on the four XOR inputs. The reported loss
and class probabilities use the final parameter snapshot after 160 updates.
This is a small overfit test with fixed initial weights.

## M12.3 · Stateful optimizers

Use the same loss and schemas as above. Choose a rule at compile time.

```haskell
adaptiveProgram = compile (AdamW 0.001 0.9 0.999 1e-8 0.01) weights inputs loss
```

| Rule and argument order | State per parameter |
| --- | --- |
| `SGD lr` | None |
| `Momentum lr mu` | Velocity |
| `Adam lr beta1 beta2 epsilon` | First and second moments |
| `AdamW lr beta1 beta2 epsilon decay` | First and second moments |

`compileSGD lr` is equivalent to `compile (SGD lr)`. Momentum uses
`v' = mu*v + g`, then subtracts `lr*v'`. Adam uses bias-corrected moments
with epsilon outside the square root. AdamW multiplies the old parameter
by `1 - lr*decay` before subtracting the Adam update. Decay applies to all
declared parameters, including biases and parameters with a zero gradient.
To freeze a tensor, pass it as a batch input.

For each beta, the graph updates a shared scalar
`c' = beta*c + (1-beta)` from zero. In exact arithmetic this gives
`1 - beta^t` after t committed steps. All storage and arithmetic in the
training graph use FP32. Corrections, moments and parameters commit together.
Rejected batches and non-finite losses or proposed states leave the current
bank intact. Opening another session resets the optimizer.

`parameters` returns only model values. `optimizerState` copies the current
slots for diagnostics. Momentum uses `velocity/<name>`. Adam and AdamW
return `correction1`, `correction2`, then `m/<name>` and `v/<name>` in
declaration order. These names are separate from the user schema.
Both banks store the complete state. With P parameter elements, the two
Adam banks hold 6P + 4 floats, excluding workspaces, inputs and loss.

Run `make test-training` for multi-step checks against a scalar Double
reference, overflow rollback and recovery, fresh sessions and XOR training
with SGD and AdamW.

## M12.4 · MNIST on native CPU

In the Docker/Nix shell, run `make check-mnist`. No GPU or GGUF files are
required. The offline subset `make test-mnist` runs the training contracts
and synthetic IDX checks without downloading any data.

The default data directory is `models/mnist`, ignored by Git. To reuse
another directory, run `make check-mnist MNIST_DIR=/path/to/mnist`.
The preparation script accepts raw IDX or matching .gz files. For missing
files it downloads the four MNIST archives from the Google-hosted CVDF
mirror. SHA-256 checks cover the decompressed bytes. A mismatched raw file
fails verification and is left in place. The native loader also checks
big-endian headers, count, dimensions, exact lengths and class range.

For individual experiments from the project root:

```sh
make build/train-mnist
python3 tools/prepare-mnist.py
./build/train-mnist models/mnist linear 3 +RTS -H8M -RTS
./build/train-mnist models/mnist mlp 5 +RTS -H8M -RTS
```

| Model | Parameters | Optimizer | Epochs | Required correct |
| --- | ---: | --- | ---: | ---: |
| Linear 784 → 10 | 7,850 | SGD 0.25 | 3 | 9,000/10,000 |
| Linear 784 → SiLU 128 → Linear 10 | 101,770 | Adam 0.002, 0.9, 0.999, 1e-8 | 5 | 9,700/10,000 |

Each invocation starts a new training session. Linear weights and biases
start at zero. The MLP uses deterministic Xavier uniform weights and zero
biases. Each epoch visits all 60,000 training images in a deterministic
permutation, in 600 batches of 100. The native reader keeps the split as
bytes, normalizes pixels to [0,1] and produces dense one-hot targets.
`stepBuffers` checks names and exact capacities and copies each input into
the private session buffers once. Keep source buffers live and unchanged
until the call returns. Training does not construct per-image Float lists.

The test split is opened after training. A separate compiled forward plan
uses a single final parameter snapshot. The model only sees images. The
host compares logits with the labels for all 10,000 test examples. Epoch
loss is the mean of the pre-update batch losses. Epoch wall time covers
shuffling, gathering, the native input copy and optimizer steps. It excludes
file loading, plan setup and testing. Peak RSS covers the whole process,
including the MicroHs heap. Accuracy gates apply only to the fixed runs in
`check-mnist`. The default run does not write weights.

## M12.4.5 · Training checkpoints

Use the verified IDX files from the previous section. For a controlled
interruption and restart, run these commands from the project root.

```sh
make build/train-mnist
./build/train-mnist models/mnist mlp 5 --save build/mlp.ckpt --stop-step 137 +RTS -H8M -RTS
./build/train-mnist models/mnist mlp 5 --resume build/mlp.ckpt --save build/mlp.ckpt +RTS -H8M -RTS
```

Epochs and stop steps are absolute targets. Each completed epoch and an
explicit early stop replace the selected output checkpoint. A crash between
saves loses the work since the last save. A partial run skips evaluation.
The first epoch line after resume reports only the remaining batches.
Each epoch has 600 batches. Given a committed step n, the next one-based
epoch is 1 + n div 600 and the zero-based batch is n mod 600. Rebuilding
the permutation from 12345 plus the epoch reproduces the next input.

The Training API exposes `saveCheckpoint session path tag` and
`restoreCheckpoint session path tag`. Each returns the committed step as
`IO (Either String Int64)`. Use a nonempty, versioned tag that identifies
the loss, preprocessing and data schedule. Update the tag if any change.
The API checks ordered parameter/input/slot schemas and optimizer settings.
Use the same executable, backend and dataset for reproducibility. The
checkpoint does not contain the graph, data or arbitrary RNG state.

The local MTTRN01 format stores a little-endian step, metadata length and
metadata, then FP32 parameters and optimizer state in schema order, followed
by a 64-bit checksum. The checksum detects accidental corruption. Use trusted
files only. Saving writes a sibling temporary file, flushes it and renames
it over the target. Restoration validates the inactive bank under the
session lock. On failure the current parameters, optimizer state and step
remain unchanged.

`make check-resume` tests four optimizer families and compares complete
checkpoint files from separate processes for both MNIST models. The split
run pauses at step 137 and continues to step 613, crossing an epoch boundary.
The test also rejects truncated, extended and modified files.

## M12.5 · Training plan inspection and stage timing

Run `make inspect-training` for both plans without loading data. Use
`make profile-training` for the two CPU benchmarks, optionally setting
`MNIST_DIR`. To change the sample size after building, run
`python3 tools/profile-training.py models/mnist --steps 100 --trials 3`.
The script verifies the data, starts a fresh process for each measurement
and compares each complete checkpoint with an ordinary untimed run over
the same first N batches of epoch one. No checkpoint is retained.

### Reading the plan

`inspect program` returns named integer counters. Forward includes initial
bindings and loss construction. Backward covers the graph emitted by AD.
Optimizer covers the update expressions. CSE assigns a shared node to its
first occurrence. A fused task belongs to its final result, even when it
absorbs work from an earlier phase. No extra graph outputs or barriers are
inserted. Timing follows the final schedule.

- `nodes` and `unique` count logical nodes before and after CSE. Immutable
  scalar fills retain their identities. Unchanged counts do not rule out
  algebraic redundancy.
- `commands` counts scheduled entries after fusion, pruning and view
  resolution. `kernels` excludes input bindings. `fused` counts elementwise
  interpreter tasks including single operators. `macs` counts matrix
  multiply-accumulates only.
- `written_bytes` counts the FP32 results of a phase's kernels once.
  `materialized_bytes` sums the three phases. Neither measures DRAM traffic.
  `output_bytes` counts the loss and next-state results. Subtract
  `direct_output_bytes` to get the number of bytes copied after execution.
- `peak_live_bytes` sums simultaneously live arena results at the busiest
  schedule position. Aliases extend their root's lifetime. Copied outputs
  survive until readback. Direct outputs live in their destination buffers
  and contribute no arena bytes. Each phase reports its own peak, including
  values carried from earlier phases. `arena_bytes` excludes alignment padding.
- `bank_bytes` covers one set of parameters and slots. Session payload
  includes two banks, one arena, duplicated
  literal inputs, the private input batch and scalar loss buffer. It excludes
  caller buffers, dataset, interpreter stacks, descriptors and runtime heap.
  Use process RSS for the overall footprint.

### Reading the timing table

`profileBuffers now session values` performs one real update. Supply a
monotonic nanosecond clock. Standard steps have no timing calls. The
benchmark reports the median of per-trial means in microseconds per batch.
Shares divide these medians by their sum. No warmup batches are discarded.

Gather covers native batch conversion, bind copies it into the session,
and forward, backward and optimizer time contiguous command groups. Output
copies any remaining results. Check reads the loss and scans proposed state for finite
values. Other covers the remaining time within the profiled storage call,
including pinning, validation and command grouping. The sum excludes outer
loop work, reporting, initialization, checkpoint I/O and evaluation.
Instrumentation adds overhead. Use `make check-mnist` for throughput.

## M12.5.4 · Native CPU Adam and AdamW

The public `compile` function enables specialization for Adam and AdamW.
`compileReference` retains the original graph depth and interpreter. Both
use the same Haskell optimizer formulas, state layout and checkpoint format.
SGD and Momentum continue to use the ordinary CPU plan.

Only parameter output expressions can fuse one extra level. This keeps the
second-moment division inside the weight update. At session preparation the
backend matches the scheduled first moment, second moment and weight update
for each parameter. It verifies scalar broadcasts and dense operands, and
accepts rank-two strided gradients including transposes. Unsupported patterns
use the interpreter. The separate loops also serve as the fusion baseline.
Keep FP contraction disabled as in the default kernel build.

`plan.optimizer.specialized` reports eligible tasks. The example MLP has
four trainable tensors and twelve matches. Inspect the two plans separately:

```sh
./build/train-mnist --reference --inspect mlp
./build/train-mnist --inspect mlp
make compare-adam
```

The Adam benchmark uses copied outputs on both sides. It runs the same first 100 batches in fresh processes alternating
reference and native order across three pairs. It measures whole epoch
segments without profiling, then repeats with profiling for optimizer time.
Each row reports the median per-step duration. Speedup is reference divided
by native time. All twelve checkpoints must match byte for byte. To use a
custom data directory set `MNIST_DIR`. Run performance tests one at a time.

## M12.5.5 · Backward GEMM

On AArch64 NEON the CPU runtime computes eight rows by eight columns at
a time for products such as Xᵀ dY. The left row stride and right column
stride must both be one, with M, K and N at least eight. Each lane sums
one output in ascending K order with FP contraction disabled. Remaining
rows and columns use the original strided kernel. No packing is required.

Run `make test-gemm` for tile boundaries and exact comparisons against
scalar products. Run `make compare-backward-gemm` separately for the MLP
benchmark. Both executables enable native Adam. Only the reference session
object disables the tile with `MT_DISABLE_BACKWARD_GEMM`. The paired protocol
above measures full steps and the entire backward phase and compares all
twelve checkpoints byte for byte.

## M12.5.6 · Direct output binding

Each training session prepares both directions between its two banks.
By default, a unique contiguous output produced by a kernel writes directly
to its final buffer. Later commands read that buffer, including through
views with relative offsets. Inputs, views and repeated output IDs use
the copy path. All destinations are pinned with the inputs during a step.
The session switches banks only after checking the loss and proposed state.
M15.3 removes redundant storage for direct outputs and multi-output readback.

Use `compileCopied` or the MNIST flag `--copy-outputs` to keep explicit
copies and separate optimizer loops. Run `make compare-direct-outputs`
for paired MLP measurements of complete steps and the output interval.
Both runs use separate optimizer loops. The benchmark checks all twelve
checkpoints and verifies that all MNIST
MLP results are bound directly in the optimized plan. When there are no
copies, the output interval measures only dispatch and timing overhead.

## M12.5.7 · Multi-output Adam and AdamW

With direct binding, the CPU backend can update both moments and the
weight in a single pass per parameter. It matches the same gradient in
both moment expressions and checks that the old state is external, both
corrections are ready and the three destinations are distinct direct
outputs. The kernel runs at the first moment while the gradient is live.
It uses scalar literals captured from the graph during preparation.
Unmatched updates keep the existing dispatch. AArch64 NEON processes
four elements at a time with a scalar tail. Keep FP contraction disabled.

`plan.optimizer.multi_output` counts fused triples. The MNIST MLP has four.
Plan counters still describe the original schedule. Each fused triple
replaces three native loops with one and leaves two empty command slots
to preserve profiling boundaries.

Use `compileSeparate` or `--separate-updates` to retain direct outputs
and disable fusion. Run `make compare-multi-output` for paired MLP
measurements of complete steps and optimizer time. Both runs bind all
outputs directly and all twelve checkpoints must match byte for byte.

### M12.5.7 CPU baseline

The [summary](../benches/baseline/m1257/summary.json) and
[benchmark log](../benches/baseline/m1257/benchmark.log) cover commit
`a394204` on Linux AArch64 with GCC 16.2.0 and MicroHs 0.18.5.0.
The table reports medians across three complete runs with batch size 100.
All runs produced identical epoch losses and test accuracy for each model.

| Model | Epochs | Train seconds | Images/s | Test accuracy |
| --- | ---: | ---: | ---: | ---: |
| Linear | 3 | 0.480 | 375,208 | 92.03% |
| MLP | 5 | 3.585 | 83,681 | 97.75% |

To reproduce, run the following from the project root without concurrent
benchmarks. Compare throughput on the same host. Each paired benchmark
uses its own reference configuration, so its speedup applies to that pair.

```sh
make test-training
make compare-adam
make compare-backward-gemm
make compare-direct-outputs
make compare-multi-output
make profile-training
make check-resume
for run in 1 2 3; do make check-mnist || exit 1; done
```

## Experimental Metal training on Apple Silicon

Run `make metal-export` in Docker, then run the following in the same
checkout on macOS with Xcode command line tools and Python 3. Use the
uncompressed dataset in `models/mnist` or pass its directory to the script.

```sh
(set -o pipefail; (make metal-training && python3 -u tools/compare-metal-training.py) 2>&1 | tee build/metal-training-tile4.log)
```

The Mac executable defaults to CPU. The comparison enables
`MT_TRAIN_METAL=1` for the MLP first-layer weight gradient only, with
batch size 100, 784 inputs and 128 hidden units. The synchronous dispatch
copies X and dY into reusable shared buffers and copies the result back.
All other operations, including optimizer updates, stay on CPU.

The first Apple M5 run with one output per thread matched CPU checkpoints
at steps 1, 613 and 3000, including resume from 137 to 613. Both reached
97.75% accuracy. Median epoch times for epochs 2–5 were 0.676864 s on CPU
and 0.654870 s with Metal (1.034x in one paired run).

The script compares CPU (tile 0), one output per GPU thread (tile 1)
and a 4×4 block per GPU thread (tile 4, selected by `MT_TRAIN_TILE=4`).
Each GPU process must report completion with the requested kernel.
The tiled path checks steps 1 and 613 and resume from 137 to 613.
All three paths then run five epochs three times in rotating order,
serially. Each final checkpoint must match the first CPU run byte for
byte. Temporary checkpoints are removed on exit. Speedups use the median
of three per-run medians over epochs 2–5 to exclude shader compilation.

On Apple M5 the three-run median epoch times were 679.389 ms on CPU,
658.276 ms for tile 1 and 645.717 ms for tile 4. All nine runs produced
identical final checkpoints and 97.75% accuracy. Tile 4 was fastest in
each trial and is now the default when Metal is enabled. Set
`MT_TRAIN_TILE=1` to repeat the scalar GPU path.

### First-layer forward experiment

```sh
(set -o pipefail; (make metal-training && python3 -u tools/compare-metal-training.py --forward) 2>&1 | tee build/metal-training-forward.log)
```

This variant compares CPU, tiled backward only and both passes on Metal.
The last mode adds `MT_TRAIN_FORWARD=1` to `MT_TRAIN_METAL=1` and checks
for both dispatch messages. The first-layer product X Wᵀ uses four FP32
accumulators per output and the same pairwise reduction as AArch64 NEON.
The same shape is also dispatched during evaluation. Forward and backward
reuse the three shared buffers, with separate copies and waits per pass.
The second layer, nonlinearities, loss and optimizer remain on CPU.

On Apple M5, median epoch times were 678.714 ms on CPU, 645.085 ms
with tiled backward only and 574.951 ms with both passes on Metal.
Both passes together gave a 1.180× speedup over CPU. All nine loss
histories and final checkpoints matched, with 97.75% accuracy.

### Forward tiling experiment

```sh
(set -o pipefail; (make metal-training && python3 -u tools/compare-metal-training.py --forward-tile) 2>&1 | tee build/metal-training-forward-tile2.log)
```

The three modes are CPU, both passes with one forward output per thread
(`both`) and both passes with a 2×2 forward tile (`both2`). The latter
sets `MT_TRAIN_FORWARD_TILE=2` to reuse two input rows and two weight rows
across four outputs. Both Metal modes keep the 4×4 backward kernel.

On Apple M5 the three-run medians were 677.391 ms on CPU, 571.296 ms
with one output per forward thread and 571.072 ms with 2×2 tiles.
The 0.224 ms difference was smaller than run-to-run variation. Both
GPU modes matched CPU loss histories and checkpoints. Keep the single
output as the forward default.

### Training phase and dispatch timings

```sh
(set -o pipefail; (make metal-training && python3 -u tools/compare-metal-training.py --profile) 2>&1 | tee build/metal-training-profile.log)
```

Each process trains 600 batches. The first 20 warm up the runtime.
The script compares each checkpoint with an untimed CPU run and prints
median phase times over three runs per mode. With `MT_TRAIN_PROFILE=1`
the runtime also reports mean microseconds per dispatch over the same
580 batches for each direction. Host intervals cover input copies, command
encoding, commit through completion and output copy. GPU timestamps
measure command buffer execution within the commit and wait interval.
Do not add GPU time to the host intervals. The phase timers already
include the dispatches.

On Apple M5 with one output per forward thread and 4×4 backward tiles,
median measured time was 879.533 µs per training step. The two dispatches
together spent 382.733 µs in commit and wait, including 57.356 µs of GPU
execution. Copies took 22.928 µs and encoding 4.103 µs. These are separate
medians of per-run totals. The gap includes scheduling and driver overhead
and does not measure CPU wake-up latency alone.

### Waiting and state validation

On Apple M5, polling for up to 200 µs detected completion on only 111 of
3,480 measured dispatches. Median epoch time rose from 615.660 ms with
blocking waits to 836.458 ms with polling. Median process CPU time rose
from 2.281 s to 3.581 s. The polling experiment was removed.

AArch64 NEON checks proposed state in groups of 16 FP32 elements. Shifting
out the sign bit puts all infinities and NaNs at or above 0xff000000 in
unsigned order. A maximum reduction checks every lane. Short inputs and
tails use the scalar check. The session still validates before swapping
state banks.

```sh
(set -o pipefail; (make metal-training-finite && python3 -u tools/compare-metal-training.py --finite) 2>&1 | tee build/metal-training-finite.log)
```

The CPU and `both` modes use NEON validation. The `scalar_check` mode
uses the same Metal kernels as `both` and links a separate storage object
built with `MT_DISABLE_FINITE_NEON`. Compare the two Metal modes for
validation cost. The script runs full training followed by phase profiling.

On Apple M5 the median validation time dropped from 87.83 to 25.33 µs
per step. Median epoch time with both Metal passes dropped from 574.877
to 535.756 ms. CPU with NEON validation took 639.435 ms per epoch.
All nine full runs reached 97.75% accuracy and all 20 checkpoint
comparisons passed.

### Adam gradient transpose

The first-layer weight update reads a gradient with row stride 1 and
column stride 128. AArch64 NEON now loads four adjacent rows at each
of four columns and transposes the block in registers before running
the same FP32 update. This applies to fused Adam and AdamW with unit
row stride, column stride at least four and width divisible by four.
Remaining rows and other layouts use the previous loops.

```sh
(set -o pipefail; (make metal-training-adam && python3 -u tools/compare-metal-training.py --adam) 2>&1 | tee build/metal-training-adam.log)
```

The `gather` executable disables only the register transpose with
`MT_DISABLE_ADAM_TRANSPOSE`. Compare it with `both` for the effect on
the optimizer phase and on elapsed epoch time. Both use blocking Metal
dispatches and NEON validation. The CPU baseline also uses the transpose.

On Apple M5 the register transpose reduced median optimizer time from
89.46 to 53.09 µs per step and median epoch time from 536.516 to
511.424 ms. CPU with the same transpose took 617.720 ms. All nine
runs had identical loss histories and 97.75% accuracy. All 20 checkpoint
comparisons passed.

### Specialized training expressions

A trace of the MNIST MLP showed four frequent postfix sequences running
through the general interpreter. The CPU runtime now recognizes rank-2
row bias addition, exp(-x), scalar plus contiguous input and the SiLU
gradient sequence. The gradient path requires the same denominator slot
in both divisions and retains the original arithmetic order. Other
layouts and instruction sequences still use the existing dispatch.

Run `python3 tests/test-fusion-native.py` in Docker to compare bytes
against the interpreter, including similar expressions that must fall
back. After export, run the following on macOS.

```sh
(set -o pipefail; (make metal-training-fusion && python3 -u tools/compare-metal-training.py --fusion) 2>&1 | tee build/metal-training-fusion.log)
```

The `postfix` executable disables only these four specializations with
`MT_DISABLE_TRAIN_FUSION`. Compare it with `both` to measure the effect
on forward and backward times with the same Metal kernels. The CPU
baseline also uses the specialized loops.

The Apple M5 [baseline summary](../benches/baseline/metal-training-fusion/summary.json)
and [log](../benches/baseline/metal-training-fusion/benchmark.log) record
519.532 ms per epoch for CPU, 512.914 ms for Metal with the previous
interpreter and 403.903 ms for Metal with the four specialized loops.
All nine runs produced identical losses and 97.75% test accuracy. All 20
checkpoint comparisons passed.

### Keep verified training checkpoints

After `make metal-export` in Docker, run on the Mac from the same checkout.

```sh
(set -o pipefail; (make metal-training && python3 -u tools/compare-metal-training.py --keep-checkpoints models/checkpoints) 2>&1 | tee build/metal-training-resume10.log)
```

This creates a fresh `mnist-mlp-*` directory inside the requested parent
and prints its path. The training processes run serially. The script keeps
`epoch-05.bin` after matching the full CPU and Metal checkpoints at step
3000. It resumes that file on Metal for five more epochs and keeps
`epoch-10.bin` after matching uninterrupted CPU and Metal runs at step
6000. Both files include the Adam state. The epoch argument for subsequent
`--resume` runs is the target total, including epochs already completed.

In the Apple M5 run, training loss fell from 0.280839 at epoch 1 to
0.042290 at epoch 5 and 0.015304 at epoch 10. Test accuracy increased
from 97.75% at epoch 5 to 97.97% at epoch 10. Uninterrupted training
took 5.220 s on CPU and 4.071 s with Metal, summing the ten epoch timers.
The Mac CPU and Metal files matched byte for byte at both steps. Metal
resume from 3000 to 6000 also matched uninterrupted training.

Both Mac checkpoints loaded on Linux AArch64 with the same test accuracy.
Resuming the Mac step-3000 file on Linux CPU produced 97.97% at step 6000
but differed from the Mac result by up to 2.56e-6 in absolute parameter
value. For byte-for-byte reproduction, use the same host and build.

### M13.1 runtime and first-layer shared arena

On Apple Silicon, run `make metal-training-check` from the repository root.
This standalone test needs neither MNIST data nor a MicroHs export. It builds
the CPU kernels without Metal dispatch, writes two deterministic batches
directly into shared storage, and compares every FP32 output bit of the first
linear layer and its weight gradient. Each batch uses one command buffer
with two encoders. The test supplies dY independently and exercises both
forward tiles and both backward tiles.

`native/metal_training_runtime.m` owns the queue, pipelines and a shared
buffer with separate 256-byte-aligned ranges for X, W, Y, dY and dW.
The shapes remain fixed at batch 100, input 784 and hidden width 128.
CPU views borrow storage from the runtime. Wait for completion before
reading results or changing inputs. The build embeds
`native/metal_training.metal` so the executable can run from any directory.

The existing hybrid adapter in `native/metal_training.m` still copies CPU
arrays and waits once per selected pass. To check hybrid checkpoints
and measure epoch times, run `make metal-export` in Docker, then run
these commands serially on the Mac.

```sh
make metal-training-check && make metal-training
python3 -u tools/compare-metal-training.py --forward
python3 -u tools/compare-metal-training.py --forward-tile
```

### M13.2 shared training session

Set `MT_TRAIN_ARENA=1` to pack the private batch, both banks of weights
and optimizer slots, loss and the shared plan workspace into one allocation.
On macOS the allocation is a shared Metal buffer. On Linux a 256-byte
aligned CPU allocation exercises the same layout. The compiler's slot
reuse and relative slice offsets are preserved. Each physical workspace
slot starts on a 256-byte boundary, including the vectorized dW result.
Constants, interpreter scratch and application-owned data stay on the CPU.
The checkpoint format and the bank swap after finite checks are unchanged.

With `MT_TRAIN_METAL=1 MT_TRAIN_FORWARD=1 MT_TRAIN_ARENA=1`, the first
layer forward and dW dispatches bind offsets into the live session buffer.
Each pass still waits for the GPU. The dataset loader and `stepBuffers`
retain their existing batch copy. Evaluation uses the staged path after
the training session closes. Leave the arena flag unset for the original
CPU and hybrid allocation paths.

Run `make test-training` to exercise both layouts. After `make metal-export`
in Docker, run the following on the Mac.

```sh
(set -o pipefail; (make metal-training-check && make metal-training && python3 -u tools/compare-metal-training.py --arena) 2>&1 | tee build/metal-training-m132.log)
```

The script compares CPU, staged Metal and direct Metal serially, including
checkpoint bytes, resume from step 137 to 613 and warmed phase timings.
It checks the direct dispatch counts against the number of training steps
in each process, excluding evaluation. For a resumed run from 137 to 613,
both counts must be 476.

### M13.3 MNIST MLP forward through logits

The Apple M5 standalone test found 3,509 different FP32 results among
12,800 SiLU exponentials for each forward tile. Both projections passed
bitwise checks with identical inputs. The all-Metal run differed from the
CPU checkpoint at step 1, first at payload index 144. The checkpoint
comparison still requires byte equality, including the optimizer state.

For the compatibility run, use `make metal-export` in Docker, then run on
the Mac from the same checkout.

```sh
(set -o pipefail; (make metal-training-check && make metal-training && python3 -u tools/compare-metal-training.py --strict-forward) 2>&1 | tee build/metal-training-m133-strict.log)
```

Both modes add `MT_TRAIN_FULL_FORWARD` to the M13.2 arena, Metal and
forward flags. They match the two projections, row biases, SiLU, strides
and workspace reuse of the 100 × 784 × 128 × 10 MLP. Other plans keep
their existing commands. The comparison checks the selected SiLU backend
and the number of forward passes.

* `--strict-forward` sets the flag to `strict`. Metal runs the first
  projection and waits. The CPU then performs bias addition, expf, addition
  and division in shared storage, saving the exponential and denominator
  for backward. A second Metal submission computes the second projection
  and adds its bias. The profiler sums both GPU intervals and reports the
  CPU activation separately as `host_silu_us`.
* `--full-forward` sets the flag to `1`. This experimental path uses three
  compute encoders in one command buffer with Metal SiLU. It remains
  available to diagnose bit differences and exits on checkpoint mismatch.

Loss and backward follow M13.2 in both modes. Linux exercises the prepared
command and workspace bindings with native CPU arithmetic. The standalone
Mac test reports full-GPU errors for five tensors, rejecting non-finite
values or scaled error above 1e-5 using max(1, abs(reference)) as the scale.
It separately requires bitwise equality for all five compatibility tensors.

#### M5 compatibility result and calibrated GPU experiment

The M5 compatibility run matched CPU checkpoints at steps 1, 613 and
3000, including resume from 137 to 613. Across three trials the median
epoch times for epochs 2–5 were 519.168 ms on CPU, 392.507 ms with the
M13.2 arena and 521.043 ms with CPU SiLU between two Metal projections.
Median forward commit/wait rose from 202.071 to 390.581 microseconds
per batch. Keep the M13.2 arena as the performance reference.

To test a single GPU forward submission against the same host math
library, run on the Mac after export:

```sh
(set -o pipefail; (make metal-training-check && make metal-training && python3 -u tools/compare-metal-training.py --calibrated-forward) 2>&1 | tee build/metal-training-m133-calibrated.log)
```

Before training, the standalone test scans all 541,065,216 FP32 inputs
with 2^-26 <= abs(z) < 80. A compensated polynomial approximates exp(-z)
and an FMA residual refines the quotient. For each discrepancy the test
stores the input bits and the host exponential and SiLU output bits.
It rejects more than 2^21 exceptions, replays the entire range through
the GPU lookup, and checks all five MLP outputs bitwise. No model data
enters this calibration. The script prints preparation time separately
and removes the temporary table when the comparison finishes.

During training the table lives in a shared Metal buffer. The GPU performs
both projections and SiLU in one command buffer, including lookup of any
corrections. Below the scanned range the exponential rounds to one. At
magnitudes of 80 and above the kernel uses native Metal math. The sweep
makes no parity guarantee outside its range. The unchanged checkpoint
and resume checks still apply to the actual training runs.

#### M5 full-forward result and indexed lookup

The calibrated Apple M5 run verified 541,065,216 arguments and all five
MLP outputs bitwise. The 2,028,160 exceptions took 24,337,924 bytes.
Calibration and replay took 2.851 s before training. Steps 1, 613 and 3000,
resume from 137 to 613 and all profile checkpoints matched the CPU.
The three-trial median epoch times were 519.203 ms on CPU, 391.316 ms
with the M13.2 arena and 399.417 ms with the calibrated GPU forward.
All three paths reached 97.75% accuracy.

The optional indexed format groups 1024 consecutive FP32 inputs per
bucket. Each exception stores a ten-bit suffix and two signed eleven-bit
corrections to the computed FP32 bit patterns. Unrepresentable corrections
fail calibration. The original flat format remains available. The same
M5 exception count would use 10,226,184 bytes with the index.

Run the comparison on the Mac after export. It builds both tables from
one scan, replays each independently and times CPU, flat and indexed
training serially. The script checks which table actually ran and still
requires byte-identical checkpoints.

```sh
(set -o pipefail; (make metal-training-check && make metal-training && python3 -u tools/compare-metal-training.py --indexed-forward) 2>&1 | tee build/metal-training-m133-indexed.log)
```

The Apple M5 indexed run verified both tables, all 541,065,216 scanned
inputs and the full training checkpoints, including the 137 to 613
resume. Indexing reduced storage from 24,337,924 to 10,226,184 bytes.
Preparation and verification took 4.347 s. Median epoch times were
519.724 ms for CPU, 399.989 ms for the flat table and 392.578 ms for
the index. The indexed run is the M13.4 forward baseline.

### M13.4 GPU cross-entropy and backward

Run `make metal-export` in Docker, then run on the Mac from the same checkout.

```sh
(set -o pipefail; (make metal-training-check && make metal-training && python3 -u tools/compare-metal-training.py --backward) 2>&1 | tee build/metal-training-m134.log)
```

The comparison runs CPU, indexed forward and indexed forward with GPU
loss and backward serially. It checks the selected dispatches, reported
losses, complete checkpoints and resume. Each M13.4 step submits two
command buffers. The first computes logits. The second computes dense
cross-entropy, the output gradients, SiLU backward and the first layer
gradients. Adam and finite checks still run on CPU. The profiler counts
loss in the backward phase for M13.4, so use the combined forward and
backward interval to compare modes.

The scheduled block is specific to the existing 100 × 784 × 128 × 10
MLP. The matcher checks tensor views, operation order and later consumers
before reusing logits for dLogits and hidden activations for dHidden.
The original commands remain available when the schedule does not match.
The comparison rejects missing GPU dispatches.

The softmax reuses the indexed exponential corrections. Subtracting the
row maximum bounds the ten-class normalizer to [1,10]. Before timing,
the test scans all 27,262,977 FP32 values in that interval against host
logf and replays the packed four-bit corrections on Metal. Preparation
fails if a correction cannot be represented. A standalone test compares
per-row values, scalar loss, both activation gradients and all four
parameter gradients bitwise, including ties and dense targets.

On Linux, setting `MT_TRAIN_ARENA=1 MT_TRAIN_FULL_FORWARD=1 MT_TRAIN_BACKWARD=1`
exercises the same prepared schedule with native CPU arithmetic.

On M5 the M13.4 comparison passed bitwise at steps 1, 613 and 3000,
including resume from 137 to 613. Median epoch times over epochs 2–5
were 0.519365 s on CPU, 0.395455 s with indexed forward and 0.409048 s
with GPU loss and backward. The last path used 1.104203 process CPU
seconds versus 1.246662 for indexed forward over the five epochs.

### M13.5 GPU Adam, AdamW and finite checks

After Linux `make metal-export`, run on macOS

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training &&
  python3 -u tools/compare-metal-training.py --optimizer
) 2>&1 | tee build/metal-training-m135.log)
```

Add `MT_TRAIN_OPTIMIZER=1` to the M13.4 environment for the direct
four-parameter MLP. The kernel reads the current bank and physical
gradients, then writes the four parameters, two bias corrections and
eight moments into the spare bank. A shared error flag covers loss and
all outputs. The session checks the flag before switching banks.
CPU and hybrid modes keep their original state checks. Linux uses the
same pointer table with the native CPU optimizer as an oracle.

The standalone test checks both update rules, overflow, non-finite loss
and correction, and recovery. The comparison checks AdamW (`mlp-adamw`,
weight decay 0.01) at steps 1 and 613 and across resume, then benchmarks
the original Adam MLP on CPU, M13.4 and M13.5. This stage uses a third
synchronous command buffer. Compare optimizer and check time together.

Long runs can decay first moments below the smallest normal FP32 value.
For example, checkpoint slot 102387 is element 615 of the first weight
matrix's first moment. For tiny moments and gradients, the kernel lifts
the operands by 2^64, rounds products and quotients at the original
subnormal spacing, and packs the moment bits explicitly. This preserves
gradual underflow when the GPU flushes subnormal arithmetic to zero.
The standalone optimizer test covers both signs, the normal boundary
and a product that would otherwise round twice.

M5 passed M13.5 after the subnormal fix, including three 3000-step
Adam comparisons and AdamW resume from 137 to 613. Epoch medians were
0.517276 s for CPU, 0.417328 s for M13.4 and 0.525880 s for M13.5.
The optimizer GPU time was about 17 µs per step and the corresponding
host commit and wait took about 250 µs, including GPU execution.

### M13.6 One command buffer per training step

After Linux `make metal-export`, run on macOS

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training &&
  python3 -u tools/compare-metal-training.py --single
) 2>&1 | tee build/metal-training-m136.log)
```

Add `MT_TRAIN_SINGLE=1` to the M13.5 environment to combine the matched
direct MLP passes. The first forward task submits the whole step.
The tracked arena carries intermediate results across encoders. The
host waits once before reading loss and validity and swapping banks.
Other schedules keep their existing dispatches.

The comparison rotates CPU, hybrid backward, separate GPU updates and
single-command execution through four trials. It checks the completed
command count against steps executed in each process, including resume.
The single path reports `dispatch.step`. Its phase profiler charges the
combined GPU work to forward, so compare the combined times and epoch
medians across modes.

On M5 all four M13.6 trials passed bitwise at step 3000 with exactly
3000 completed commands per run. Epoch medians were 0.517375 s on CPU,
0.413322 s with Metal backward, 0.522325 s with separate GPU updates and
0.248854 s with one command per step. Single-command throughput was
2.079 times CPU and 1.661 times the hybrid backward path.

### M13.7 Checkpoint interchange and sustained throughput

With the M13.6 Mac binaries already built, run

```sh
(set -o pipefail; python3 -u tools/compare-metal-training.py --accept-single models/checkpoints 2>&1 | tee build/metal-training-m137.log)
```

The tool verifies step 3000 on CPU and single-command Metal, then rotates
CPU, hybrid backward and single-command Metal through three serial trials
of ten epochs each. It checks the complete checkpoint, each reported
epoch loss and the test-set correct count. It also resumes from 3000 to
6000 on the same Mac in three combinations, CPU to Metal, Metal to CPU
and Metal to Metal. Only the last five losses are compared on resume.
The single-command counter must cover exactly the steps executed.

The report gives the median of each trial's epoch 2–10 median, images
per second, speed ratios, median sum of all ten epoch timers and median
process CPU time. Epoch timers exclude calibration, checkpoint writes
and test-set evaluation. Process CPU time includes evaluation.

After all checks pass, a fresh `mnist-single-*` directory contains
`epoch-05.bin`, `epoch-10.bin` and `summary.json` with timings, losses,
test results and SHA-256 checksums. The earlier `--keep-checkpoints`
command still targets the original hybrid backend.

### M13.8 MLP width and batch scaling

M13.7 on M5 measured 115,947 CPU, 144,954 hybrid and 236,387 single-command
images/s at hidden width 128 and batch 100. The single-command speedups
were 2.039× and 1.631× respectively. Keep `--accept-single` for ten-epoch
acceptance and checkpoint interchange. Compare M13.8 results to the
128-wide, batch-100 control in the same sweep.

#### 1. Select a shape before compiling the plan

The original model, initialization, optimizer and shuffle remain in
TrainMNIST. The optional prefix `--shape BATCH HIDDEN` selects one shape
per process. All combinations below fit the existing float4 layout and
both IDX splits divide evenly. Without the prefix the original 100 × 128
configuration and checkpoint format apply. The existing checkpoint schema
includes input and parameter dimensions and rejects a different shape.

| Batch | Steps per epoch | Profile samples after warmup |
| ---: | ---: | ---: |
| 50 | 1200 | 1180 |
| 100 | 600 | 580 |
| 200 | 300 | 280 |

| Hidden width | Trainable parameters |
| ---: | ---: |
| 128 | 101,770 |
| 256 | 203,530 |
| 512 | 407,050 |

The matcher checks shapes, loss divisor, strides, aliases and optimizer
banks before replacing scheduled commands. The native runtime uses the
same dimensions for storage bounds, dispatch grids and Metal compile
constants. The tiled gradient retains ascending batch accumulation.
The single-command path still uses one shared arena and one wait per step.

#### 2. Check schedules in Linux Docker

```sh
make check-training-shapes
./build/train-mnist --shape 200 512 --inspect mlp
make check-mnist check-resume
make metal-export
```

The shape check verifies real MNIST data and compares the complete
23-step checkpoint for each shape against CPU. It requires the requested
backward or single schedule via `MT_TRAIN_TRACE=1`. Linux runs these
schedules with native arithmetic. It also checks invalid shapes, rejects
mismatched checkpoints and resumes Adam and AdamW in both directions
at 200 × 512 from step 137 through the epoch boundary to 303.

A Linux AArch64 smoke benchmark ran each shape once, serially, using
`./build/train-mnist --shape BATCH HIDDEN models/mnist mlp 3 +RTS -H8M -RTS`.
The table gives images/s from the mean time for epochs 2 and 3. These
figures describe this Docker run only. Use same-host CPU timings for M5
speedups.

| Hidden width | Batch 50 | Batch 100 | Batch 200 |
| ---: | ---: | ---: | ---: |
| 128 | 90,294 | 111,350 | 124,160 |
| 256 | 49,896 | 61,004 | 65,820 |
| 512 | 26,592 | 31,146 | 33,824 |

#### 3. Measure on Apple Silicon

Run serially in the same checkout after export. The data directory
defaults to `models/mnist`. Supply a different directory as a positional
argument to the comparison script if needed.

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training &&
  python3 -u tools/compare-metal-training.py --scale build
) 2>&1 | tee build/metal-training-m138.log)
```

Calibration runs once. Each shape starts with one untimed CPU reference
epoch and one profiled epoch per mode. Each profile must match the
reference checkpoint. The first 20 steps update state but contribute
no samples. The throughput runs rotate CPU, hybrid (GPU through backward,
CPU Adam) and single-command GPU Adam through three serial trials of
three epochs. Every run must match the first CPU run for that shape in
complete checkpoint bytes, epoch losses and test correct count. The
existing dispatch, arena and single-command count checks apply throughout.

Each verified shape writes a JSON file under a fresh `mnist-scale-*`
directory. The final `summary.json` includes all nine shapes, raw trial
timings, SHA-256, phase means and scaling ratios. Checkpoints and
calibration files are temporary. Throughput uses the median of the
per-trial epoch 2–3 medians. The separate profile supplies diagnostics.

- At fixed width, `batch_vs_100` compares single-command images/s with
  batch 100. Larger batches amortize submission and Adam over more images,
  while lengthening the sequential gradient reductions. Each epoch
  performs fewer updates, so compare accuracy only within a shape.
- At fixed batch, `step_vs_128` compares single-command step time with
  width 128. Doubling width doubles the dominant matrix work and nearly
  doubles optimizer state. Sublinear time growth suggests better use of
  parallelism or amortization of fixed costs.
- `gpu_share_pct` divides summed GPU command intervals by the profiled
  step including gather and bind. This measures time coverage. Hardware
  occupancy, bandwidth saturation and per-kernel attribution require
  separate GPU counters or a Metal capture.
- GPU execution is inside commit/wait. Compare `gpu_us`,
  `wait_minus_gpu_us` and `outside_wait_us` as three disjoint portions
  of the measured step. A large wait gap suggests submission or scheduling
  costs. For a large outside interval inspect gather, bind, encoding and
  hybrid CPU optimizer time. Use hybrid dispatch timings to separate
  forward and backward costs. Single mode charges the entire command to
  the forward phase.

#### Apple M5 acceptance results

The M13.8 run in `build/metal-training-m138.log` and
`build/mnist-scale-jwhngt0_/summary.json` passed all 99 complete
checkpoint comparisons (27 profiles and 72 throughput comparisons).
All nine runs per shape agreed on the three epoch losses and test correct
count. All 36 single-command processes, including profiles, reported
exactly one completed command per training step.

Throughput is in images/s. Both speedups compare the single-command path
with the indicated reference. GPU share uses the separate single-command
profile and measures time coverage.

| Hidden | Batch | CPU | Hybrid | Single | vs CPU | vs hybrid | GPU share |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 128 | 50 | 93,068 | 76,683 | 129,894 | 1.396× | 1.694× | 26.4% |
| 128 | 100 | 115,534 | 145,393 | 237,043 | 2.052× | 1.630× | 30.7% |
| 128 | 200 | 128,706 | 254,993 | 385,691 | 2.997× | 1.513× | 38.3% |
| 256 | 50 | 52,052 | 62,182 | 107,578 | 2.067× | 1.730× | 33.9% |
| 256 | 100 | 62,378 | 116,421 | 181,287 | 2.906× | 1.557× | 42.3% |
| 256 | 200 | 67,172 | 194,901 | 278,462 | 4.146× | 1.429× | 51.0% |
| 512 | 50 | 27,218 | 46,192 | 74,104 | 2.723× | 1.604× | 48.8% |
| 512 | 100 | 31,979 | 82,118 | 122,399 | 3.827× | 1.491× | 56.9% |
| 512 | 200 | 34,247 | 132,585 | 176,230 | 5.146× | 1.329× | 65.3% |

At width 128 and batch 100 the new control was within 0.3% of the
M13.7 throughput, with a shorter measurement window. Batch 200 delivered
the highest throughput at every width. Relative to batch 100 the gains
were 62.7%, 53.6% and 44.0% as width increased. At batch 200, quadrupling
width increased single-command step time by 2.189×.

The bottleneck shifts with shape. At width 128 and batch 50 the commit/wait interval
outside GPU execution averaged 165.0 µs versus 82.7 µs of GPU time.
At width 512 and batch 200 those intervals were 213.3 µs and 629.0 µs. In the separate
hybrid profile for that larger shape, forward GPU time reached 395.5 µs versus
142.1 µs for loss and backward. This makes forward a useful target for
per-kernel measurement before changing tiling. Hybrid timings cannot
attribute costs within the combined command.

Training speed and convergence need separate comparisons. At width 128,
batch 200 reached 96.78% after 900 updates and batch 100 reached 97.48%
after 1,800 updates. Keep batch 100 and width 128 as the default for checkpoint interchange.

### M13.9 Forward GEMM profiling and tile comparison

Use the M13.8 export from Docker. The new kernels compile on macOS.
Run from the shared checkout with the original MNIST data.

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training &&
  python3 -u tools/compare-metal-training.py --forward-tiles build
) 2>&1 | tee build/metal-training-m139.log)
```

The first projection uses one output per thread by default. The existing
2×2 and experimental 4×4 tiles reuse input and weight vectors within a
thread. Each output accumulates 196 float4 products in order and uses the
same pairwise reduction. The 4×4 grid rounds the batch dimension up and
guards both reads and writes for the final two rows at batch 50.

For every M13.8 shape the script checks one epoch of each profile against
an ordinary CPU checkpoint. The three extra hybrid profiles use
`MT_TRAIN_PROFILE=split` to encode GEMM, calibrated SiLU and logits into
separate synchronous commands on the same batches. The first 20 steps
warm up the runtime. The GPU intervals include command overhead and
extra synchronization can affect caches and scheduling. Use these
measurements to locate costs, then judge speedups from complete training.

Each shape runs three serial trials of three epochs with CPU and hybrid
references. Single-command tiles 1, 2 and 4 rotate through all three
positions. Each trial checks final checkpoint bytes, losses, accuracy,
selected tile and command counts. The original `--scale` comparison
remains available. In `build/mnist-tiles-*/summary.json` inspect

- `profiles.split4.forward_us` for isolated GEMM, SiLU and logits means
  (likewise `split1` and `split2`).
- `profiles.single4.gpu_us` for the full command with tile 4. The other
  modes are `single` (tile 1) and `single2`.
- `tile_speedup` for each mode's throughput relative to tile 1, and
  `trials` for variation across runs. The inherited `cpu_speedup` and
  `hybrid_speedup` fields still describe tile 1.

#### M13.9 Apple M5 results

The run in `build/metal-training-m139.log` and
`build/mnist-tiles-sc7jcyq9/summary.json` passed 198 complete checkpoint
comparisons (72 profiles and 126 throughput comparisons). All 15 training
runs per shape agreed on three epoch losses and the test correct count.
All 108 single-command processes reported one completed command per step.

The table shows images/s and the ratio of median throughput for tile 2
to tile 1 in this run. Wins count trials in which tile 2 beat tile 1.

| Hidden | Batch | 1×1 | 2×2 | 4×4 | 2×2 / 1×1 | Wins |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 128 | 50 | 122,800 | 121,611 | 78,408 | 0.990× | 1/3 |
| 128 | 100 | 220,738 | 221,869 | 152,022 | 1.005× | 2/3 |
| 128 | 200 | 365,739 | 400,782 | 287,142 | 1.096× | 3/3 |
| 256 | 50 | 101,303 | 111,070 | 77,130 | 1.096× | 3/3 |
| 256 | 100 | 182,854 | 196,925 | 140,789 | 1.077× | 3/3 |
| 256 | 200 | 281,658 | 326,625 | 238,206 | 1.160× | 3/3 |
| 512 | 50 | 74,521 | 80,089 | 60,598 | 1.075× | 3/3 |
| 512 | 100 | 123,755 | 138,225 | 107,149 | 1.117× | 3/3 |
| 512 | 200 | 174,482 | 190,247 | 145,120 | 1.090× | 3/3 |

At width 256 and batch 200, tile 2 reduced isolated first-layer GEMM
from 172.9 to 84.3 µs and improved end-to-end throughput by 16.0%.
At width 512 and batch 200, GEMM fell from 350.6 to 236.0 µs and the
full GPU command fell from 620.8 to 505.6 µs. Tile 2 reached 5.504×
the same-run CPU throughput there. Tile 4 trailed tile 1 on every shape.

Tile 2 won all three trials at widths 256 and 512 and at width 128 with
batch 200. The two smaller width-128 cases had mixed trial results.
The default remains tile 1. At width 128 and batch 100 its throughput
was 6.9% below the M13.8 run, so use paired trials for tile comparisons.

### M13.10 Automatic forward tile selection

The Metal runtime selects the first projection kernel once at startup.
With `MT_TRAIN_FORWARD_TILE` unset or set to `auto`, it uses the M13.9 M5
results for the nine supported shapes. At width 128, batches 50 and 100
use 1×1 and batch 200 uses 2×2. Widths 256 and 512 use 2×2 at all three
batches. Explicit values 1, 2 and 4 select the corresponding kernel.
The runtime reports `metal.forward_tile` even in profile and paused runs.

Run `make check-training-shapes test-training` in Docker to check the
schedules and selection table. With the M13.9 export, run on macOS

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training &&
  python3 -u tools/compare-metal-training.py --accept-auto build
) 2>&1 | tee build/metal-training-m1310.log)
```

The sweep rotates CPU, hybrid with tile 1, fixed tile 1 single-command
(`single1`) and automatic single-command (`single`) through four serial
trials of three epochs. The automatic process clears the tile override.
The runner verifies the reported selection, command counts, complete
checkpoints, epoch losses and test results. Each profile covers one
epoch with 20 warmup steps. In `mnist-auto-*/summary.json`,
`forward_tile` records the selection and `auto_vs_tile1` compares median
throughput against the fixed single-command control. The original
`--scale` and `--forward-tiles` experiments pin their kernels explicitly.

After the sweep, the M13.7 interchange checks run at batch 100 with
hidden widths 128 and 256 to exercise both automatic choices. Each width
gets a separate `mnist-auto-hWIDTH-*` directory containing the verified
3000- and 6000-step checkpoints and summary. Resume comparisons cover
CPU to Metal, Metal to CPU and Metal to Metal within the same shape.

#### M13.10 Apple M5 results

The run in `build/metal-training-m1310.log` and
`build/mnist-auto-tei_f8rs/summary.json` selected the expected tile on
all nine shapes. All 171 sweep checkpoint comparisons passed. The table
reports images/s, with gains computed from unrounded median times.

| Hidden | Batch | Tile | Fixed 1×1 | Auto | Gain | Auto vs CPU |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 128 | 50 | 1 | 137,137 | 137,196 | 0.04% | 1.465× |
| 128 | 100 | 1 | 244,552 | 246,451 | 0.78% | 2.121× |
| 128 | 200 | 2 | 401,876 | 430,829 | 7.20% | 3.333× |
| 256 | 50 | 2 | 110,472 | 113,074 | 2.36% | 2.172× |
| 256 | 100 | 2 | 186,795 | 203,356 | 8.87% | 3.245× |
| 256 | 200 | 2 | 283,121 | 330,719 | 16.81% | 4.860× |
| 512 | 50 | 2 | 75,256 | 81,541 | 8.35% | 2.978× |
| 512 | 100 | 2 | 124,796 | 137,525 | 10.20% | 4.284× |
| 512 | 200 | 2 | 175,694 | 196,725 | 11.97% | 5.664× |

Tile 2 beat the fixed control in all 28 paired trials across the seven
selected shapes. The two tile 1 controls used identical kernels and
show run-to-run variation.

At batch 100 the ten-epoch runs measured 239,705 images/s at width 128
(2.070× CPU, 97.97% accuracy) and 199,609 at width 256 (3.180× CPU,
97.94% accuracy). Both widths passed the 3000- and 6000-step comparisons
and all three resume combinations. The four saved checkpoint hashes
matched their summaries. Across the entire run, 102 single-command
processes reported 217,800 steps and exactly as many completed commands.

## M14.1 · Training API and Transformer architecture review

A `Model` maps a named expression lookup to one expression of any shape.
A `Loss` uses the same type. Training checks that its result is scalar.
Define logits once and add labels only in the objective.

```haskell
import MicroTensor (matmul)
import MicroTensor.NN (linear, crossEntropy)
import MicroTensor.Training

logits :: Model
logits get = linear (get "table") (matmul (get "tokens") (get "table"))

objective :: Loss
objective get = crossEntropy (logits get) (get "labels")

ps = [("table",[3,2])]
xs = [("tokens",[1,2,3])]
program = compileSGD 0.1 ps (xs ++ [("labels",[1,2,3])]) objective
predict weights tokens = forward ps xs logits weights tokens
```

This example uses dense one-hot tokens and ties the output projection to
the embedding table. Pass a snapshot from `parameters` and a named token
batch to `predict`. The result is `IO (Either String (Shape,[Float]))`.
Each call compiles a native CPU forward graph and copies the snapshot.
Use it for diagnostics outside the training and decoding loops.
`make test-training` checks exact logits, loss agreement with the first
step, improvement after SGD and invalid bindings.

### Existing boundaries and next steps

- **M14.2**. Keep reshape, permute, broadcast, reduction and their existing
  adjoints. Expr matmul accepts a shared vector or matrix on the right.
  Attention needs independent products per batch and head. Test both
  operands against finite differences. Indexed embeddings need gradients
  summed over repeated token IDs. StorageCPU.gatherRows alone has no graph
  adjoint. Dense one-hot multiplication provides a small reference.
- **M14.3**. Use full-sequence causal attention over [batch,heads,time,width]
  with RoPE and stable last-axis softmax. Check that changes to future
  tokens leave earlier logits unchanged. Keep mutable prefix caches inside
  the inference runtime.
- **M14.4**. Target the Llama geometry accepted by GGUF.Architecture.
  Use pre-RMSNorm, residual attention, SwiGLU and a final RMSNorm.
  Match Model.Transformer.transformerPlan names. For tied weights omit
  output.weight. A row-major [out,in] matrix has GGUF dimensions [in,out].
- **M14.5**. Train from seeded random weights on shifted token sequences.
  Reuse compile, step and saveCheckpoint. Include model configuration,
  vocabulary and data schedule in the application tag. Compare resumed and
  uninterrupted checkpoint bytes.
- **M14.6**. Export FP32 parameters with model and tokenizer metadata in
  GGUF. Training checkpoints also carry optimizer state and step count.
  Compare snapshot logits at each position with cached decoding through
  the existing inference runtime before testing text generation.
- **M14.7**. Measure compilation, workspace, step time and tokens per second
  separately. Backend.TrainingMetal currently recognizes the MNIST MLP.
  Verify actual dispatch before reporting any GPU training throughput.

## M14.2 · Differentiable tensor operations

```haskell
import MicroTensor (batchMatmul, permute)
import MicroTensor.NN (embedding, linear)

-- ids [batch,time], table [vocabulary,width]
tiedLogits get =
    let table = get "table"
    in linear table (embedding table (get "ids"))

-- q and k [batch,heads,time,width]
scores q k = batchMatmul q (permute [0,1,3,2] k)
```

`batchMatmul` contracts [...,m,k] and [...,k,n] into [...,m,n].
Leading dimensions must match exactly. Use explicit `expand` for
broadcasting. The two adjoints transpose only the last two axes.
The original `matmul` and `|@|` still accept a shared matrix or vector
on the right. Native CPU dispatches each batch to the existing strided
matrix kernel, including when heads are interleaved in storage.

`embedding table ids` appends the table width to the ID shape.
Supply zero-based, integer-valued FP32 IDs. Tables support up to
2^24 rows. The native kernel checks each ID before accessing its row.
A training step rejects invalid IDs without committing the update.
The table adjoint starts at zero and adds contributions in row-major
token order, including repeats. Differentiating IDs is an error.

Run `make test-ad test-training` for finite differences, native gradients,
strided products and invalid IDs. These operations run on CPU.

## M14.3 · Functional attention

```haskell
import MicroTensor.NN (selfAttention)

attention get x =
    selfAttention 10000 4 2
        (get "attn_q") (get "attn_k") (get "attn_v") (get "attn_output") x
```

For input [batch,time,32] this example uses four query heads of width 8
and two KV heads. Q and output weights are [32,32]. K and V weights are
[16,32]. The result has the input shape. Apply pre-normalization and the
residual connection in the enclosing block.

- `rope base start x` rotates adjacent pairs on [batch,heads,time,width].
  Width must be even. Positions start at the supplied nonnegative offset.
- `causalAttention q k v` takes tensors in this same layout. K and V must
  have identical shapes. Each KV head serves an equal number of adjacent
  query heads. Scores are scaled by the inverse square root of head width,
  masked with negative infinity above the diagonal and normalized with
  stable softmax. This full-sequence operation uses quadratic score space.
- `selfAttention base heads kvHeads wq wk wv wo x` projects Q/K/V, applies
  RoPE to Q and K from position zero, attends and projects the merged heads.
  Equal head counts give standard multi-head attention. The expressions
  lower to existing differentiable operations without a mutable KV cache.

Run `make test-training` for batched parity against Attention.selfAttention,
forward and backward causality, finite differences for all four projections
and the input, and a native CPU SGD check.

## M14.4 · Tiny Transformer

```haskell
import MicroTensor.Transformer
import MicroTensor.NN (crossEntropy)
import MicroTensor.Training

cfg = Config { modelDim = 8, hiddenDim = 12, layerCount = 2
             , queryHeads = 2, kvHeads = 1, vocabSize = 7
             , contextLength = 4, normEps = 1e-5, ropeBase = 10000 }

logits get = transformer cfg get (get "tokens")
loss get = crossEntropy (logits get) (get "labels")

setup = do
    weights <- schema cfg
    initial <- initialize cfg 42
    let inputs = [("tokens",[2,4]),("labels",[2,4,7])]
    program <- compile (AdamW 0.005 0.9 0.999 1e-8 0.01) weights inputs loss
    return (program,initial)
```

`transformer` takes [batch,time] token IDs and returns [batch,time,vocabulary]
logits for every position. Time may be shorter than the configured context.
Each compiled program has a fixed batch and sequence length. The caller
supplies dense next-token labels. No shifting happens inside the model.

The decoder reuses Llama.Config, GGUF.Architecture.expectedWeights and
Model.Transformer.transformerPlan. Each block applies pre-RMSNorm, causal
attention and a residual, then pre-RMSNorm, SwiGLU and another residual.
After the final RMSNorm the vocabulary projection reuses token_embd.weight.
The schema contains two global parameters and nine per layer.
`initialize` draws Xavier-uniform matrices from one seeded stream in schema
order and sets every normalization scale to one. Use the same configuration
and vocabulary when restoring a training checkpoint. Include both in the
checkpoint tag since head geometry can change without changing tensor sizes.

`make test-training` compares two sequences against the original Llama
graph before and after eight AdamW steps, checks gradients for all 20
parameter tensors and compares the complete step-eight checkpoint against
a run resumed at step three. The fixture uses one fixed synthetic batch.

## M14.5 · Character language model training

Run in the Docker/Nix shell with MicroHs and ICU (`pkg-config icu-uc`).
The included short story works offline. Save outside `build/` to keep
the checkpoint across `make clean`.

```sh
make test-lm
mkdir -p models/checkpoints
./build/train-lm examples/the-bell.txt 500 --seed 42 --save models/checkpoints/bell.ckpt
./build/train-lm examples/the-bell.txt 750 --seed 42 \
    --resume models/checkpoints/bell.ckpt --save models/checkpoints/bell.ckpt
```

The step argument is an absolute target. The second command trains 250
additional steps. A new run starts from Xavier-uniform weights with seed
42 by default. Supply `--resume` explicitly to continue an existing file.
A successful save replaces the destination atomically. Checkpoints are
written every 100 updates and at the final target.

`app/TrainLM.hs` trains a two-layer Llama decoder with width 32, FFN width
64, four query heads and two KV heads. AdamW uses learning rate 0.003,
betas 0.9 and 0.999, epsilon 1e-8 and weight decay 0.01. The mathematical
objective uses the same Transformer and dense cross-entropy as M14.4.

- Use a UTF-8 text file containing at least 330 code points and two distinct
  symbols. IDs follow first appearance across the file, including whitespace
  and validation symbols. No normalization or special tokens are inserted.
  Dense one-hot labels make small alphabets the intended workload.
- Each step samples two 16-character windows from the training prefix with
  replacement. The seed and absolute sample number determine each start.
  Every label is the next character, including the final label in each row.
- The validation suffix contains the largest whole number of 32-transition
  batches plus one character that fits within 10% of the corpus. Each
  transition is evaluated once with context reset at each window. No
  training target crosses the split.
- `train_loss` averages pre-update cross-entropy since the last report.
  `tokens_s` includes batch preparation and updates. Validation and
  checkpoint I/O are excluded from this rate. `val_ppl` is the
  exponential of mean held-out loss in nats per character.
- The MTTRN01 checkpoint includes FP32 weights, AdamW state, committed step,
  configuration, ordered Unicode code points, seed and corpus fingerprint.
  Restore requires the same source bytes and seed. GGUF export and
  generation through the inference runtime are separate M14.6 work.

On Linux ARM64 the example with seed 42 used 38 symbols, 1,757 training
characters and 160 validation transitions. Validation loss fell from
4.0180 to 1.7798 over 500 steps, with character perplexity decreasing
from 55.59 to 5.93. This is a small, repetitive corpus. A second process
resuming at step 137 with `MT_TRAIN_ARENA=1` reproduced the full step-500
checkpoint byte for byte.

## M14.6 · GGUF export and generation

Export a character LM checkpoint from M14.5 in Docker. The example below
continues from the saved step to an absolute target of 3000. Omit the
training command to export an existing checkpoint directly.

```sh
make test-lm-export
./build/train-lm examples/the-bell.txt 3000 --seed 42 \
    --resume models/checkpoints/bell.ckpt --save models/checkpoints/bell-3000.ckpt
./build/export-lm models/checkpoints/bell-3000.ckpt models/bell.gguf
./build/generate-gguf models/bell.gguf --encode 'The bell'
./build/generate-gguf models/bell.gguf --prompt 'The bell' --steps 33 --mode float
```

The exporter reads the seed and ordered code points from the char-lm-v1
tag and reconstructs the original training program. It restores the
checkpoint through the training runtime, which checks the metadata, tensor
sizes, finite values and checksum. No corpus is needed for export. Only
the 20 model tensors go into the GGUF v3 file. FP32 bytes stay in row-major
order with reversed dimension descriptors. The missing output.weight
selects the decoder's tied vocabulary projection.

Before replacing the destination, the exporter opens the temporary file
with the CPU inference runtime. It checks every character ID, compares
eight prefill and eight cached decode positions against one training
forward pass, and requires an absolute error below 1e-4 on every logit.
`make test-lm-export` also checks exact payload bytes, corrupted checkpoints,
UTF-8 prompts and output, a GPT-2 tokenizer fixture and rolling windows.

The tokenizer model `microtensor-char` is a MicroTensor extension. Every
token contains one Unicode code point. Prompts must use known characters
and fit the 16-character training context. Generation emits only the
continuation to stdout and stops at the requested length. No EOS token
was trained. After the window fills, the decoder resets and prefills the
last 16 characters for each additional prediction. This preserves the
training position convention and costs a full window per prediction.
Use float mode for this FP32 model.

With seed 42 and the example corpus, the 3000-step model continued
`The bell` with ` rang once. When the tide came in` on Linux ARM64.
Longer samples can repeat phrases or produce misspellings.

For the Mac, run `make metal-export` in Docker first. In the shared
workspace on macOS run the following commands.

```sh
make metal
./build/macos/generate-gguf models/bell.gguf --prompt 'The bell' --steps 33 --backend metal
```

## M14.7 · Profiling and acceptance

Run the CPU checks in Docker. The last command prepares the shared macOS
build directory. Run performance measurements serially.

```sh
make check-m14
make metal-export
```

The CPU run uses the original story, seed 42 and the M14.5 model. It writes
`build/m14/the-bell.gguf` and `build/m14/cpu.json`. The JSON contains the
three training trials, medians, plan statistics, validation curve, checkpoint
and GGUF hashes, per-position logits, generated text and inference rates.
Intermediate training checkpoints are temporary. Keep the previous M14.5
workflow for a persistent checkpoint.

1. Compare three pairs of 500-step runs with profiling off and on. Every
   serialized checkpoint must be identical. Exclude the first 50 updates
   from both throughput and phase measurements. Each trial uses 450 measured
   updates of 32 characters each.
2. Train from scratch to step 3000. Resume a second run at 500 with the
   packed allocator. Compare the entire checkpoint byte for byte and require
   lower held-out perplexity than at initialization.
3. Export through the verified M14.6 path. Collect logits for eight prefill
   positions and eight cached decode positions. Generate a 33-character
   continuation from `The bell` across multiple window resets.
4. Benchmark the prepared decoder with eight prompt and eight decode tokens,
   requesting only the last prefill logits. Discard the first of eleven
   trials and report median rates. This measures cached inference within
   the context, excluding sampling, text output and rolling-window rebuilds.

For individual profiles use the following command in Docker.

```sh
./build/train-lm --profile examples/the-bell.txt 500 --save build/profile.ckpt
```

The profiler times plan compilation separately from initialization and
reports static, unpadded FP32 storage estimates. The arena size applies
to one workspace. The session estimate includes both parameter banks and
one workspace, excluding interpreter heap, descriptors and the corpus.
Each profiled invocation warms up for 50 updates, including after resume.
The phase counters include batch gathering, binding, forward, backward,
optimizer, output copies, finite checks and remaining command scheduling
overhead. Profiling itself adds overhead. Use ordinary training blocks for
throughput. Validation, checkpoint writes and startup fall outside them.

Run the following commands on the Mac in the same workspace after the
Docker commands. The comparison requires the exact same GGUF hash, all
608 logits within absolute error 1e-4 of the CPU reference, identical
top-1 IDs at all 16 positions and identical generated text. On success
it writes `build/m14/metal.json`. This measures Metal inference. The
Transformer training path runs on native CPU.

```sh
make metal
python3 tools/accept-m14.py --metal
```

### M14 acceptance results

The run at `ecd1193` passed on Linux ARM64 Docker for CPU training and
inference and on macOS for Metal inference. Both reports matched the
GGUF file with SHA-256
`737cba334690dacc04da817b65951921754ff1b43a777208630f1e8cd242a7cc`.

The 19,808-parameter model started from random weights. Held-out perplexity
fell from 55.5890 to 3.5429 after 3,000 updates. All three profiling pairs
produced byte-identical checkpoints. Resuming at step 500 also reproduced
the uninterrupted step-3,000 checkpoint byte for byte.

| CPU training measurement | Result |
| --- | ---: |
| Plan compilation | 41.29 ms |
| Workspace arena | 370,824 bytes |
| Estimated session payload | 1,246,756 bytes |
| Ordinary update | 748.81 µs |
| Ordinary training throughput | 42,734 tokens/s |
| Profiled forward / backward / optimizer | 246.24 / 339.37 / 23.58 µs per update |

Across 608 logits, the maximum absolute difference was `4.798174e-6`
between the training model and CPU decoder and `6.198883e-6` between
CPU and Metal inference. Both inference backends agreed on all 16 top-1
IDs and returned the same continuation. Including the prompt, the text was

```text
The bell rang once. When the tide came in
```

| Inference backend | Prefill (tokens/s) | Cached decode (tokens/s) |
| --- | ---: | ---: |
| CPU FP32 | 16,310 | 15,739 |
| Metal | 6,759 | 3,142 |

CPU was faster in this eight-token prefill and eight-token decode test.
Use these rates as a baseline for this model and workload only.


# M15 · Scalable Training & Metal Backend

### M15.1 Shared training workspace

The session lock serializes updates, including profiling and finite checks.
The two prepared bindings can therefore reuse one temporary workspace in
both the default and packed layouts. The parameter and optimizer banks
remain separate so a failed update leaves the current state intact.
Any future asynchronous backend must finish using the workspace before
the next update can reuse it.

For the M14 character model, the unpadded session estimate drops from
1,246,756 to 875,932 bytes (29.7%). This saves one 370,824-byte workspace.
The estimate excludes alignment padding and does not measure process RSS.

Run `make test-training test-lm check-m14` serially in Docker. To check the
packed Metal path, run `make metal-export` in Docker, then run these commands
on macOS with the MNIST files in `models/mnist`.

```sh
make metal-training-check && make metal-training &&
python3 -u tools/compare-metal-training.py --single
```

This checks the MNIST backend. Transformer training still runs on CPU.
The next steps are to benchmark larger training shapes and compare Metal
training kernels against the CPU reference before integrating them into
the Transformer training loop.

### M15.2 CPU training scale sweep

Choose a fixed shape with `--preset`. Omitting it selects `tiny` and preserves
the M14 checkpoint bytes and `char-lm-v1` tag. Other shapes use a
`char-lm-v2` tag with the preset name. Use the same preset to resume.
The exporter detects the preset and verifies logits across its full context.

| Preset | Batch | Context | Model width | FFN width | Layers | Parameters on The Bell |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| tiny | 2 | 16 | 32 | 64 | 2 | 19,808 |
| wide | 2 | 16 | 64 | 128 | 2 | 76,480 |
| deep | 2 | 16 | 32 | 64 | 4 | 38,368 |
| long | 2 | 64 | 32 | 64 | 2 | 19,808 |
| batch | 8 | 16 | 32 | 64 | 2 | 19,808 |
| scale (M15.9) | 2 | 64 | 128 | 256 | 2 | 300,416 |

All presets use four query heads and two KV heads. Use a corpus with at
least two symbols and at least 10 × (batch × context + 1) code points.
Validation uses complete batches, so the train/validation boundary can
change across presets. Compare throughput and storage across runs.
The validation losses need different interpretation when the split changes.

```sh
make test-lm test-lm-export
make bench-lm
./build/train-lm examples/the-bell.txt 100 --preset long --save build/long.ckpt
./build/train-lm examples/the-bell.txt 200 --preset long --resume build/long.ckpt --save build/long.ckpt
./build/export-lm build/long.ckpt build/long.gguf
```

The sweep runs each shape serially on CPU for one profiled and three
ordinary 100-step runs. All four checkpoints must match byte for byte.
The median step time and throughput use steps 51–100 of the ordinary runs,
excluding validation and checkpoint writes. The JSON report at
`build/lm-scale.json` includes each trial time, the profiled compile time
and phase breakdown, plan statistics and checkpoint SHA-256. Arena and
session sizes are unpadded FP32 bytes.

The first Linux ARM64 run with MicroHs 0.18.8.0 gave these results.

| Preset | Arena bytes | Session bytes | µs/step | Tokens/s |
| --- | ---: | ---: | ---: | ---: |
| tiny | 370,824 | 875,932 | 743.4 | 43,045 |
| wide | 1,289,872 | 3,208,356 | 1,280.6 | 24,988 |
| deep | 690,824 | 1,649,692 | 1,383.2 | 23,135 |
| long | 2,128,392 | 2,722,204 | 4,226.9 | 30,282 |
| batch | 1,149,576 | 1,669,660 | 2,398.7 | 53,362 |


### M15.3 Training workspace compaction

The planner keeps the first-fit slot order for rank-2 training so the
Metal MLP schedule can reuse its expected offsets. For Adam and AdamW
update plans with batched matrix products, it takes the smallest available
slot that fits each result. This leaves larger slots available for attention
tensors. Execution order, inclusive lifetimes and arithmetic stay unchanged.

For direct bindings, each slot shrinks to the largest temporary that still
uses it. A slot used exclusively by direct outputs needs no workspace.
Slice offsets remain relative to their root through compaction and 256-byte
alignment. Multi-output sessions write into caller buffers and no longer
reserve a separate single-output readback buffer for each direction.

The table compares unpadded FP32 bytes with M15.2 using `make bench-lm`.
Each 100-step checkpoint matched its M15.2 SHA-256.

| Preset | Arena bytes | Arena reduction | Peak live bytes | Session bytes | Session reduction |
| --- | ---: | ---: | ---: | ---: | ---: |
| tiny | 262,932 | 29.1% | 219,544 | 751,656 | 14.2% |
| wide | 665,876 | 48.4% | 437,528 | 2,518,824 | 21.5% |
| deep | 468,508 | 32.2% | 409,520 | 1,410,992 | 14.5% |
| long | 1,674,260 | 21.3% | 1,262,108 | 2,251,688 | 17.3% |
| batch | 1,018,900 | 11.4% | 868,892 | 1,522,600 | 8.8% |

For `long`, the forward, backward and optimizer peaks are 1,261,596,
1,262,108 and 79,240 bytes. The first two peaks differ by only 512 bytes.
To investigate the remaining footprint, measure which forward activations
survive into backward before choosing what to recompute.

Run `make test-training`, `make test`, `make test-lm test-lm-export`,
`make check-m14`, `make bench-lm` and `make compare-direct-outputs` serially.
Repeat the M15.1 Mac check after a fresh `make metal-export` in Docker.

A separate serial comparison alternated M15.2 and M15.3 in four pairs
per preset. Every 200-step checkpoint matched within its pair. Median
tokens/s over steps 51–200 changed from 39,236 to 42,247 for tiny,
25,022 to 24,708 for wide, 23,187 to 22,794 for deep, 31,238 to 31,270
for long and 53,785 to 53,804 for batch. These short runs show mixed
timing changes. The consistent improvement is lower workspace use.

### M15.4 Strided FP32 Metal matrix products

`MTTrainingRuntime` exposes `encodeMatmul` for a dense output and two
strided input views in one shared arena. The caller supplies the output
shape, reduction length K, both input strides and three offsets in FP32
elements. Ranks 2–8 are supported. Leading axes can have independent
strides, including zero for broadcast. The host checks the 32-bit index
range and rejects output overlap with either input's bounding span.
Each call adds one encoder to the caller's command buffer.

The build appends `native/training_matmul.h` to the existing Metal source.
The C test runs the same element calculation on Linux ARM64 and compares
the entire arena with `mt_batch_matmul`. Contiguous dot products match
the CPU's four accumulation lanes, pairwise reduction and scalar tail.
Other products accumulate in increasing K order.

Run `make test-training` in Docker. On the Mac, run the standalone test
from the repository root. It uses native CPU kernels as the oracle and
requires neither a model nor a dataset.

```sh
(set -o pipefail; make metal-training-check 2>&1 | tee build/metal-training-m154.log)
```

Expect 14 `matmul.` case lines and one `matmul.linear.chain` line with
`BITWISE PASS`. The cases include linear forward and both gradients,
padded and sliced views, permuted heads, and grouped attention products.
Broadcast K/V gradients are checked before reduction across query groups.
The chain uses the loss sum(Y²)/2 and consumes Y directly as the upstream
gradient in two later encoders of the same command buffer.

Each case discards one warmup and reports medians over eleven serial
trials. `cpu_us` measures the CPU oracle, `gpu_us` measures the command's
GPU interval, and `wall_us` includes encoding, submission and waiting.
Input setup and comparison are outside these intervals. These timings
cover individual products. Transformer training continues to use the CPU
until the training planner can dispatch the new kernel.

### M15.5 Opt-in hybrid Transformer training

The M15.4 Mac run passed all 14 individual products and the chained
linear forward and gradients. Synchronous wall time per product ranged
from 175 to 440 µs. The CPU oracle took 0.04 to 32 µs. The hybrid path
therefore defaults to off and provides a baseline for future batching.

Run `make metal-export` in Docker to export TrainLM and the runtime. On
the Mac, use the same workspace and the ICU development package used by
the tokenizer build. Run the checks serially.

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training-lm &&
  python3 -u tools/compare-metal-lm.py
) 2>&1 | tee build/metal-training-m155.log)
```

The harness compares ordinary CPU, packed CPU and hybrid checkpoints and
losses after three updates for all five presets. For tiny and long it also
compares three pairs of 100-step runs and checks both directions of resume
at step 37 against uninterrupted training. Median µs/update uses steps
51–100 and includes synchronous waits. CPU and GPU comparisons use the
same Mac executable to keep host math functions identical.

For an individual hybrid run on the Mac, enable both settings.

```sh
MT_TRAIN_ARENA=1 MT_TRAIN_MATMUL=1 build/macos/train-lm \
  examples/the-bell.txt 100 --preset tiny --save build/tiny-hybrid.ckpt
```

Each eligible matrix product runs in the session arena and completes
before the next CPU command can read or overwrite its result. A batched
product dispatches once across all heads. Validation uses a separate CPU
workspace. Host-only rotation constants keep the RoPE products on CPU,
along with non-matrix operations, the optimizer and finite checks.

The harness requires exact counts from the training arena at close.
The two-layer presets dispatch 45 dense and 12 batched Metal products per
step and retain 8 host products. The four-layer preset dispatches 87 dense
and 24 batched products and retains 16 host products. A silent fallback to
CPU fails the check even if checkpoint bytes match.

### M15.6 Group adjacent matrix products

The M15.5 Mac run at `e638fd0` passed all five three-step comparisons
and both directions of resume for tiny and long. The median CPU and
synchronous hybrid step times were 779.92 and 14,897.42 µs for tiny,
and 4,085.32 and 15,798.34 µs for long. Each hybrid step waited for
57 separate command buffers.

Set `MT_TRAIN_GROUP=1` along with `MT_TRAIN_ARENA=1 MT_TRAIN_MATMUL=1`
to group consecutive shared matrix products. Without the group flag the
M15.5 schedule remains available. The planner stops at phase boundaries,
host literals and every non-product. It stores shapes, strides and table
indices once per session. Each binding supplies its own pointer table
after a bank swap. Separate compute encoders in one tracked command
buffer preserve execution order. The CPU waits once at the end of the
group before consuming results or reusing any workspace slot.

With the current schedules, each group contains two products. A two-layer
step has 21 pairs and 15 single products, requiring 36 submissions.
A four-layer step has 41 pairs and 29 singles, requiring 70 submissions.
The number of products is unchanged. Set `MT_TRAIN_TRACE=1` to inspect
group lengths. The Linux CPU runner can replay the same descriptors
without a GPU. Run `make test-lm` to check all five schedules and their
checkpoint bytes, including a profiled restart at step 37.

After `make metal-export` in Docker, run this on the Mac.

```sh
(set -o pipefail; (
  make metal-training-lm &&
  python3 -u tools/compare-metal-lm.py
) 2>&1 | tee build/metal-training-m156.log)
```

The comparison now checks product and submission counts for both Metal
modes. All five presets must match CPU after three steps. For tiny and
long, three serial trials rotate the order of CPU, synchronous Metal and
grouped Metal. The script compares losses and checkpoints after 100 steps,
checks CPU resume in both directions for each Metal mode, and reports the
ratio of synchronous to grouped median step time over steps 51–100.

### M15.7 Mixed Metal command buffers

The M15.6 Mac acceptance run at `5737191` passed the five preset checks
and cross-backend resume. Median step times in µs were as follows.

| Preset | CPU | One product per submission | Grouped products | Speedup from grouping |
| --- | ---: | ---: | ---: | ---: |
| tiny | 772.94 | 14,841.06 | 9,336.72 | 1.590× |
| long | 4,075.22 | 16,296.34 | 11,499.30 | 1.417× |

With `MT_TRAIN_ARENA=1 MT_TRAIN_MATMUL=1 MT_TRAIN_GROUP=mixed`, the
planner can include strided copies, broadcast add/subtract/multiply and
ordered sums between matrix products. Each group begins and ends with
a product. The planner leaves unsupported expressions, host literals
and phase boundaries in place. The GPU uses one encoder per operation
and waits once per group. Each sum traverses the reduced axis in the
same order as the CPU kernel. The CPU default and the M15.6 option
`MT_TRAIN_GROUP=1` remain available.

| Layers | Copies | Multiplies | Sums | Mixed schedule groups | Single products | Planned submissions |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 | 6 | 6 | 2 | 19 | 7 | 26 |
| 4 | 12 | 12 | 4 | 37 | 13 | 50 |

Run `make test-training` and `make test-lm` in Docker. These execute the
shared element code on CPU, including a padded transpose, broadcasts,
non-final-axis reduction and grouped checkpoint recovery. After
`make metal-export` in Docker, run the following in the same workspace on
the Mac.

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training-lm &&
  python3 -u tools/compare-metal-lm.py
) 2>&1 | tee build/metal-training-m157.log)
```

The standalone test compares the entire shared buffer after five chained
operations. The LM harness checks operation and submission counts, losses
and checkpoint bytes. For tiny and long it rotates four modes through four
serial trials and verifies resume at step 37 in both directions between
CPU and each Metal mode. `grouped_over_mixed` divides the M15.6 median
step time by the mixed median, measured on steps 51–100 of each run.

### M15.8 Shared constants and fused RoPE expressions

The M15.7 Mac run passed bitwise checks on all five presets. Mixed
dispatch reduced the median step time from 9224 to 6740 µs on tiny and
from 10999 to 8682 µs on long. CPU remained faster at 774 and 4070 µs
respectively and remains the default.

With `MT_TRAIN_ARENA=1 MT_TRAIN_MATMUL=1 MT_TRAIN_GROUP=fused`, both
training state banks share one aligned copy of each immutable input.
This brings the RoPE rotation matrices into the session buffer. The
scheduler can now group their matrix products with adjacent operations
and evaluate `a*b + c*d` and `a + c*d` in one dispatch each. The kernels
preserve separate FP32 multiply and add rounding. Validation stays on CPU.

| Layers | Dense | Batched | Host matmuls | Fused expressions | Groups | Planned submissions (mixed → fused) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 | 53 | 12 | 0 | 8 | 15 | 26 → 18 |
| 4 | 103 | 24 | 0 | 16 | 29 | 50 → 34 |

Run `make test-training`, `make test-lm` and `make metal-export` in Docker.
Then run on the Mac in the same workspace.

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training-lm &&
  python3 -u tools/compare-metal-lm.py
) 2>&1 | tee build/metal-training-m158.log)
```

The standalone test checks seven chained operations. The LM comparison
checks dispatch counts and checkpoint bytes for all presets. On tiny and
long it rotates five modes through five serial trials and tests CPU
resume in both directions with each Metal mode. A `mixed_over_fused`
ratio above one indicates a lower median step time in fused mode.

### M15.9 Wider projections at 64 tokens

On the M15.8 Mac run, fused training took 4833 µs/step on tiny and
6877 µs/step on long. CPU took 779 and 4066 µs/step respectively.
The new `scale` preset holds the batch, context, head counts and layer
count of `long` fixed while quadrupling the model and FFN widths.
This increases matrix work per step by 11.9× with the same 18 planned
Metal submissions. Both presets train on 128 tokens per step.

The Linux ARM64 CPU sweep on The Bell gave the following medians.
The memory columns report unpadded FP32 payloads. The session includes
the workspace. Neither column measures peak process memory.

| Preset | Matrix MACs/step | Workspace bytes | Session bytes | µs/step | Tokens/s |
| --- | ---: | ---: | ---: | ---: | ---: |
| long | 10,739,712 | 1,674,260 | 2,251,688 | 4,082.1 | 31,356 |
| scale | 127,893,504 | 4,000,788 | 11,361,960 | 13,447.5 | 9,519 |

Run `make bench-lm` and `make metal-export` in Docker. On the Mac run

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training-lm &&
  python3 -u tools/compare-metal-lm.py
) 2>&1 | tee build/metal-training-m159.log)
```

The comparison checks all six presets and runs five serial trials per
mode on tiny, long and scale. The fused `arena_bytes` value is the Metal
buffer length including alignment and shared literals. Compare throughput
on the same Mac using `cpu_tokens_s` and `fused_tokens_s`. A
`cpu_over_fused` value above one means fused training was faster.

### M15.10 Optional 2×2 Metal matrix kernel

The M15.9 Mac run on scale measured 13,245 tokens/s with fused Metal
and 9,566 tokens/s on CPU. The 1×1 Metal kernel remains the default.
Set `MT_TRAIN_MATMUL_TILE=2` alongside `MT_TRAIN_ARENA=1`,
`MT_TRAIN_MATMUL=1` and `MT_TRAIN_GROUP=fused` to try the 2×2 kernel.

Each thread computes four outputs and reuses both rows and both columns.
For contiguous dot products each output keeps four partial sums and the
ARM64 pairwise reduction order, followed by any remaining terms. Other
strides accumulate in increasing K order. The runtime selects this kernel
for rank-two products with M, N and K at least 64 and even M and N.
The threshold is experimental. Other products keep the 1×1 kernel.

On The Bell, scale has 42 eligible projections per step across the forward
and backward passes. The other five presets have none. The fused schedule
and arena layout stay unchanged. Run `make test-training` and
`make metal-export` in Docker, then run on macOS

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training-lm &&
  python3 -u tools/compare-metal-lm.py --tiles
) 2>&1 | tee build/metal-training-m1510.log)
```

The standalone check compares full buffers and reports GPU and wall
times for the selected kernels. The LM check verifies dispatch counts,
losses and checkpoint bytes for all six presets. On scale it rotates CPU,
fused and tiled modes through three serial 100-step trials, then checks
resume from step 37 in both directions with CPU. A `fused_over_tiled`
value above one means the tiled kernel reduced median step time.

### M15.11 Select Metal groups by matrix work

On the M15.10 Mac run, 2×2 tiling improved scale throughput from 13,428
to 13,734 tokens/s. The full step was 1.023× faster even though the
standalone FFN weight gradient fell from 164.75 to 49.63 µs of GPU time.

The experimental `MT_TRAIN_GROUP=adaptive` mode uses the fused schedule
and shared constants. At session setup it sums the matrix multiply-add
counts in each candidate group, including batch dimensions. A group needs
at least two products and 2,097,152 total matrix MACs to run on Metal.
The CPU runs all isolated products and all tasks in smaller groups in
their original order. The threshold is a fixed heuristic. No timing or
device calibration occurs during training.

For The Bell, the expected split per step with 2×2 tiling is

| Preset | GPU products | Of which tiled | CPU products | Submissions (tiled → adaptive) |
| --- | ---: | ---: | ---: | ---: |
| tiny, wide, long, batch | 0 | 0 | 65 | 18 → 0 |
| deep | 0 | 0 | 127 | 34 → 0 |
| scale | 60 | 40 | 5 | 18 → 14 |

Even with zero submissions this mode initializes the Metal runtime and
uses a shared buffer. CPU remains the default. To try adaptive dispatch,
set `MT_TRAIN_ARENA=1 MT_TRAIN_MATMUL=1 MT_TRAIN_GROUP=adaptive MT_TRAIN_MATMUL_TILE=2`.

Run `make test-lm`, `make test-training` and `make metal-export` in Docker.
On the Mac run

```sh
(set -o pipefail; (
  make metal-training-check &&
  make metal-training-lm &&
  python3 -u tools/compare-metal-lm.py --adaptive
) 2>&1 | tee build/metal-training-m1511.log)
```

The comparison checks all six presets and rotates CPU, tiled and adaptive
through three serial trials on tiny, long and scale. It checks checkpoint
bytes after 100 steps and after resuming from step 37 in both directions
with CPU. Ratios above one for `tiled_over_adaptive` and
`cpu_over_adaptive` indicate a lower median step time for adaptive dispatch.

### M15 acceptance results

The Mac run at `d651bb0` passed all six three-step comparisons on
The Bell. For tiny, long and scale, three serial trials per mode produced
byte-identical 100-step checkpoints. Resuming at step 37 in both
directions between CPU and each hybrid mode reproduced the uninterrupted
checkpoint. The three Mac checkpoint hashes match the M15.9 run.
Linux CPU acceptance also retained the M14 checkpoint and GGUF hashes.

| Preset | CPU µs/step | Tiled µs/step | Adaptive µs/step | Adaptive tokens/s | CPU time / adaptive time |
| --- | ---: | ---: | ---: | ---: | ---: |
| tiny | 794.74 | 4,756.88 | 788.06 | 40,606 | 1.008× |
| long | 4,067.86 | 7,700.18 | 4,101.78 | 31,206 | 0.992× |
| scale | 13,252.38 | 9,390.56 | 9,008.00 | 14,210 | 1.471× |

These medians cover steps 51–100. They exclude runtime startup, validation
and checkpoint writes. Keep CPU as the default. On tiny and long the
adaptive schedule submitted no GPU work and measured within 1% of CPU.
On scale (300,416 parameters), adaptive dispatch sent 60 products to
Metal in 14 command buffers and kept five products on CPU. Throughput
improved by 4.2% over tiled dispatch. Use adaptive mode for this workload
on the tested Mac. Repeat the comparison for a different device or shape.

This closes the M15 tuning pass. Revisit the dispatch threshold when
a new workload exposes a regression or profiling identifies a bottleneck.
The current corpus loader still produces dense one-hot FP32 targets.
At 128 tokens per step and a vocabulary of 32,000, a single target buffer
would occupy 16,384,000 bytes. One 32-bit class ID per token would take
512 bytes. This estimate covers targets only. Logits and their gradients
still scale with vocabulary size.
