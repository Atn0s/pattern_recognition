# 快速 PSD、选择性信道化与五制式验收记录

> 验收日期：2026-07-30
>
> 正式后端：Direct DDC + DSD-FME
>
> 状态：五制式确认通过，四种 4FSK 制式形成非零语音

本文只保留当前实现的验收基线。早期 Gardner、镜像调查、Neo 对照、粗
STFT/CFAR/Tracker 实验过程已经从正式文档中移除。

## 1. 验收链路

```text
完整输入文件
  -> 第一遍整段 Welch 平均 PSD
  -> 所有过门限频率候选
  -> 第二遍一次文件读取
  -> 每候选 Direct DDC
  -> 参数细化
  -> 五制式最短协议验证
  -> DMR/P25/dPMR/NXDN96 DSD-FME
```

本次验收搜索参数：

```text
NFFT                         8192
Welch overlap                20%
minimum power above floor    20 dB
minimum candidate spacing    25 kHz
DC guard                     ±30 kHz
edge guard                   100 kHz each side
maximum candidate count      inf
```

默认 DDC 参数：

```text
target output sample rate    96 kS/s
two-sided passband           40 kHz
passband ripple              0.1 dB
stopband attenuation         80 dB
```

## 2. 五载波 RAWIQ

输入数据属于外部验收样本，不随仓库提交。将`<sampleRoot>`替换为样本所在目录：

```text
<sampleRoot>/synthesized_5sync_2.5MHz.rawiq
<sampleRoot>/synthesized_5sync_2.5MHz.rawiq.json
```

元数据：

```text
sample rate       2.5 MS/s
RF center         0 Hz
duration          6.48 s
complex samples   16,200,000
format            CI16 little-endian interleaved IQ
```

dPMR 已从 0 Hz 移到约 `+200 kHz`，因此五路信号都避开默认直流保护区。

### 2.1 宽带候选

本次验收使用20 dB门限得到5个候选：

```text
+200.133 kHz  dPMR
-800.003 kHz  DMR
-399.646 kHz  P25 Phase 1
+400.144 kHz  NXDN96
+800.297 kHz  TETRA DMO
```

五个候选全部进入第二遍 DDC 和五制式验证，没有因功率排名被截断。

20 dB是2026-07-30五载波和多格式回归的可复现验收条件，不再是当前真实设备联调
默认值。2026-07-31发现DMR I/Q镜像可通过Voice Sync后，当前默认门限临时提高到
35 dB；原因、代价和正式处理方向见
[连续采集与解码联动](连续采集与解码联动.md)。

### 2.2 参数和协议结果

| 制式 | 细化载频 | 残余频偏 | 99% 占用带宽 | 协议证据 | 状态 |
|---|---:|---:|---:|---|---|
| dPMR | +200.127 kHz | -5.4 Hz | 3.392 kHz | FS1–FS4 + protected block | confirmed |
| DMR | -799.991 kHz | +11.3 Hz | 7.315 kHz | Data Sync + Slot Type | confirmed |
| P25 Phase 1 | -399.641 kHz | +5.0 Hz | 7.849 kHz | Frame Sync + NID | confirmed |
| NXDN96 | +400.141 kHz | -3.1 Hz | 7.381 kHz | protected channel CRC + tail | confirmed |
| TETRA DMO | +800.270 kHz | -27.5 Hz | 19.779 kHz | DSB + SCH/S | confirmed |

`99% 占用带宽`是当前波形的净功率积分结果，不是标称信道间隔。

### 2.3 耗时

同一次完整识别运行：

| 阶段 | 耗时 |
|---|---:|
| 第一遍 PSD | 1.124 s |
| 五候选 Direct DDC | 9.001 s |
| 五候选协议识别 | 4.171 s |
| PSD + DDC + 协议总计 | 18.253 s |

这些数值用于记录当前机器和输入的基线，不作为跨机器性能承诺。

### 2.4 DSD-FME

```text
dPMR        decoded
DMR         decoded
P25_PHASE1  decoded
NXDN96      decoded
TETRA_DMO   按设计不生成DSD输入
```

验收运行目录记录为：

```text
artifacts/dsd/run_20260730_095859_346/
```

`artifacts/` 不受 Git 管理；目录名只用于关联当次本地语音和日志。

## 3. dPMR 音频片段改进

