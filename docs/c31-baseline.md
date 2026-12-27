# C3.1 · FFN 重复构图基准

源码基线为 M10，提交 `6c7b82ef29d6c74e716b1d355c5dcd93b2962626`。

在 Docker 的 Nix 开发环境执行 `make validate-c31`（1、2、4、8 层）
和 `make bench-c31`（16、32 层）。两者都先检查变量身份、嵌套求导、
二阶导数、正负零和 NaN。无需 GGUF 或 GPU。

固定使用 M10 的 2×2 输入、权重和 sequential。forward 每个深度只测一次。
plain 直接对模型输出 y 计算 meanAll (y*y)，share 先显式绑定 y。
两者都计算标量 loss 及其对输入的梯度。

| M10 图 | 节点数（n 层） | MatMul |
| --- | ---: | ---: |
| forward | 32n + 1 | 3n |
| plain loss | 64n + 8 | 6n |
| share loss | 32n + 7 | 3n |
| plain grad | 140n + 16 | 12n |
| share grad | 70n + 16 | 6n |

上表保留 C3.1 的历史计数。C3.2 起沿用两个命令，plain 和 share 都必须
达到表中 share 的节点数和 MatMul 数。两种写法分别与 NumPy FP64 结果对照，
梯度用中心差分。同一模式下直接求值与复用程序的结果必须相等。两个模式
输出的数值读回 FP32 后还要逐位相同。这项检查只针对本组 FFN。

- build_ms 计入 lower、反向构图（仅 grad）、runGraph 校验及节点计数。
- eval_ms 计入重新构图和参考 CPU 执行。
- run_ms 只计入已编译参考 CPU 程序的输入绑定和执行。
- 每个进程交替使用两个输入，首轮仅验证，后五轮计时取中位数。
  大图每项启动三个进程，报告三次构图和十五次执行各自的中位数。

时间使用 MicroHs 的 getCPUTime，不设跨机器阈值。这里测量的是小张量随图深度
增长的开销，未单独计时 Tensor.cseGraph，也不代表 Native CPU 或 Metal 吞吐。
