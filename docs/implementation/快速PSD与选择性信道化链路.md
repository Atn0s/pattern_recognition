# 2026-07 五载波快速 PSD 与选择性信道化验收记录

> 验收日期：2026-07-30
> 历史链路：Direct DDC + DSD-FME
> 结论：五种模式确认通过，四种 4FSK 制式形成非零语音

本文是 **2026-07 五载波历史验收快照**，保留当次样本、参数、结果和性能数值，不描述
2026-08 的当前默认配置或完整六模式公共接口。当时的 **20 dB 门限**与 **14 项
`runAll`** 都只是当时事实。当前单文件链路、默认值和 21 项日常回归请以
[快速识别链路：单文件 workflow 操作与接口参考](快速识别链路完整说明.md)为准。

## 1. 当时的验收链路与参数

```text
完整输入文件
  -> 第一遍整段 Welch 平均 PSD
  -> 全部过门限频率候选
  -> 第二遍一次读取源文件
  -> 每候选 Direct DDC
  -> 参数细化
  -> DMR / P25 Phase 1 / dPMR / NXDN96 / TETRA DMO 最短协议验证
  -> 四种 4FSK 进入 DSD-FME
```

本次搜索参数：

```text
NFFT                         8192
Welch overlap                20%
minimum power above floor    20 dB
minimum candidate spacing    25 kHz
DC guard                     ±30 kHz
edge guard                   each side 100 kHz
maximum candidate count      inf
```

DDC 参数：

```text
target output sample rate    96 kS/s
two-sided passband           40 kHz
passband ripple              0.1 dB
stopband attenuation         80 dB
```

20 dB 是 2026-07-30 五载波和多格式回归的可复现验收条件。2026-07-31 发现 DMR
I/Q 镜像可通过 Voice Sync 后，默认值曾临时提高到 35 dB；镜像证据和漏检代价见
[连续采集与解码联动](连续采集与解码联动.md)。

## 2. 五载波 RAWIQ

当时输入是仓库外部样本：

```text
<sampleRoot>/synthesized_5sync_2.5MHz.rawiq
<sampleRoot>/synthesized_5sync_2.5MHz.rawiq.json
```

```text
sample rate       2.5 MS/s
RF center         0 Hz
duration          6.48 s
complex samples   16,200,000
format            CI16 little-endian interleaved IQ
```

dPMR 已从 0 Hz 移到约 `+200 kHz`，五路都避开默认直流保护区。

### 2.1 宽带候选

20 dB 门限得到 5 个候选：

```text
+200.133 kHz  dPMR
-800.003 kHz  DMR
-399.646 kHz  P25 Phase 1
+400.144 kHz  NXDN96
+800.297 kHz  TETRA DMO
```

五个候选全部进入第二遍 DDC 和五模式验证，没有按功率排名截断。

### 2.2 参数和协议结果

| 制式 | 细化载频 | 残余频偏 | 99% 占用带宽 | 协议证据 | 状态 |
|---|---:|---:|---:|---|---|
| dPMR | +200.127 kHz | -5.4 Hz | 3.392 kHz | FS1–FS4 + protected block | confirmed |
| DMR | -799.991 kHz | +11.3 Hz | 7.315 kHz | Data Sync + Slot Type | confirmed |
| P25 Phase 1 | -399.641 kHz | +5.0 Hz | 7.849 kHz | Frame Sync + NID | confirmed |
| NXDN96 | +400.141 kHz | -3.1 Hz | 7.381 kHz | protected channel CRC + tail | confirmed |
| TETRA DMO | +800.270 kHz | -27.5 Hz | 19.779 kHz | DSB + SCH/S | confirmed |

`99% 占用带宽`是波形净功率积分结果，不是标称信道间隔。

### 2.3 当次耗时

| 阶段 | 耗时 |
|---|---:|
| 第一遍 PSD | 1.124 s |
| 五候选 Direct DDC | 9.001 s |
| 五候选协议识别 | 4.171 s |
| PSD + DDC + 协议总计 | 18.253 s |

