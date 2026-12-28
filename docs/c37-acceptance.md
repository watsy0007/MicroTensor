# C3.7 验收

所有命令从仓库根目录执行。建议在独立工作树从空 build 目录开始。
Docker 和 macOS 共享该目录，先完成 Docker 导出再运行主机测试。
每个阶段可独立重跑。加 `--dry-run` 可先检查命令。

## Docker 与 Nix

```sh
mhs --version
python3 tools/final-c3.py core
python3 tools/final-c3.py cpu
make metal-export
```

core 无需模型，依次运行表达式与 AD、图契约、低栈执行、NumPy M10、
共享回归、Native CPU、AOT、GEMM，以及表达式、Tensor、视图、内存、
Arena 和大图基准。test-aot 同时导出供主机使用的 C、MSL 和调度表。
重复运行时 Make 复用未过期的测试程序，每个测试仍会执行。

cpu 和 metal 需要分别在本机设置 QWEN 与 SMOL，指向 Qwen3-0.6B-Base
Q8_0 和 SmolLM2-135M F32 GGUF。两端应使用相同权重。完整回归复用
validate-runtime.py 的 full 套件，含四种计划、logits、序列和调度检查。
每个后端计划启动 76 个模型进程，预留足够时间和磁盘空间。
各后端独立验证，不能由此推断跨设备逐位一致。

## macOS 主机

```sh
python3 tools/final-c3.py metal
```

先跑生成的 Expr 内核对照与独立 Metal 测试，再构建模型程序并执行完整回归。
C3.5.5 的 M5 实测为 23 个内核、57 次调度、114 次比较，最大绝对误差
1.1920929e-07。该记录仅供对照，本轮需用最新导出物复测。

## 性能基准

在 Docker 跑 `python3 tools/final-c3.py bench-cpu`，在 macOS 跑
`python3 tools/final-c3.py bench-metal`。正确性通过后单独运行，避免同时
编译或在另一端跑基准。使用 LastLogits、64 个解码 token、上下文长度
1、32、128、512、1024。两个模型各比较 native 和 generated，每种组合
运行两轮，交换执行顺序。每轮 3 个 trial，表中记录 6 个样本的中位数。
速率单位为 token/s。异常、非正或缺失的样本会使该阶段失败，速度不设硬阈值。

## 结果读取

每次运行创建独立的 `benches/validation/c3/<stage>-*/` 目录。保留目录及
summary.json，其中记录版本、平台、每条命令、耗时、日志文件和退出码。
外层耗时包括构建与进程启动，逐项性能请看日志或 rates 字段。
模型验证的内层 summary.json 还包含二进制与模型指纹、计划对比结果。
只有五个阶段分别成功才完成本次验收。失败时从最后一个任务日志开始排查，
修复后重跑该阶段。代码或权重变更后重跑受影响的阶段。
