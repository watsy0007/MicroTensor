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

## C3.4.2 缓冲区生命周期

在 Docker 运行 `make bench-cpu-memory`。每个用例比较带分配记录和普通
runCPUMany 的输出。记录仅在显式调用 CPU.traceCPU 时启用。

| 列 | 含义 |
|---|---|
| nodes | 实际执行图节点数，含视图 |
| allocations | 成功申请的 FP32 缓冲区数，含输入和常量 |
| requested_B | 本次申请的 FP32 字节总数。当前实现统一释放，所以也是释放前持有的有效载荷 |
| live_peak_B | 固定执行顺序下，按最后使用位置推算的同时存活字节峰值 |
| arena_B | 对相同存活区间调用 Runtime.Memory.planWorkspace 得到的首次适配容量 |
| plan_ms | 存活区间已求值后，到 planWorkspace 返回容量并强制求值为止的单次 CPU 时间，含内部校验，不含追踪和结果偏移检查 |

后两列是模拟值。均不含分配器开销、对齐填充、Haskell 堆、View 表、
结果列表或其他进程内存。没有测量 RSS。未启用 arena，也没有改变释放时间。

位置按节点 ID 计。生产和最后一次消费包含在同一区间中，禁止在同一步覆盖输入。
无分配事件的转置、扩展和 reshape 沿输入边追溯到根存储。发生分配的 reshape
有自己的存储。输出根保留到最后读回，重复输出只计一次。
用例名中的数字依次为输入行数和 FFN 层数，输入宽度为 2，隐藏宽度为 3。
128 行是增加激活规模的合成用例，未模拟原生推理模型。
