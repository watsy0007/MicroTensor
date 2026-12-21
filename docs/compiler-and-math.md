# 数学表达与 Compiler 阅读指南

## 数学层

- SiLU: `x / (1 + exp(-x))`。
- Softmax: `z = exp(x - max(x)); z / sum(z)`，沿指定轴归约并保留维度；不额外承诺全遮罩行语义。
- RMSNorm: `weight * (x / sqrt(mean(x*x) + epsilon))`，末轴归约。
- Linear: `X W^T`，权重 `[out,in]`，输入最后一维为 in。
- SwiGLU: `SiLU(gate) * up`；FFN 再执行 down projection 与 residual。
- RoPE: 相邻元素对 `(a,b)` 旋转为 `(a*cos-b*sin, a*sin+b*cos)`；参考实现通过旋转矩阵表达。
- Attention: `softmax(Q K^T / sqrt(headDim) + mask) V`；参考路径用 grouped broadcast 表达 GQA，动态路径用有效 KV prefix，避免读取无效尾部。

`Expr` 的 Num/Fractional 实例让公式接近数学，但 abs/signum 不支持。不要把表达式的结构共享当作代数等价。自动微分尚未实现。

## Compiler

Tensor DAG → Tensor task/view plan → scalar/index Kernel → C 或 Metal。模型级 DAG 则负责模型任务与 effect 顺序。MatMul 等仍可作为原生 intrinsic，不需要强行降为标量表达式。

`viewIndex` 将线性输出索引转换为输入视图偏移：每轴坐标乘输入 stride 后求和。广播轴 stride 为零；偏移单位为元素而非字节。Reduction 中 Linear 表示行，ReduceIndex 表示归约列；进入 row epilogue 后 Linear 恢复为输出元素索引。Acc 表示行归约结果。

C/Metal emitter 共享 scalar/index 打印逻辑，但循环、SIMD 归约和 launch ABI 不同。当前 `kernelKey` 使用 `show Kernel`，因此不要随意重命名 IR constructor 或改变索引树形。保留 native ABI 和历史日志名称。

## 待进一步评估（不在本次修改范围）

- `Expr` 与 `Runtime.Plan.Expr` 名称相同但职责不同；可考虑在 AD 需求明确后改名。
- `StorageCPU` 同时承担编译与资源执行，未来可按实际依赖拆分，而非机械拆文件。
- C/Metal emitter 有重复的参数与 reduction 模板；只有在生成文本快照测试建立后才适合提取公共模板。
- 避免将 RMSNorm 改成 `(weight*x)/denominator` 或将 attention scaling 随意移位；数学等价不保证 FP32 等价。

## GQA reference shape trace (C2.2)

Let T = query length, N = key length, H = query heads, J = KV heads,
G = H/J, D = head dimension. Inputs are Q[T,H,D], K/V[N,J,D].

| Step | Shape |
|---|---|
| Grouped queries | [J,G,T,1,D] |
| Grouped keys | [J,1,1,N,D] |
| Sum product over feature axis | [J,G,T,N] |
| Scale, causal mask, softmax over key axis | [J,G,T,N] |
| Expanded probabilities | [J,G,T,N,1] |
| Grouped values | [J,1,1,N,D] |
| Sum product over key axis | [J,G,T,D] |
| Permute and merge heads | [T,H,D] |

The mask admits key index <= offset + query index. This reference graph
uses adjacent-pair RoPE; it is not a claim that all production model
architectures use the same rotation layout. Keep the current reduction,
scaling, and reshape sequence to preserve graph and floating-point behavior.
The reference embedding uses one-hot matmul; it is not a production gather.
