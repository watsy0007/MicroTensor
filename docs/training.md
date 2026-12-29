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
  The session prepares two fixed bindings of that plan. Each has its own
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
  schedule position. Aliases extend their root's lifetime. Outputs survive
  until readback. `arena_bytes` is the actual first-fit allocation per plan.
- `bank_bytes` covers one set of parameters and slots. Session payload
  includes two banks, two arenas, both result scratch buffers, duplicated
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
The arena layout and result scratch allocation are unchanged.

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
