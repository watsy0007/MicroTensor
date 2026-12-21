# Historical records

These documents preserve the original milestone reports and design draft. Paths and commands may refer to earlier repository layouts. Current entry points are in the root README and DESIGN.

## Renamed Haskell modules (C2)

- `TestAttentionM2` → `TestReferenceAttention`
- `TestAttentionM365` → `TestBatchAttention`
- `TestBatchM362` → `TestBatchGraph`
- `TestCheckpointM2` → `TestCheckpoint`
- `TestChunkM366` → `TestChunkedPrefill`
- `TestCodeGenM61` → `TestElementwiseCodeGen`
- `TestDynamicM33` → `TestDynamicPrefix`
- `TestFastM1` → `TestFastCPU`
- `TestFormulaM60` → `TestSymbolicFormulas`
- `TestGenerationM2` → `TestReferenceGeneration`
- `TestHardeningM1` → `TestTensorHardening`
- `TestKVM2` → `TestKVCache`
- `TestKVM364` → `TestBatchKVCache`
- `TestLifecycleM3` → `TestRuntimeLifecycle`
- `TestLlamaM2` → `TestLlama`
- `TestM1` → `TestTensor`
- `TestM64` → `TestCompilerContracts`
- `TestMultiM34` → `TestMultiOutputGraph`
- `TestNNM2` → `TestNN`
- `TestPlanM31` → `TestExternalBindings`
- `TestPrefillM361` → `TestReferencePrefill`
- `TestRopeM363` → `TestRotaryEmbedding`
- `TestSamplingM35` → `TestSampling`
- `TestSessionM1` → `TestCPUSession`
- `TestSessionM32` → `TestPersistentSession`
- `TestStorageM1` → `TestStorageBindings`
- `CasesM61` → `ElementwiseCases`
- `CasesM64` → `CompilerCases`
- `GenerateM61` → `GenerateElementwiseC`
- `GenerateM62` → `GenerateElementwiseMetal`
- `GenerateM63` → `GenerateReductionKernels`
- `GenerateM63Fusion` → `GenerateRowFusionKernels`
- `GenerateM64` → `GenerateCompilerTestKernels`
- `BenchmarkM2` → `BenchmarkReferenceForward`

## C2 native header names

- `native/generated_m61.h` → `native/generated_elementwise.h`
- `native/validate_m64.h` → `native/compiler_validation.h`

The exported FFI symbols, historical targets and benchmark paths are unchanged.
C2.4 adds directory guides for native code, tools and reference build rules;
numbered experiment scripts remain in place to preserve reproducibility.
