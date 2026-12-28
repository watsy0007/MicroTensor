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

## M11.2 映射权重与 Tensor 计划

GGUF.Weight.openWeight 从一次已验证的 StorageView 解析名称、类型和维度。
GGUF 的 [in,out] 对应 Tensor 的 [out,in]，向量 [d] 与矩阵 [1,d] 保持不同。
支持 F32 向量、F32 和 Q8_0 矩阵。每行必须包含完整的量化块。
绑定复用 PhysicalLayout 和映射句柄，借用字节时继续检查映射是否有效。
CPU 和 Metal 的模型准备均经过 openWeightView，原有 Metal 缓冲区复制回退保留。

Compiler.Weights.compileWeights 接收输入形状、权重及建图函数。先分配输入槽，
再分配权重槽。共享参数应重复引用同一 Tensor。按 CSE 和裁剪后的 External
槽号保留活跃权重。workspaceElements 以 FP32 元素计，物理权重大小使用
storageBytes 计算。规划仍使用 Tensor 的逻辑形状上限。WeightedPlan 仅供规划，
尚未接入通用投影执行器。不能把 Q8_0 的逻辑转置步幅用作物理字节偏移。

在 Docker 运行 `make test-weights` 验证合成模型，也可用以下命令只读取实际
模型并编译第 0 层 FFN。测试程序仅链接 GGUF 映射和扫描所需的项目原生代码。

```sh
build/obj/tests/weights "$QWEN" "$SMOL"
```

另按 M11.1 执行推理冒烟测试，覆盖现有解码器使用新的权重检查入口。

## M11.3 编译并执行 Linear

Compiler.Weights.compileLinear 用映射权重构造 linearProjection，再通过
lowerLinear 校验裁剪后的任务与视图。当前只接收单个 [m,k] 输入、一个
[n,k] 权重的逻辑转置和一个 [m,n] 输出。含额外操作的图不会被当成 Linear。
Backend.ProjectionCPU.runLinear 使用调用者的 FloatBuffer，runPrefix 支持
容量以内的连续前缀。F32 复用已有 GEMV 和 storage MatMul。Q8_0 单行复用
mt_q8_matvec，多行在最多四行间共享块，保持 FP32 激活且不展开完整权重。

在模型准备阶段为每层的 gate、up、down 各编译一次。CPU 通过
MT_CPU_PREFILL=layer 和 MT_CPU_FFN_BATCH=compiled 显式启用，使用 float 模式。
该路径用于 LastLogits 的 4 至 32 行分块。更短的尾块、AllLogits 和单步解码
保持原路径。不要将 compiled 与 dual 激活模式组合。默认调度不变。
Metal 的 MT_METAL_FFN_BATCH=1 使用同一编译入口及已有的 project8 内核，
仅适用于完整 8 行分块。单行仍由原有 matvec 执行。

Docker 验证（最后一条需要本地模型）：

```sh
make -f mk/projection.mk test
make -j4 test-linear test-weights graph test-aot test-native-compile test-ad
make metal-export
build/obj/tests/linear "$QWEN" "$SMOL"
```

macOS 使用共享的导出目录：

```sh
make -j4 metal
python3 tools/smoke-gguf-plan.py --metal --compiled
```

test-linear 对第一层 gate 和 down 的多组行数及重复输入执行逐行 GEMV 对照，
并抽取末行做 Double 点积对照。合成 GGUF 还检查 LastLogits 和 AllLogits，
并要求出现批处理日志。默认 smoke 仍使用 Qwen dual，--compiled 切到 float。
速度和完整模型的精度需要在目标设备另行测量。

## M11.4 共用 FFN 模板

Compiler.FFN 从 Model.FFN 构建带外部槽的 Tensor 图，校验融合后任务、
输入来源、归约轴、常量、转置和输出。只识别当前的 RMSNorm、三次投影、
SwiGLU 和残差结构。若改变算子顺序或融合规则，应同步检查模板匹配测试。
模板按形状和容量编译，每层绑定自己的权重。单 token 的 Model.FFNPlan
把模板转换为已有的模型任务，保留投影分组、激活精度策略和追踪顺序。
MT_FFN_PLAN=legacy 可作为单 token 对照。

Runtime.FFN 负责 CPU 和 Metal 批量路径。临时槽经 Runtime.Memory 规划，
SwiGLU 覆盖 gate，down 复用已经失效的槽。批量 FFN 临时空间从
2*m*(d+f) 减少到 m*(d+2*f) 个 Float，不含外部 hidden、归一化权重、
后端内核临时区和其他模型存储。单 token 的物理缓冲区保持原状。
批量路径仍须按 M11.3 的开关启用，Q8_0 批量使用浮点激活。