dPMR 模板源区间使用零基右开时间范围：

```text
[7.5, 9.0) s
```

原区间为 `[0.2, 1.7) s`。新片段包含更连续、明显的语音业务。

| 指标 | 原片段 | 当前片段 | 变化 |
|---|---:|---:|---:|
| 逐路验收 PDU | 13 | 31 | +18 |
| FME 语音时长 | 2.32 s | 4.48 s | +2.16 s |
| audio error | 160 | 100 | -60 |
| RMS 幅度 | 0.058 | 0.128 | +0.070 |

当前细化结果：

```text
coarse candidate       +200.133 kHz
refined carrier        +200.127 kHz
residual offset        -5.4 Hz
99% occupied bandwidth 3.392 kHz
```

该调整只改善测试模板的业务内容和解码可听性，没有放宽 dPMR 同步、Hamming 或
CRC 门限。

## 4. DMR 实录基线

BVSP 和 CH9364 实录用于验证：

- CH9364 低 12 bit 符号扩展和 2048 归一化；
- 61.44 MS/s 宽带输入的两遍处理；
- DMR MS Voice Sync；
- 固定 10 相位搜索；
- 48 kHz 鉴频 WAV；
- DSD-FME 非零语音输出。

`1.bvsp` 至 `5.bvsp` 均能确认 DMR/MS Voice。CH9364 实录也完成协议确认和
DSD-FME 闭环。实录中出现的镜像或非线性频点可以形成能量候选，但没有通过协议
验证时保持 `unknown`。

## 5. 分阶段正确性

### 5.1 输入

- BVSP 文件头长度和 payload 对齐检查通过；
- CH9364 二进制高 4 bit 不作为符号位；
- CH9364 文本文件名元数据恢复通过；
- RAWIQ 文件长度与 JSON `sampleCount` 一致性检查通过；
- 不同 Chunk 大小得到相同连续复数样点。

### 5.2 PSD

- 增量结果与同窗、同重叠的官方批处理 Welch 参考一致；
- Chunk 划分不改变 frame 网格；
- EOF 不足完整 frame 的尾部有明确计数；
- 无过门限谱峰时返回空候选。

### 5.3 Direct DDC

- Chunk 边界不改变输出；
- NCO 相位和滤波状态跨调用连续；
- 第二遍一次读取可以同时提取多个候选；
- flush 只返回真实输入对应的输出，不返回补零尾部。

### 5.4 协议

| 制式 | 自动测试重点 |
|---|---|
| DMR | Voice/Data、Slot Type、同步误码边界、10 个起始相位 |
| P25 | NID BCH/parity、合法/保留 DUID、纠错门限 |
| dPMR | FS1–FS4、反极性、Hamming/CRC |
| NXDN96 | LICH、功能信道、卷积码、CRC 和 tail |
| TETRA DMO | DSB 固定字段、SCH/S、字段约束 |

### 5.5 最终决策

- 只有一个协议验证器通过时为 `confirmed`；
- 全部失败时为 `unknown`；
- 多个通过时为 `ambiguous`；
- 未确认候选不生成外部解码输入；
- TETRA 确认后仍不生成 DSD 输入。

## 6. 后端结论

正式执行链路只保留 DSD-FME。不同制式的调用选项、输入 WAV 和输出目录已经由
自动假后端测试覆盖。

DSD-Neo 的历史对照不再属于正式配置、依赖或验收要求，仓库内旧 AppImage 已经
移除。后续若更换语音后端，应通过 `sigproc.decoder.dsd` 适配边界重新验收，不能进入制式
识别逻辑。

## 7. 自动回归结果

清理后的 14 项测试：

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

执行：

```matlab
startup;
results = tests.runAll();
```

验收状态：

```text
14 项回归通过
checkcode 0 条告警
```

## 8. 验收结论

当前原型已经完成：

1. 宽带文件两遍式候选搜索；
2. 全部候选选择性信道化；
3. 五制式协议证据确认；
4. 四种 4FSK 制式 DSD-FME 非零语音闭环；
5. TETRA DMO SCH/S 参数输出；
6. 输入、算法和外部进程边界的自动回归。

尚未覆盖的低信噪比、短突发、时钟偏差、衰落、同频和完整业务解析属于后续
增强范围，不改变当前快速识别原型的验收结论。