这些数值只记录当时机器和输入，不是跨机器性能承诺。

### 2.4 DSD-FME 结果

```text
dPMR        decoded
DMR         decoded
P25_PHASE1  decoded
NXDN96      decoded
TETRA_DMO   按设计不生成 DSD 输入
```

当次运行目录为：

```text
artifacts/dsd/run_20260730_095859_346/
```

`artifacts/` 不受 Git 管理，该目录名只用于关联当次本地语音和日志。

## 3. dPMR 音频片段改进

dPMR 模板源区间由 `[0.2, 1.7) s` 调整为零基右开的 `[7.5, 9.0) s`，新片段包含
更连续的语音业务。

| 指标 | 原片段 | 新片段 | 变化 |
|---|---:|---:|---:|
| 逐路验收 PDU | 13 | 31 | +18 |
| FME 语音时长 | 2.32 s | 4.48 s | +2.16 s |
| audio error | 160 | 100 | -60 |
| RMS 幅度 | 0.058 | 0.128 | +0.070 |

```text
coarse candidate       +200.133 kHz
refined carrier        +200.127 kHz
residual offset        -5.4 Hz
99% occupied bandwidth 3.392 kHz
```

该调整只改善测试模板业务内容和可听性，没有放宽同步、Hamming 或 CRC 门限。

## 4. DMR 实录与分阶段验收

BVSP `1.bvsp` 至 `5.bvsp` 均确认 DMR/MS Voice；CH9364 实录也完成协议确认和
DSD-FME 非零语音闭环。验收同时确认：

- BVSP 头、payload 对齐与归一化；
- CH9364 二进制低 12 bit 符号扩展，以及文本文件名元数据恢复；
- RAWIQ payload 与 JSON `sampleCount` 一致；
- 增量 PSD 与同窗、同重叠批处理参考一致，chunk 不改变 frame 网格；
- Direct DDC 的 NCO、滤波状态和输出跨 chunk 连续，一次第二遍读取提取全部候选；
- DMR、P25、dPMR、NXDN96 和 TETRA DMO 都必须通过各自协议证据；
- 恰好一个验证器通过为 `confirmed`，全部失败为 `unknown`，多个通过为 `ambiguous`；
- 未确认候选和 TETRA DMO 不生成 DSD 输入。

当时正式语音后端只有 DSD-FME；DSD-Neo 已退出正式配置。当前后端还包含 TETRA TMO
的 tetra-kit 严格路由，详见[当前单文件链路](快速识别链路完整说明.md)。

## 5. 当时的 14 项自动回归

2026-07-30 清理后的 `tests.runAll` 包含以下 **14 项**：

```text
runCh9364CaptureSourceSmoke
runRawIqSourceSmoke
runWholeFilePsdSmoke
runDirectDdcSmoke
runPsdDdcPreviewSmoke
runRecognitionBoundarySmoke
runDmrRecognitionSmoke
runP25RecognitionSmoke
runDpmrRecognitionSmoke
runNxdnRecognitionSmoke
runTetraRecognitionSmoke
runMultiCandidateRecognitionSmoke
runDsdInputWavSmoke
runDsdBackendSmoke
```

当次结果：

```text
14 项回归通过
checkcode 0 条告警
```

这不是当前测试清单。当前 [`+tests/runAll.m`](../../+tests/runAll.m) 为 21 项，覆盖
公共 `decodeFile` workflow、六模式识别、严格后端路由及 tetra-kit 边界。

## 6. 历史验收结论

本次验收建立了五载波快速识别基线：完整文件两遍式搜索、全部候选选择性信道化、
五模式协议确认、四种 4FSK 的 DSD-FME 非零语音，以及输入、算法和外部进程边界回归。
当时未覆盖低信噪比、短突发、时钟偏差、衰落、同频和完整业务解析；这些限制不改变
历史结果，也不应被误写成当前实现能力。