在 Docker 中运行 make test-ffn 和 make metal-export。主机执行 make metal
后运行 python3 tools/validate-ffn.py --metal。两端均可加 --real 使用 QWEN
和 SMOL 指向的模型及 tools/logits.py 约定的词表。默认合成模型有两层，
用于检查跨层权重绑定和临时区复用。每组对照要求 legacy 和 planned 的
47 行结果逐字节一致。批量对照检查实际执行标记、44 行 AllLogits 逐字节一致，
另 3 行 LastLogits 的逐行相对 L2 不超过 2e-5。Dual 仅验证非批量路径。

## M11.5 Attention 与 KV 前缀

Compiler.Attention 按会话容量和模型形状生成模板。Q/K/V 和输出投影
与 Compiler.Weights 共用 linear 的布局匹配。Qwen3 允许 embeddingDim
与 heads * headDim 不同，并在 RoPE 前应用 Q/K 头归一化。
Model.AttentionPlan 逐层绑定权重和缓冲区，供 split、unified 及批量
FFN 前的 Attention 使用。legacy 保留为独立对照。

逻辑 KV 形状为 [capacity,kvHeads,headDim]。编译时检查单查询的
PrefixScores、PrefixSoftmax、PrefixValues 共用同一长度。Tensor 的
标量前缀长度上限为 2^24。运行时将整段降为一个有副作用的操作，
后端在位置 pos 写入 K/V，再读取长度 pos+1 的前缀。即使没有输出，
依赖裁剪也必须保留写入及其输入。KV 仍归会话所有，重置只需回退
有效长度。CPU 和 Metal 沿用原有内核及物理布局。

容器运行 make test-attention-kv 和 make metal-export，macOS 构建
make metal 后运行 python3 tools/validate-attention.py --metal。
脚本可加 --real 使用 QWEN 和 SMOL。关闭批量 FFN，逐字节比较
legacy、split 和 unified 的 24 行 logits。先连续执行 17 个 token，
然后重置并以 8+8+1 重放，再用逆序输入填满缓存，重置后逐个解码
前三个 token。容量和非法 token 检查失败时，位置及输出计数应保持不变。

## M11.6 Transformer 会话执行计划

Compiler.Transformer 在会话初始化时检查层号是否从 0 连续排列，
并通过 linearShape 检查 LM Head 的输入宽度和词表维度。计划以
token 为输入，依次执行 Embedding、各层、Final RMSNorm 和 LM Head。
每一层都有 KV 副作用。编译器分别以空输出和 logits 为根裁剪同一张图，
提取共享前缀和可选的输出阶段。LastLogits 只在请求的最后一个 token
执行输出阶段，中间分块仍须更新每层 KV。

Model.Transformer 为 CPU 和 Metal 共用权重解析和逐 token 执行顺序。
缺少 output.weight 时，LM Head 复用 token_embd.weight 的绑定。
Metal 批量路径将 Embedding 直接写入每个 token 的暂存区。批量 FFN
的切块、缓冲区和命令提交仍由各后端管理。

make test-transformer 使用两层 F32 Llama 和 Q8_0 Qwen3 合成 GGUF。
独立输出矩阵按行反转 Embedding，固定输入序列下每行 logits 必须
按词表维度精确反转。对比逐 token、分块预填充及编译后的批量 FFN，
调度间逐行相对 L2 上限为 2e-5。Dual 仅检查前两种调度。
导出和构建 Metal 后运行 python3 tools/validate-transformer.py --metal。

## M11.7 共享预填充调度

Runtime.Session.prefillChunks 按后端提供的槽位分块。每行携带绝对位置、
token、暂存槽及输出标记。LastLogits 只选择整个请求的最后一行。
执行完一个块才复用槽位，失败时停止派发，整次请求成功后才提交位置。

Runtime.FFN.prepareLayers 负责批量路径的逐层绑定和执行。每层按位置
顺序装入隐藏状态、更新 Attention 和 KV、写回隐藏状态，再执行批量 FFN。
CPU 直接将 Embedding 写入连续矩阵的行视图，块宽最多 32，批量 FFN
仅用于启用该功能且至少 4 行的 LastLogits 块。Metal 为每行显式传入暂存
缓冲区，批量 FFN 仍限 8 行整块，短尾在同一命令缓冲区内逐行执行。
Metal 的 AllLogits 继续逐 token 提交，确保回调读取的是对应行。

make test-transformer test-ffn test-attention-kv 覆盖调度、投影和 KV
回归。graph 包含 1、8、32 个槽位的边界检查和块内失败测试。

## M11.8 架构审查与会话初始化

