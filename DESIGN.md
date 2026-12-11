# MicroTensor — 设计与实施规划

状态：初始设计 / 未经运行验证。项目名暂定 MicroTensor。

## 1. 目标与边界

使用 MicroHs 实现可阅读、可维护、可逐步优化的 AI 引擎。先本地推理，再微调（LoRA、QLoRA）、训练，最后探索异构分布式。不是通用编译器，不追求语言特性展示，也不预设超越 llama.cpp。参考 tinygrad 的 lazy tensor、自动微分、代码生成与执行计划；参考 llama.cpp 的 GGUF、量化和 KV；借鉴 Repa 的延迟索引、Accelerate 的共享分析、Futhark 的融合与内存复用、Halide 的算法与调度分离。

核心尽量只依赖 MicroHs base；允许 OS API、C/Objective-C 薄桥、编译器和设备驱动。Haskell 负责数学、图、优化和策略；原生代码负责连续内存和计算热点。优先普通 ADT、record、模式匹配、高阶函数；避免过度类型级编程和隐式资源管理。

目标设备：24 GB Apple Silicon MacBook Air、64 位 Raspberry Pi 5（2 GB）；浏览器 WASM/WebGPU 为后续目标。Linux 容器用于 CPU 开发和正确性测试，Metal 必须在 macOS 宿主机执行。

## 2. 架构

```text
Model / NN / Tokenizer
        ↓
Tensor DSL → explicit DAG → reverse AD (later)
        ↓
Graph rewrite / shape / dtype / layout
        ↓
Schedule / memory planner / execution plan cache
        ↓
Kernel lowering (delayed indexing) / C, MSL, WGSL
        ↓
Runtime / Storage / Fence / Device
        ↓
CPU scalar + NEON | Metal | WebGPU | Remote workers
```

Tensor 的惰性是显式 DAG，而不是依赖 Haskell thunk。局部融合使用 `Index -> Expr`；全局图负责共享、归约边界、生命周期和自动微分。模型数学与设备执行分离。

以下 Haskell 片段是接口草案，不是已实现模块：

```haskell
type Shape = [Int]
type NodeId = Int
type StorageId = Int

data DType = F32 | F16 | BF16 | Q4_0 | Q8_0 | Q4_K | Q6_K

data Device = CPU | Metal Int | WebGPU Int | Remote String Device

data Layout = Layout { offset :: Int, strides :: [Int] }
data Tensor = Tensor { node :: NodeId, shape :: Shape, dtype :: DType }
data Op = Input StorageId | Scalar Float | Add NodeId NodeId
        | Mul NodeId NodeId | Exp NodeId | MatMul NodeId NodeId
        | ReduceSum Int NodeId | View Layout NodeId

data Format = Format { blockElements :: Int, blockBytes :: Int }
format F32  = Format 1 4
format F16  = Format 1 2
format Q4_0 = Format 32 18
format Q8_0 = Format 32 34
```

Format 仅示例，其他类型需补齐；量化 block 的索引不能直接套用普通元素 stride。明确 offset/stride 单位、对齐、溢出检查、广播和非连续 reshape 规则。NodeId 在 graph 内唯一；结构去重不能误合并可变 buffer 的不同版本。

```haskell
silu x = x / (1 + expT (-x))
rmsnorm eps w x = w * x / sqrtT (meanAlong (-1) (x*x) + eps)
softmax axis x = e / sumAlong axis e
  where e = expT (x - maxAlong axis x)
attention mask q k v = softmax (-1) (q # transpose k / scale + mask) # v
  where scale = scalar (sqrt (fromIntegral (headDim q)))
```

归约保留维度用于广播；attention 示例仅表达数学，不包含 GQA、RoPE、QK norm、KV、mask 边界及全遮罩行处理。模型实现必须与参考输出对齐。

## 3. 内存与量化

