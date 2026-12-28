# MicroTensor — 当前架构与路线图

M11.1 进度

M9 和 M10 已实现反向自动微分与函数式表达。C3 接入参考 CPU、Native CPU
和提前编译的 C 内核。通用 Expr 的 Metal 路径目前可以导出源码，并提供
独立内核对照测试。完整模型继续使用现有 Transformer 后端。

## 设计目标

使用 MicroHs 表达数学、计算图和执行策略；C/Metal 承担硬件计算热点。优先简单 ADT、显式依赖、可验证的浮点语义。不以抽象层数量或代码行数作为优化目标。

## 当前执行结构

- `Tensor`：逻辑 shape、显式 DAG、节点与外部存储引用。
- `Expr` / `NN` / `Attention`：数学表达与参考计算。
- `Compiler.Plan` 编译 Tensor 图并规划融合、视图和工作区，`Runtime.Plan` 保存计划，`StorageCPU` 负责 CPU 执行并兼容原编译入口。
- `Compiler.Kernel`：标量与索引 IR、末轴归约和 row fusion；`Compiler.CodeGen`：共享标量代码生成；`Compiler.C` / `Compiler.Metal`：目标代码生成；`Compiler.Cost`：逻辑成本估算。
- `Model.*` / `Runtime.ModelPlan`：Transformer 表达、模型任务及 effect 依赖；与 Tensor task IR 不同层级。
- `Backend.*`：CPU/Metal 执行与 prefill 策略；`GGUF.*`：模型格式、权重与量化存储。

生产模型支持 Llama/Qwen3 家族，F32/Q8_0 权重路径；其他 GGML 格式识别不等于执行支持。CPU layer-major chunk 32，Metal LastLogits token-major chunk 8；参考路径保留。GPU batching 并不等于真正 batched MatMul。

## 数学与编译约定

见 [数学与编译器说明](docs/compiler-and-math.md)。保持 FP32 运算顺序、归约顺序、NaN/Inf 与 signed zero 语义；不为简化公式而隐式改变数值行为。

## 编译与执行边界

用户代码从 MicroTensor、MicroTensor.NN 和 MicroTensor.Autodiff 构建表达式。
先对逻辑图求导，再做物理布局与后端融合。相同数值的独立变量必须保留身份。
固定形状的程序可直接查询 inputShape 和 outputShape。

| 公共模块 | 资源生命周期与职责 |
|---|---|
| MicroTensor.Compile | 复用图。默认逐节点分配，compileArena 为每次执行分配独立工作区 |
| MicroTensor.Compile.NativeCPU | 通过 Compiler.Plan 编译，在 withSession 范围内复用输入、命令和工作区 |
| MicroTensor.Compile.AOT | 导出一组程序共享的 C 或 Metal 内核，普通任务保留在主机计划中 |
| MicroTensor.Compile.GeneratedCPU | 按结构键查找已链接的 C 内核，沿用 Native CPU 的会话管理 |

生成器覆盖逐元素融合、部分末轴归约和行融合。MatMul 由现有原生后端执行。
并行归约的浮点顺序可能变化，跨后端比较应标明容差。对编译、会话初始化、
首次运行和重复运行分别计时。

## 源码维护

当前源码以 src 和 native 为准。C3.6.1 移除了 resource-src 的 39 个历史副本和
仅供该快照使用的 M4.5.4 资源计数器。FastCPU 和 SessionCPU 仍供历史构建
test-m11 与 test-m12 使用。C3.6.2 将这两个实现和对应测试移到 mk/reference，
仅历史目标添加这些模块路径。新增功能优先复用 StorageCPU。

## 后续路线

- C3.6 核对历史构建入口、文档及内部依赖，保留可复现的回归测试。
- C3.7 复测表达式、自动微分、生成内核、真实模型 CPU 和 Metal 推理，
  记录工具链版本、数值误差与性能基准。
- 后续按实际需求评估通用 Metal 调度、缓冲区绑定与设备限制。本轮不扩展
  训练引擎、WebGPU 或量化格式。

原始设计及阶段报告见 [历史档案](docs/history/README.md)。当前构建和验收入口见 README。

C2 最终验收见 [验收流程](docs/c2-acceptance.md)，阶段变更见 [C2 历史](docs/history/C2.md)。归档摘要与 C2 报告的目录编号不同，不能混用。

## M11.1 编译器与推理回归

通用 AOT 和 app/GenerateKernels.hs 共用 Compiler.Plan.compileGenerated。
两个内核生成工具只链接 MicroHs 运行时及系统库。GGUF 的 add、gate、RMSNorm
及 head norm 可使用生成内核。投影、KV 和层调度仍由各模型后端执行。

在 Docker 中使用默认 WIDTHS（包含 64、128）运行以下命令。

```sh
make -j4 graph test-ad test-native-compile test-aot build/validate-runtime
python3 tools/smoke-gguf-plan.py
MT_CPU_FFN_BATCH=gemm python3 tools/smoke-gguf-plan.py
make metal-export
```

macOS 共享导出目录后运行 `make metal` 和 `python3 tools/smoke-gguf-plan.py --metal`。
可追加 `--baseline PATH` 对照同一平台的 C3 validate-runtime。比较构建产物时，
使用相同的 MicroHs 版本和 WIDTHS，对比两个工作树中 build/obj/cpu/generated
的 kernels.c、kernel_table.h 和 build/obj/tests 的 kernels.c、expr.c、
expr.metal、expr-launches.h。

冒烟测试生成单层 Llama F32 和 Qwen3 Q8_0 合成权重，使用共享输出权重和 GQA。
每种模式检查 44 行 AllLogits 和 3 行 LastLogits，包括 reset 后的分段 prefill
和一次 decode。逐行相对 L2 上限为 2e-5。正式模型回归仍按 docs/c37-acceptance.md 执行。
