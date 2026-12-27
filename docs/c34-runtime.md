# C3.4.1 参考 CPU 的视图表

`MicroTensor.Compile` 保留纯 Haskell 接口。每次运行创建一个独立的
`Mhs.MutArr`（MicroHs 0.18.3.0 的 base 模块），只存储 View。
FP32 数据仍由单次执行的 bracket 管理，所有输出复制完成后统一释放。
表的额外空间为 O(N)，按节点读取和写入为 O(1)。

## 安全前提

数组原语不检查边界。进入 execute 的两条路径都经过 Tensor 校验。
节点从 0 连续编号，只引用更早的节点，所有输出 ID 均有效。
Program 构造器不导出，重新绑定只替换第一个节点的输入数据。
如果以后允许裁剪、稀疏 ID 或导入外部图，必须先重新编号并校验。
表不会跨运行共享，转置和扩展视图不单独释放。

## StorageCPU 复用边界

- StorageCPU.compileWith 只允许仍在执行计划中的 Input 作为可更新槽。
  参考 CPU 使用 Fill 占位，且允许常量函数忽略输入。直接换用
  compileWith 会改变输入绑定契约。
- StorageCPU 已有视图根、最后使用位置和 arena 分配逻辑，但依赖原生
  FFI 和 session 生命周期。保留参考 CPU 作为独立数值对照。
- 后续评估内存复用时可复用 Runtime.Memory.allocateSlot。必须基于根存储
  统计存活期，保留输出及其别名直到读回，非连续 reshape 需要物化。
  本阶段不缩短缓冲区生命周期。

## 复测

运行 `make test-cpu-stack`、`make bench-cpu-views`、`make bench-c31`。
视图基准使用同一个已编译程序交替绑定输入。预热后取五次运行的中位数。
local 连续取负，distant 每步都再读取最早的输入。比较同一行的新旧版本；
两种图执行的算术不同。FFN 关注 run_ms 和数值误差。
