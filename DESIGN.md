# MicroTensor — 当前架构与路线图

状态：M8.3 推理核心阶段结束；C2 核心运行时已验收，生成源码逐字节一致性和受控性能对比未验证。

## 设计目标

使用 MicroHs 表达数学、计算图和执行策略；C/Metal 承担硬件计算热点。优先简单 ADT、显式依赖、可验证的浮点语义。不以抽象层数量或代码行数作为优化目标。

## 当前执行结构

- `Tensor`：逻辑 shape、显式 DAG、节点与外部存储引用。
- `Expr` / `NN` / `Attention`：数学表达与参考计算。
- `Runtime.Plan` / `StorageCPU`：Tensor 图编译、融合、视图和存储执行。
- `Compiler.Kernel`：标量与索引 IR、末轴归约和 row fusion；`Compiler.CodeGen`：共享标量代码生成；`Compiler.C` / `Compiler.Metal`：目标代码生成；`Compiler.Cost`：逻辑成本估算。
- `Model.*` / `Runtime.ModelPlan`：Transformer 表达、模型任务及 effect 依赖；与 Tensor task IR 不同层级。
- `Backend.*`：CPU/Metal 执行与 prefill 策略；`GGUF.*`：模型格式、权重与量化存储。

生产模型支持 Llama/Qwen3 家族，F32/Q8_0 权重路径；其他 GGML 格式识别不等于执行支持。CPU layer-major chunk 32，Metal LastLogits token-major chunk 8；参考路径保留。GPU batching 并不等于真正 batched MatMul。

## 数学与编译约定

见 [数学与编译器说明](docs/compiler-and-math.md)。保持 FP32 运算顺序、归约顺序、NaN/Inf 与 signed zero 语义；不为简化公式而隐式改变数值行为。

## 后续路线（建议，尚未实现）

M9：Reverse-mode AD；M10：Training/LoRA；M11：按真实需求扩展 dtype、量化、batched MatMul 和 scheduling；M12：WebGPU/WASM；M13：分布式执行。M8.4 收尾验收和基准后，M8.5 先测多行投影，再进入 M9。模型扩展可独立安排。

原始设计及阶段报告见 [历史档案](docs/history/README.md)。当前构建和验收入口见 README。

C2 最终验收见 [验收流程](docs/c2-acceptance.md)，阶段变更见 [C2 历史](docs/history/C2.md)。归档摘要与 C2 报告的目录编号不同，不能混用。