- 权重、激活、KV、梯度采用连续外部 Buffer，不用 `[Float]` 存大张量。`Foreign.Marshal.Array` / `Foreign.Storable` 可作为 CPU 原型；ByteString 用于二进制解析，不假设高级 map 无装箱。
- Storage registry 记录设备、字节数、对齐、所有权、引用和 fence。Tensor view 共享 storage；广播 stride=0；不兼容 reshape 必须 materialize。避免把裸指针放进可远程序列化的图。
- GGUF 使用 mmap、边界验证、文件对齐和原始量化 block；Q4_0 每 32 元素 18 B，Q8_0 为 34 B。Kernel 内融合解量化和 dot，避免完整 FP32 权重副本。
- KV Cache 预分配，位置和有效长度作为运行时参数；明确原地写入与读写依赖。先连续 KV，后续再考虑 paged KV、量化 KV 和 SSD offload（容量换带宽，不替代 DRAM）。
- 按 liveness 复用临时 arena；GPU 完成 fence 前不得回收；训练时保留反向所需激活。外部内存单独计量，GC 不负责设备内存生命周期。
- Metal shared buffer / bytesNoCopy 需验证页对齐、长度、映射权限和生命周期；统一内存不等于自动零拷贝。WebGPU 不能假设共享 WASM 内存。

## 4. 执行与优化

先标量 CPU 参考实现，再 NEON、Metal。避免每元素 FFI，采用每 kernel 或批量 command 提交。计划缓存键包含模型/图版本、dtype、shape bucket、设备能力和 kernel 配置；prefill 与 decode 分开。位置和有效 KV 长度动态传入，不每 token 重建图。缓存失效与资源释放明确。

优化顺序：正确性 → 连续布局 → 预分配 → 计划缓存 → elementwise fusion → reduction → 量化 GEMV/GEMM → tiling / online softmax / FlashAttention → autotune。不能将普通 attention 表达式直接等同于 FlashAttention。融合必须避免重复归约和共享昂贵子图；浮点重写注意 NaN、Inf、舍入和累加精度。

MicroHs 自身：跟踪 GC、构造器布局、PGO 和 asm-eval ARM64/JIT；默认 master 锁定提交，实验分支独立验证。JIT 不等于 Tensor SIMD 编译器。不要先改 RTS 或自建 GC。显式 seq/evaluate/foldl' 等严格边界也需测量；不假设 GHC 的 UNPACK、PrimArray、BangPatterns 优化完全可用。

## 5. 模型、训练和分布式

阶段 A：小型 TinyStories/llama2.c 兼容模型，FP32 CPU，tokenizer、RoPE、RMSNorm、SwiGLU、causal attention、KV、采样。逐层与参考结果比较。

阶段 B：Qwen3-0.6B，按真实 config/权重检查 GQA、QK norm、RoPE、词表与模板；GGUF Q8_0 再 Q4_0，后续 K-quants。Mac Metal 优化，Pi 小模型或量化推理。

阶段 C：反向模式 AD，VJP 按 op 定义，拓扑逆序、共享梯度累加、广播反归约；有限差分验证。先小网络，再 LoRA；冻结基座，QLoRA 使用量化权重与浮点适配器。优化器状态、随机数、checkpoint、混合精度与 loss scaling 后续完善。训练与推理共用图和 kernel，不共用错误的内存释放策略。

阶段 D：CloudMicroHaskell 组合子图迁移用于控制面；数据面显式传输 tensor bytes。远程引用包含 node/device/storage ID、版本、所有权和生命周期；不传裸指针。先可信 LAN、Mac/Pi 异构功能验证，再 pipeline parallel（权重/KV 驻留、传激活），之后 data parallel / allreduce。表达式迁移不能消除网络带宽、延迟、故障恢复或安全问题。远程 API 与跨架构兼容性待实测。

阶段 E（可与 C 并行）：MicroHs WASM 生成 WGSL 和计划，JS 薄 runtime 管理 WebGPU buffer、pipeline、异步提交。模型数据尽量不经过 Haskell list/WASM 重复复制。Emscripten + Emdawnwebgpu FFI 为备选，不预设兼容。检查浏览器 buffer limit、FP16/subgroup feature 和 device loss。

## 6. 建议目录（未来模块，不是当前已实现文件）

```text
app/Main.hs
src/Tensor.hs       # DSL / shape / dtype
src/Graph.hs        # DAG / sharing
src/Storage.hs      # buffer / view / ownership
src/NN.hs           # model math
src/Model/GGUF.hs
src/Model/Qwen.hs
src/Kernel.hs       # scalar/index/kernel IR
src/Schedule.hs     # plan / memory / fusion
src/Runtime.hs      # backend interface
src/Autograd.hs     # later
native/             # scalar.c, neon.c, metal.m
web/                # JS bridge / WGSL
bench/              # runtime and inference benchmarks
test/               # golden outputs / gradients
DESIGN.md
Dockerfile
compose.yaml
flake.nix
Makefile
```

## 7. 开发环境与启动

