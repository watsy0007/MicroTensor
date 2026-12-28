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

program = compileSGD 0.25 [("w",[1,1]),("b",[1])]
                          [("x",[2,1]),("y",[2,1])] loss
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
  Use compileSGD once for training. It lowers the loss once, uses a single
  reverse traversal, and appends simultaneous updates to the same graph.
  The session prepares two fixed bindings of that plan. Each has its own
  workspace. A step returns the pre-update loss and commits by swapping banks
  after checking the loss and all proposed parameters for finiteness.
  This costs an extra scan. Initial values are checked for size only.
  Use parameters for an explicit snapshot.
- This first path has a constant learning rate and no optimizer slots.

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
