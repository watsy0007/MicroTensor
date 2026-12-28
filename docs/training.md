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
  Gradients through active maximum remain unsupported. Before classification,
  add stable log-softmax / cross-entropy with a tested backward rule.
  Check extreme logits, finite differences and a small overfit case before
  measuring held-out MNIST accuracy.