当前交付只有环境骨架和 packed FP32 smoke，不是推理引擎。Nix 提供工具链与 MicroHs 源码输入；使用上游 `make install` 安装到 HOME 下的 `.mcabal`，避免假设 CABALDIR 能重定位整个安装。首次安装需要网络和 C 编译器。master 是默认基线而非正式稳定 release；首次生成 lock 后固定提交，验证后可切换正式 tag。asm 输入也随 lock 固定。

```sh
# 项目根目录，若使用 git，先 git add 新文件以便 flake 可见
for v in global-nix global-nvim-data global-nvim-cache global-nvim-state; do
  docker volume create "$v"
done
docker compose run --rm dev
# 容器内
make toolchain
make smoke
```

首次 `nix develop` 自动生成 flake.lock；提交该文件。也可在宿主机先 `nix flake lock`。不要每次启动更新 lock。共享 /nix volume 必须来自兼容的 Nix 环境，已有 volume 不会被镜像自动升级；不要删除其他项目使用的全局 volume。Neovim 配置只读挂载，插件缓存可写；如配置需要写入，使用项目独立副本。不要同时在多个容器修改同一工具链目录。宿主机和容器的二进制不可混用。

macOS 原生：安装 Nix 和 Xcode Command Line Tools 后：

```sh
nix develop
make toolchain
make smoke
xcrun --sdk macosx --show-sdk-path
```

Metal bridge 后续使用系统 SDK / clang；容器不支持宿主 Metal。asm-eval 实验：`nix develop .#asm` 后 `make toolchain && make smoke`。这会覆盖当前 HOME 的 MicroHs 安装，建议在独立 HOME 或独立容器 volume 实验；返回默认 shell 后重新安装。当前 Makefile 只验证来源标记，不保证 asm/JIT 已启用；检查该分支实际构建开关及 runtime 日志后再做 A/B。

## 8. 里程碑与验收

| 阶段 | 交付 | 验收 |
|---|---|---|
| M0 | 环境、连续内存 smoke | Mac/Linux ARM64 编译运行；记录版本 |
| M1 | FP32 tensor + CPU scalar | shape/layout/broadcast/reduce/matmul golden tests |
| M2 | TinyStories 推理 | logits 与参考实现容差内一致；KV decode 与 full forward 对齐 |
| M3 | GGUF + Qwen | Q8/Q4 解码正确；模型加载不生成完整 FP32 副本 |
| M4 | NEON/Metal + plan cache | prefill/decode tok/s、峰值内存、冷/热启动对比 |
| M5 | AD + LoRA | finite difference、loss 下降、冻结权重不变 |
| M6 | WebGPU | 浏览器正确性、buffer 生命周期和性能 |
| M7 | 分布式 | 远程表达式与数据分离、断线处理、通信量统计 |

每次 benchmark 记录硬件、OS、MicroHs commit、编译选项、模型 hash、量化、context、batch、线程、温度和重复次数。分别测 DAG 构建、GC、FFI、kernel、内存峰值；比较 master/asm/PGO 必须同条件。MacBook Air 注意持续负载降频。不要把理论带宽或 GC 单项改善当作端到端 tok/s。

## 9. 参考资料与待验证项

- MicroHs: https://github.com/augustss/MicroHs ; https://github.com/augustss/MicroHs/tree/asm-eval
- tinygrad: https://github.com/tinygrad/tinygrad
- llama.cpp: https://github.com/ggml-org/llama.cpp ; https://github.com/karpathy/llama2.c
- Repa: https://github.com/DDCSF/repa ; Accelerate: https://github.com/AccelerateHS/accelerate
- Futhark: https://futhark-lang.org/ ; Halide: https://halide-lang.org/
- CloudMicroHaskell: https://www.krook.dev/papers/cloudHaskell2026.pdf
- WebGPU: https://www.w3.org/TR/WGSL/ ; https://emscripten.org/docs/porting/multimedia_and_graphics/WebGPU-support.html
- 学习资料：Build a Large Language Model (From Scratch)、Programming Massively Parallel Processors、CSAPP。

未验证：Docker 镜像 tag 拉取、Nix 求值和 lock 生成、MicroHs 实际安装/编译、asm/JIT 开关、Metal 零拷贝、WASM FFI、远程执行 API。当前环境没有 Docker/Nix，不能声称启动成功。设计片段非完整可编译实现。默认项目名、master 基线、开发工具集合、先 CPU 后 GPU 的实施顺序为本次设计选择，可调整。