保留三种职责。Model.Transformer.TransformerPlan 描述模型规格与 GGUF
权重名称。Runtime.ModelPlan 描述依赖与有副作用的任务，裁剪输出时
保留 KV 更新。Runtime.Plan 描述底层张量任务、视图、步长及存储偏移。
三者的生命周期与验证规则不同。共享 Runtime.Dependency 的可达性分析
和 Runtime.Memory 的槽位分配即可，无需把三者合并为同一种任务。

CPU 和 Metal 先通过 sessionPlan 检查模型与容量，再共用逐层权重绑定
和 withTransformerBuffers。后者定义单 token 的临时缓冲区尺寸，由
后端提供分配函数。归一化权重槽需容纳 embeddingDim 和 headDim 中的
较大者。合成 Qwen3 用 64 维 embedding、128 维单头覆盖该边界。
CPU 严格量化策略在首次绑定时检查每个矩阵，避免再打开全部矩阵。
KV、分块暂存区、Attention 分数与命令缓冲区仍由后端管理。

legacy 和 split 仍是 validate-runtime.py 的独立对照。该脚本关闭
批量 FFN，避免继承环境变量后绕过被测路径。批量路径由 validate-ffn.py
和 validate-transformer.py 单独验证。完整验收应覆盖两端真实模型的
计划对照、连续解码、重置、分块、批量 FFN 和性能基线。移除旧入口前
先保留可独立复现的参考实现或固定版本的对照程序。

## M11.9 最终验收

从仓库根目录运行 tools/final-m11.py。每个阶段在 benches/validation/m11
下新建目录，保存命令、日志及 summary.json。可用 --out 指定共享目录，
用 --dry-run 查看命令。Docker 和 macOS 应使用同一份源码、构建产物及
报告目录。两边分别设置 QWEN 和 SMOL，路径可以不同，GGUF 文件内容
必须一致。测试子进程清除 MT_ 开头的环境变量，采用默认调度与精度。

Docker 内运行

    python3 tools/final-m11.py core
    python3 tools/final-m11.py cpu
    python3 tools/final-m11.py bench-cpu

core 无需真实模型，包含合成 GGUF、AOT 和 Metal 导出。cpu 进行真实
Attention、FFN 和完整四路径回归。CPU 日常 Qwen 测试用 Dual 激活，
另保存 native 和 generated 两组 float 激活的 Qwen 结果供 Metal 比较。
Smol 直接复用完整验收输出。保留原始文件供复查。

macOS 主机运行

    python3 tools/final-m11.py metal
    python3 tools/final-m11.py compare
    python3 tools/final-m11.py bench-metal

metal 核对 core 导出文件，执行设备测试和模型验收。compare 使用每个
正确性阶段最后更新的报告，不跳过失败记录。检查源码、导出物、模型
是否一致，逐组验证重置前后字节相同，沿用 tools/logits.py 的 7 个位置、
相对 L2 不超过 1e-4、最大绝对误差不超过 1e-3、Top 5 顺序一致。
两个模型各两种内核，共 28 个检查点。compare 不判定吞吐是否达标。

性能沿用 C3 的 last、上下文 1/32/128/512/1024、64 次解码、两轮各
三次试验的中位数。每个后端 20 行。默认只在 benches/validation/c3 下
存在唯一对应 bench-cpu-* 或 bench-metal-* 的 summary.json 时自动选择。
也可在相应的 bench 命令加 --baseline 指向 C3 的 summary.json。
需人工确认旧报告来自相同设备、模型与设置。正百分比表示吞吐提高。
缺少唯一基线时 comparison 为 not_compared，阶段通过只表示测量成功。

### M11.9.1 批量 FFN 对照

原版 M11.9 清除了所有 MT_ 开关，bench 默认关闭批量 FFN。C3 的脚本
会继承这些开关。用 bench-cpu --c3-retest 或 bench-metal --c3-retest
显式复现 C3 复测建议的配置。CPU Smol 使用 GEMM，Qwen Dual 继续逐
token 执行 FFN。Metal 使用 8 行批量。原有默认配置保持不变。

复测开启时，40 个进程中 CPU 应有 16 个、Metal 应有 32 个执行批量
FFN。检查日志中的实际执行标记。CPU 每个进程只报告一次，Metal 每个
trial 的第一个完整块报告一次。上下文 1 不应触发批量，默认模式也不应
触发。compare 仍校验源码，因此先用原版脚本完成此前的正确性对照。

--c3-retest 默认读取 benches/baseline/c3-transcript 中的历史对话表格，
仅有 3 位小数，缺少当时的执行标记与硬件状态记录。可用 --baseline
指定原始 C3 summary.json 覆盖。历史百分比用于定位问题，归因需要在
同机、同配置下交替运行两版程序。
