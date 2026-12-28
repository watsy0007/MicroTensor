# 数学表达与 Compiler 阅读指南

## 数学层

- SiLU: `x / (1 + exp(-x))`。
- Softmax: `z = exp(x - max(x)); z / sum(z)`，沿指定轴归约并保留维度；不额外承诺全遮罩行语义。
- RMSNorm: `weight * (x / sqrt(mean(x*x) + epsilon))`，末轴归约。
- Linear: `X W^T`，权重 `[out,in]`，输入最后一维为 in。
- SwiGLU: `SiLU(gate) * up`；FFN 再执行 down projection 与 residual。
- RoPE: 相邻元素对 `(a,b)` 旋转为 `(a*cos-b*sin, a*sin+b*cos)`；参考实现通过旋转矩阵表达。
- Attention: `softmax(Q K^T / sqrt(headDim) + mask) V`；参考路径用 grouped broadcast 表达 GQA，动态路径用有效 KV prefix，避免读取无效尾部。

`Expr` 的 Num/Fractional 实例让公式接近数学，但 abs/signum 不支持。不要把表达式的结构共享当作代数等价。

## 反向自动微分

`MicroTensor.Autodiff.grad` 接受返回标量的函数，梯度形状与参数相同。
标量的形状是 `[]`，长度为 1 的向量需要先归约。对同一个损失同时取值和梯度，
可使用 `valueAndGrad` 一次执行参考 CPU 图。

求导发生在逻辑 Tensor DAG 上。每个求导参数都有独立目标，值相等的捕获常量
不会获得该目标的梯度。共享节点只计算一次，反向传播仍为每条操作数边累积贡献。
广播的伴随量沿扩展轴求和。普通 maximum 仍不支持求导。内置 softmax 和 logSoftmax
对整行平移不变，因此反向传播可以忽略用于数值稳定的最大值偏移。
求导结束后，编译器将这个偏移还原为普通 Maximum。底层多目标和自定义种子接口见 `Autodiff.gradients`
和 `Autodiff.vjp`。

## Compiler

Tensor DAG → Tensor task/view plan → scalar/index Kernel → C 或 Metal。模型级 DAG 则负责模型任务与 effect 顺序。MatMul 等仍可作为原生 intrinsic，不需要强行降为标量表达式。

`viewIndex` 将线性输出索引转换为输入视图偏移：每轴坐标乘输入 stride 后求和。广播轴 stride 为零；偏移单位为元素而非字节。Reduction 中 Linear 表示行，ReduceIndex 表示归约列；进入 row epilogue 后 Linear 恢复为输出元素索引。Acc 表示行归约结果。

C/Metal emitter 共享 scalar/index 打印逻辑，但循环、SIMD 归约和 launch ABI 不同。当前 `kernelKey` 使用 `show Kernel`，因此不要随意重命名 IR constructor 或改变索引树形。保留 native ABI 和历史日志名称。

## 模块边界

- `MicroTensor` 暴露数学表达，`MicroTensor.NN` 提供组合层。内部 `Expr`
  保存用户表达式，`Runtime.Plan.Expr` 描述融合任务内部的标量计算。
- `MicroTensor.Compile` 使用参考 CPU。默认模式与可选 arena 共用接口。
- `MicroTensor.Compile.NativeCPU` 和 `MicroTensor.Compile.GeneratedCPU`
  共用 `Runtime.UnaryCPU` 管理输入与会话。只有后者要求链接生成的 C 表。
- `MicroTensor.Compile.AOT` 导出的内核只覆盖可生成的任务。Metal 的逐元素
  内核按元素调度，归约与行融合每行使用一个 SIMD group。内核对照通过后，
  仍须独立验证模型级调度、存储绑定和 KV 状态。
- 保持 RMSNorm 的乘除顺序和 attention 的缩放位置。代数等价不保证 FP32 等价。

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
