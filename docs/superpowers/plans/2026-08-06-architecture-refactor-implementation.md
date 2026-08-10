# 架构重构实现方案：围绕两个用户任务阶段化落地

> **历史实施文档｜状态：已执行、已归档**
>
> 日期：2026-08-06
>
> 本文保留兼容迁移阶段的实施顺序、检查点和当时语义，不是当前 API 或待执行计划。文中的 `+wbsr`、`wbsr.*` 与 `wbsr:*` 均为已删除的旧路径/旧 identifier，不可作为当前调用接口。
>
> 当前入口与架构请参阅 [`README.md`](../../../README.md) 和 [`docs/architecture/整体架构设计.md`](../../architecture/整体架构设计.md)。
>
> 对应历史设计：[`../specs/2026-08-06-architecture-refactor-design.md`](../specs/2026-08-06-architecture-refactor-design.md)。兼容迁移已实施；`+wbsr` 兼容层于 2026-08-07 后续破坏性阶段删除。

## 1. 文档目的

本文把目标架构转换为可执行、可验证和可回滚的实现流程。本文只定义后续实施方式，不表示代码已经迁移。

当前项目真正面向用户的主要任务由两个 example 定义：

| 用户任务 | 当前 example | 新公共入口 |
|---|---|---|
| 处理已有宽带 IQ 文件，完成搜索、提取、识别和解码 | `examples/preview_psd_ddc.m` | `workflows.decodeFile` |
| 使用 CH9364 连续采集，并在 worker 中逐包处理、汇总和清理 | `examples/capture_decode_ch9364_sequence.m` | `workflows.captureDecodeSequence` |

因此，本次重构只建立两个公共 workflow。搜索、分析、单包包装、worker、汇总和清理等步骤放入 `workflows.internal`，不作为新的用户 API。

本次重构的性质是：

- 以两个真实用例收缩公共业务入口；
- 建立 `sigproc` 可复用领域能力层；
- 调整 MATLAB package 路径和依赖方向；
- 让 example 只负责配置、调用和必要展示；
- 在不改变处理结果的前提下迁移唯一实现；
- 使用旧路径兼容垫片保留现有调用方。

本次不是算法优化，也不是一次性全仓库重命名。任何阶段如果改变 PSD、DDC、识别、外部解码、采集或产物语义，都应视为行为回归。

---

## 2. 实施范围和依赖约束

### 2.1 目标依赖方向

```text
examples ─────┬──> workflows ───> sigproc
              └────────────────> sigproc

+tests ───────┬──> workflows
              ├──> sigproc
              └──> wbsr compatibility shims

+wbsr compatibility shims ─────> workflows / workflows.internal / sigproc

legacy/      独立，不参与迁移
tetra_tmo/   独立 Golden Reference，不参与迁移
```

必须满足：

1. `+sigproc` 不引用 `workflows.*`、`tests.*`、examples 或 `wbsr.*` 实现。
2. `workflows.decodeFile` 和 `workflows.captureDecodeSequence` 可以依赖 `sigproc.*` 与 `workflows.internal.*`。
3. `workflows.internal` 可以依赖 `sigproc.*`，但不定义新的公共用户任务。
4. `workflows.internal` 不放置 PSD、DDC、协议识别或后端算法实现。
5. `+wbsr` 在兼容期只保存显式签名转发垫片和必要资源，不保存第二份业务实现。
6. `+tests` 同时验证新 API 和旧 API 兼容入口；正式代码不依赖测试包。
7. 新旧 package 不得互相调用形成循环依赖。

### 2.2 `sigproc` 的准确定位

`+sigproc` 是“面向无线信号采集、处理、识别、解码和展示的可复用领域能力库”，不是严格意义上的纯算法库。

其内部边界为：

```text
+spectrum/+extraction/+recognition  计算能力
+io/+capture                        文件和硬件边界
+decoder                            外部后端边界
+viz                                展示和导出边界
```

这些能力可被两个 workflow、测试和诊断场景独立调用，但不知道完整用户任务，也不决定批次生命周期。

### 2.3 本次保持不变

- PSD 参数、Welch 累计、噪声底和候选检测算法；
- Direct DDC 状态机、滤波、抽取和 flush 行为；
- 六种空口模式的同步、协议验证和仲裁算法；
- `cfg` 字段名、默认值、单位和含义；
- source sample 零基右开区间 `[sourceSampleStart, sourceSampleEnd)`；
- DSD-FME/tetra-kit 命令行、输入格式和输出语义；
- CH9364 命令、有限采集和 `.part` 完成后改名行为；
- sequence FIFO、逐包错误隔离、汇总和清理语义；
- 根目录 `tetra_tmo/` Golden Reference；
- `legacy/`。

### 2.4 不在本次兼容重构中执行

- 增加没有当前 example 或用户调用方支撑的第三个公共 workflow；
- 删除 `+wbsr`；
- `+tests → +testing`；
- 修改既有 `wbsr:*` error/warning identifier；
- TETRA 算法去重、common package 抽取或阈值调整；
- DSD-FME/tetra-kit 通用进程框架；
- 外部后端命令、进程模型、目录布局或格式调整；
- Desktop/Zenity/HTML 展示重写。

以上只能在兼容迁移完成并经过至少一个兼容发布周期后，以独立破坏性版本实施。

---

## 3. 最终实施决策

### 3.1 只有两个公共 workflow

```text
workflows.decodeFile
workflows.captureDecodeSequence
```

不公开：

```text
workflows.recognizeFile
workflows.previewPsdDdcFile
workflows.decodeSequence
workflows.runSequence
```

对应能力分别放入：

```text
workflows.internal.analyzeFile
workflows.internal.previewPsdDdc
workflows.internal.decodeCompletedFiles
workflows.captureDecodeSequence
```

如果未来出现独立、稳定的“只识别不解码”用户需求，再另行设计 `workflows.recognizeFile`；当前不预先建立。

### 3.2 `decodeFile` 覆盖第一个 example 的完整任务

当前 `examples/preview_psd_ddc.m` 实际不只预览 PSD/DDC，它还执行六模式识别、stream 构造和外部后端解码。因此新入口采用：

```matlab
[fileResult, fileReport] = workflows.decodeFile(sourcePath, cfg)
```

而不是继续使用 `previewPsdDdcFile` 作为主任务名。

`decodeFile` 内部复用：

```text
workflows.internal.analyzeFile
→ sigproc.decoder.decode
→ 根据 cfg.display 调用 sigproc.viz
```

### 3.3 sequence 复用公共 `decodeFile`

采集批次不能维护第二套搜索、提取、识别和后端路由链。worker 中：

```text
workflows.internal.decodePackage
└── workflows.decodeFile
```

`decodePackage` 只增加批次语义：

- `packageIndex`；
- package spectrum；
- package result；
- 逐包 MAT report。

### 3.4 `analyzeFile` 保持低风险输出契约

建议 `workflows.internal.analyzeFile` 在第一轮保留现有识别 pipeline 的五输出形式：

```matlab
[frequencySearch, channelizedSignals, identifications, decoderStreams, analysisReport] = ...
    workflows.internal.analyzeFile(sourcePath, cfg)
```

这样：

- `decodeFile` 可以直接使用；
- 旧 `previewPsdRecognitionFile` 垫片可以原样转发；
- 单文件 example 所需详细诊断数据不会丢失；
- 不需要在迁移同时重新设计整个 analysis DTO。

以后若确有必要，可在独立版本中改为单一 analysis struct。

### 3.5 `previewPsdDdc` 只保留兼容诊断

现有 `previewPsdDdcFile` 是单候选两遍式 PSD/DDC 诊断，不是当前主 example 的完整任务入口。迁移为：

```text
workflows.internal.previewPsdDdc
```

它继续服务旧 API 和 `runPsdDdcPreviewSmoke`，但 README 和两个主 example 不将其作为公共入口。

### 3.6 decoder 有两次不同依据的分发

构造前：

```text
identification.status + identification.standard
    ├── confirmed + TETRA_TMO → tetraKit.makeInputStream
    └── 其他                 → dsd.makeInputStream
```

构造后：

```text
stream.ready + stream.backendHint + stream.standard
    ├── dsd-fme + 支持的四种制式 → dsd.decode
    ├── tetra-kit + TETRA_TMO     → tetraKit.decode
    └── 其他                      → skipped + 既有 reason
```

`backendHint` 是 stream 构造后的字段，不能作为构造前条件。公共 decoder 不跨后端回退。

### 3.7 后端按契约对称，不按文件数量对称

统一复用：

- `decoder.emptyInputStream`；
- `decoder.emptyResult`；
- 唯一 hard-bit writer。

不为 tetra-kit 新建只委托 `emptyResult` 的结果模板。若将 hard-bit writer 移到 `decoder.tetraKit.writeInputFile`，必须只移动现有实现、保持字节一致并保留旧垫片。

当前 tetra-kit 后端中的 JSONL 检查与 raw PCM 转换是两个不同职责。如需提取，分别使用：

- `inspectProtocolLog.m`；
- `convertRawAudio.m`。

不创建职责模糊的 `inspectDecodedOutput.m`。

### 3.8 后端资源必须完整迁移

- DSD-FME 必须包括 `decodeWavWithFme.m`。
- tetra-kit 必须包括 `startRecorder.sh`。
- 新 `decode.m` 必须继续通过 adapter 目录相对定位 launcher。
- 后端代码与其非 `.m` 资源属于同一验证和回滚单元。

### 3.9 TETRA DMO/TMO 是一个迁移原子单元

DMO 与 TMO 在目标 package 中平级，但 TMO 继续读取 DMO protocol 排除结构冲突。实施时必须：

- 同时创建 `tetra_dmo` 与 `tetra_tmo`；
- 同时更新全部包内限定名称；
- 保留 `tetra_tmo → tetra_dmo.protocol`；
- 不抽取 common package；
- 不改根目录 `tetra_tmo/`。

### 3.10 package-spectrum DTO 属于 viz 契约

原 pipeline 的：

- `emptyCapturePackageSpectrum`；
- `makeCapturePackageSpectrum`；

迁入 `sigproc.viz.emptyPackageSpectrum` 和 `sigproc.viz.makePackageSpectrum`。workflow 构造、viz 消费，避免 `sigproc.viz` 反向依赖 workflow。

### 3.11 当前版本保留 `+wbsr` 和 `+tests`

兼容重构完成时：

- 新实现位于 `+sigproc`、两个公共 workflow 和 `workflows.internal`；
- `+wbsr` 只保留兼容垫片；
- `+tests` 仍是主测试入口；
- 新旧 API 差分测试继续运行；
- 既有 `wbsr:*` identifier 保持。

---

## 4. 目标文件结构

```text
pattern_recognition/
├── +sigproc/
│   ├── defaultConfig.m
│   ├── +io/
│   │   ├── captureInfo.m
│   │   ├── fileSourceInit.m
│   │   ├── fileSourceRead.m
│   │   └── fileSourceClose.m
│   ├── +spectrum/
│   │   ├── wholeFilePsdInit.m
│   │   ├── wholeFilePsdFeed.m
│   │   ├── wholeFilePsdFinish.m
│   │   ├── findCandidates.m
│   │   └── searchFile.m
│   ├── +extraction/
│   │   ├── directDdcInit.m
│   │   ├── directDdcFeed.m
│   │   ├── directDdcFlush.m
│   │   └── extractFile.m
│   ├── +recognition/
│   │   ├── identify.m
│   │   ├── estimateChannelParameters.m
│   │   ├── fsk2400SymbolView.m
│   │   ├── fsk4800SymbolViews.m
│   │   ├── fskDiscriminator.m
│   │   ├── recognizeFsk4800PhaseBank.m
│   │   ├── slice4FskBits.m
│   │   ├── +dmr/
│   │   ├── +dpmr/
│   │   ├── +nxdn/
│   │   ├── +p25/
│   │   ├── +tetra_dmo/
│   │   └── +tetra_tmo/
│   ├── +decoder/
│   │   ├── decode.m
│   │   ├── makeInputStream.m
│   │   ├── emptyInputStream.m
│   │   ├── emptyResult.m
│   │   ├── +dsd/
│   │   └── +tetraKit/
│   ├── +capture/
│   │   ├── defaultConfig.m
│   │   ├── makeHeader.m
│   │   ├── probe.m
│   │   └── runSequence.m
│   └── +viz/
│       ├── plotRecognition.m
│       ├── plotPsdDdc.m
│       ├── emptyPackageSpectrum.m
│       ├── makePackageSpectrum.m
│       ├── plotPackageSpectrum.m
│       ├── plotSequenceSummary.m
│       ├── exportPackageSpectrumImages.m
│       └── showSequenceSummary.m
│
├── +workflows/
│   ├── decodeFile.m                         # 公共任务一
│   ├── captureDecodeSequence.m              # 公共任务二
│   └── +internal/
│       ├── analyzeFile.m
│       ├── previewPsdDdc.m
│       ├── decodePackage.m
│       ├── decodeCompletedFiles.m
│       ├── emptyPackageResult.m
│       ├── finalizeSequence.m
│       └── cleanupIntermediates.m
│
├── +wbsr/                                   # 兼容垫片
├── +tests/                                  # 保留主测试入口
├── examples/
│   ├── preview_psd_ddc.m
│   └── capture_decode_ch9364_sequence.m
├── tetra_tmo/                               # 不动
├── legacy/                                  # 不动
├── docs/
├── startup.m
└── README.md
```

`workflows.internal` 是架构上的内部 package。README 和 examples 不直接调用它；旧兼容 API 可以转发到对应 internal 函数。

---

## 5. 两个公共入口的契约

### 5.1 `workflows.decodeFile`

#### 对应用例

```text
examples/preview_psd_ddc.m
```

#### 接口

```matlab
[fileResult, fileReport] = workflows.decodeFile(sourcePath, cfg)
```

`cfg` 省略时使用 `sigproc.defaultConfig()`，与当前单文件入口默认行为一致。

#### `fileResult` 最低稳定字段

阶段 0 应冻结准确字段集合。最低包括：

```text
sourcePath
status
candidateCount
confirmedCandidateCount
identifiedStandards
decoderStartedCount
decodedAudioCount
decoderFailedCount
decoderSkippedCount
decoderRunDirectory
elapsedSec
```

#### `fileReport` 最低诊断字段

```text
analysis.capture
analysis.frequencySearch
analysis.channelizedSignals
analysis.identifications
analysis.decoderStreams
analysis.report
decoder
decoderResults
```

这些字段必须足以支持当前 `preview_psd_ddc.m` 打印：

- capture/PSD/DDC 统计；
- 每个候选载频、带宽和功率；
- 六模式协议证据与参数；
- stream 类型和数量；
- decoder 状态、输入路径、音频路径和日志。

#### 调用流程

```text
workflows.decodeFile
├── workflows.internal.analyzeFile
│   ├── sigproc.spectrum.searchFile
│   ├── sigproc.extraction.extractFile
│   ├── sigproc.recognition.identify
│   └── sigproc.decoder.makeInputStream
├── sigproc.decoder.decode
└── cfg.display 允许时调用 sigproc.viz
```

### 5.2 `workflows.captureDecodeSequence`

#### 对应用例

```text
examples/capture_decode_ch9364_sequence.m
```

#### 接口

```matlab
[completedCaptures, packageResults, runReport] = ...
    workflows.captureDecodeSequence(captureConfig, requestedPackageCount, cfg)
```

保持当前主任务返回契约，不在架构迁移时重设计三个输出。

#### 主进程流程

```text
workflows.captureDecodeSequence
├── 建立 sequence 目录和 worker 配置
├── parfeval(workflows.internal.decodeCompletedFiles)
├── sigproc.capture.runSequence
├── 等待 worker 结果
├── workflows.internal.finalizeSequence
├── workflows.internal.cleanupIntermediates
└── sigproc.viz.showSequenceSummary
```

#### worker 流程

```text
workflows.internal.decodeCompletedFiles
└── FIFO 等待完整 .dat
    └── workflows.internal.decodePackage
        ├── workflows.decodeFile
        ├── sigproc.viz.makePackageSpectrum
        ├── 构造 package result
        └── 保存逐包 MAT report
```

worker 调用 `decodeFile` 前必须关闭 Figure；最终批次展示只在主进程进行。

### 5.3 internal 契约

#### `analyzeFile`

第一轮保持五输出：

```matlab
[frequencySearch, channelizedSignals, identifications, decoderStreams, analysisReport] = ...
    workflows.internal.analyzeFile(sourcePath, cfg)
```

#### `previewPsdDdc`

保持现有三输出单候选诊断：

```matlab
[frequencySearch, channelizedSignal, report] = ...
    workflows.internal.previewPsdDdc(sourcePath, cfg)
```

#### `decodePackage`

保持现有批次单包入口形式：

```matlab
[packageResult, packageReport] = ...
    workflows.internal.decodePackage(capturePath, packageIndex, cfg, decodeReportDirectory)
```

内部调用 `workflows.decodeFile`，不复制文件处理算法。

---

## 6. 文件迁移矩阵

### 6.1 配置、I/O、PSD 和 DDC

| 当前路径 | 新实现路径 | 旧路径处理 | 主要验证 |
|---|---|---|---|
| `+wbsr/defaultConfig.m` | `+sigproc/defaultConfig.m` | 同签名转发 | 默认配置 `isequaln` |
| `+wbsr/+io/captureInfo.m` | `+sigproc/+io/captureInfo.m` | 转发并保留 identifier | CH9364/RAWIQ source smoke |
| `+wbsr/+io/fileSourceInit.m` | `+sigproc/+io/fileSourceInit.m` | 同签名转发 | 格式与初始化 |
| `+wbsr/+io/fileSourceRead.m` | `+sigproc/+io/fileSourceRead.m` | 同签名转发 | chunk/sample 边界 |
| `+wbsr/+io/fileSourceClose.m` | `+sigproc/+io/fileSourceClose.m` | 同签名转发 | 生命周期 |
| `+wbsr/+spectrum/wholeFilePsdInit.m` | `+sigproc/+spectrum/wholeFilePsdInit.m` | 同签名转发 | PSD state |
| `wholeFilePsdFeed.m` | `+sigproc/+spectrum/wholeFilePsdFeed.m` | 同签名转发 | 分块等价 |
| `wholeFilePsdFinish.m` | `+sigproc/+spectrum/wholeFilePsdFinish.m` | 同签名转发 | NFFT/overlap/tail |
| `+wbsr/+detection/findPsdCandidates.m` | `+sigproc/+spectrum/findCandidates.m` | 旧 detection 入口转发 | 候选排序和功率 |
| `+wbsr/+pipeline/searchPsdCandidatesFile.m` | `+sigproc/+spectrum/searchFile.m` | 旧 pipeline 入口转发 | 单次遍历和报告 |
| `+wbsr/+extraction/directDdcInit.m` | `+sigproc/+extraction/directDdcInit.m` | 同签名转发 | DDC state |
| `directDdcFeed.m` | `+sigproc/+extraction/directDdcFeed.m` | 同签名转发 | chunk 等价 |
| `directDdcFlush.m` | `+sigproc/+extraction/directDdcFlush.m` | 同签名转发 | tail/sample 数 |
| `extractPsdCandidatesFile.m` | `+sigproc/+extraction/extractFile.m` | 旧名转发 | 多候选单次读盘、IQ 差分 |

### 6.2 recognition

| 当前路径 | 新实现路径 | 验证 |
|---|---|---|
| `+wbsr/+recognition/identifyChannelizedSignal.m` | `+sigproc/+recognition/identify.m` | boundary、多候选、六模式 |
| 公共 recognition DSP 文件 | `+sigproc/+recognition/` 对应文件 | 鉴频、symbol view、slice 差分 |
| `+wbsr/+recognition/+dmr/*.m` | `+sigproc/+recognition/+dmr/*.m` | DMR smoke |
| `+p25/*.m` | `+sigproc/+recognition/+p25/*.m` | P25 smoke |
| `+dpmr/*.m` | `+sigproc/+recognition/+dpmr/*.m` | dPMR smoke |
| `+nxdn/*.m` | `+sigproc/+recognition/+nxdn/*.m` | NXDN smoke |
| `+tetra` 中 DMO 文件 | `+sigproc/+recognition/+tetra_dmo/*.m` | DMO/TMO/boundary |
| `+tetra/+tmo/*.m` | `+sigproc/+recognition/+tetra_tmo/*.m` | TMO synthetic/real |

新 implementation 内部不得调用 `wbsr.recognition.*`。

### 6.3 decoder 与后端

| 当前路径 | 新实现路径 | 旧路径处理 | 说明 |
|---|---|---|---|
| `+wbsr/+decoder/emptyInputStream.m` | `+sigproc/+decoder/emptyInputStream.m` | 转发 | 统一 stream |
| `emptyResult.m` | `+sigproc/+decoder/emptyResult.m` | 转发 | 唯一 result 模板 |
| `makeInputStream.m` | `+sigproc/+decoder/makeInputStream.m` | 转发 | 构造前分发 |
| `decode.m` | `+sigproc/+decoder/decode.m` | 转发 | 构造后严格路由 |
| `writeUnpackedHardBits.m` | `+sigproc/+decoder/+tetraKit/writeInputFile.m` | 原签名转发 | 字节不变 |
| `+wbsr/+dsd/decode.m` | `+sigproc/+decoder/+dsd/decode.m` | 转发 | DSD adapter |
| `+dsd/makeInputStream.m` | `+sigproc/+decoder/+dsd/makeInputStream.m` | 转发 | 四种制式规则 |
| `+dsd/writeInputWav.m` | `+sigproc/+decoder/+dsd/writeInputWav.m` | 转发 | WAV 契约 |
| `+dsd/decodeWavWithFme.m` | `+sigproc/+decoder/+dsd/decodeWavWithFme.m` | 转发 | 必须迁移 |
| `+dsd/inspectDecodedWav.m` | `+sigproc/+decoder/+dsd/inspectDecodedWav.m` | 转发 | 音频统计 |
| `+dsd/emptyDecoderResult.m` | 不创建第二份实现 | 委托统一 result | 兼容名字 |
| `+wbsr/+tetraKit/decode.m` | `+sigproc/+decoder/+tetraKit/decode.m` | 转发 | 后端生命周期 |
| TMO stream 构造分支 | `+tetraKit/makeInputStream.m` | 过渡垫片 | 从公共构造器提取 |
| `+tetraKit/startRecorder.sh` | 新 adapter 同目录 | 兼容期旧资源保留 | 新 decode 相对定位 |
| decode 内 JSONL 检查 | `+tetraKit/inspectProtocolLog.m` | 内部提取 | 行为不变 |
| decode 内 raw 转换 | `+tetraKit/convertRawAudio.m` | 内部提取 | 行为不变 |

### 6.4 capture 与 viz

| 当前路径 | 新实现路径 | 旧路径处理 |
|---|---|---|
| `+wbsr/+capture/defaultProbeConfig.m` | `+sigproc/+capture/defaultConfig.m` | 旧名转发 |
| `makeCh9364Header.m` | `+sigproc/+capture/makeHeader.m` | 旧名转发并保留 identifier |
| `probeFiniteCapture.m` | `+sigproc/+capture/probe.m` | 旧名转发 |
| `runSequentialCapture.m` | `+sigproc/+capture/runSequence.m` | 旧名转发 |
| `+wbsr/+viz/plotRecognitionPreview.m` | `+sigproc/+viz/plotRecognition.m` | 旧名转发 |
| `plotPsdDdcPreview.m` | `+sigproc/+viz/plotPsdDdc.m` | 旧名转发 |
| `plotCapturePackageSpectrum.m` | `+sigproc/+viz/plotPackageSpectrum.m` | 旧名转发 |
| `plotCaptureDecodeSummary.m` | `+sigproc/+viz/plotSequenceSummary.m` | 旧名转发 |
| `exportCapturePackageSpectrumImages.m` | `+sigproc/+viz/exportPackageSpectrumImages.m` | 旧名转发 |
| `showCaptureDecodeSummary.m` | `+sigproc/+viz/showSequenceSummary.m` | 旧名转发，保留 warning |
| `pipeline.emptyCapturePackageSpectrum` | `sigproc.viz.emptyPackageSpectrum` | 原名转发 |
| `pipeline.makeCapturePackageSpectrum` | `sigproc.viz.makePackageSpectrum` | 原名转发 |

### 6.5 pipeline 到两个公共 workflow 与 internal

| 当前对象 | 新目标 | 性质 | 旧路径处理 |
|---|---|---|---|
| `previewPsdRecognitionFile.m` | `workflows.internal.analyzeFile` | 内部分析 | 保留原五输出转发 |
| `previewPsdDdcFile.m` | `workflows.internal.previewPsdDdc` | 兼容诊断 | 保留原三输出转发 |
| 新建 | `workflows.decodeFile` | 公共任务一 | 无旧同义入口 |
| `decodeCaptureFile.m` | `workflows.internal.decodePackage` | 批次单包包装 | 保留原签名转发 |
| `decodeCaptureSequence.m` | `workflows.internal.decodeCompletedFiles` | worker | 保留原签名转发 |
| `runCaptureDecodeSequence.m` | `workflows.captureDecodeSequence` | 公共任务二 | 保留原签名转发 |
| `emptyCaptureDecodeResult.m` | `workflows.internal.emptyPackageResult` | internal DTO | 原名转发 |
| `finalizeCaptureDecodeSequence.m` | `workflows.internal.finalizeSequence` | 汇总 | 原名转发 |
| `cleanupCaptureDecodeIntermediates.m` | `workflows.internal.cleanupIntermediates` | 清理 | 原名转发 |

### 6.6 examples、tests 和文档

| 当前对象 | 本次处理 |
|---|---|
| `examples/preview_psd_ddc.m` | 最终只调用 `workflows.decodeFile` 启动跨领域任务 |
| `examples/capture_decode_ch9364_sequence.m` | 最终只调用 `workflows.captureDecodeSequence` 启动任务 |
| `+tests/runAll.m` | 保持入口；增加两个公共 workflow 与旧 API compatibility 覆盖 |
| 现有 smoke tests | 分阶段切换新 API，同时保留旧/新差分 |
| README | 只展示两个公共 workflow；继续使用 `tests.runAll()` |
| 正式架构/实现文档 | 更新新路径和兼容映射 |
| `startup.m` | 根目录 `addpath` 行为不变 |

---

## 7. 兼容契约

### 7.1 函数和结构体

阶段 0 固定：

- 参数数量、顺序和默认行为；
- 输出数量和顺序；
- struct 字段、类型、shape 和空值表示；
- candidate 顺序与 rank；
- `status`、`reason`、`standard`、`trafficType`、`syncType`；
- `backendHint`、`streamType`、bit/sample format；
- elapsed time 外的确定性报告字段。

差分比较可规范化：

- elapsed time；
- datetime run directory 名；
- `tempname` 根路径；
- Figure handle。

不得忽略状态、reason、文件名、相对目录或产物内容。

### 7.2 error/warning identifier

兼容期保留现有 `wbsr:*` identifier，包括 capture、I/O、viz 和 tetra-kit 的现有错误/警告。新实现可以暂时继续抛出旧 identifier；改名属于后续破坏性版本。

### 7.3 文件和外部进程

必须保持：

- DSD 输入 WAV 的 sample rate、位深、声道和数据；
- tetra-kit `.bits` 每 bit 一个 numeric `uint8` 字节；
- decoder/recorder 命令参数、工作目录和日志重定向；
- `env -u LD_LIBRARY_PATH`；
- timeout、UDP port 和候选顺序；
- recorder 的停止顺序和 clean-exit 判断；
- JSONL 统计；
- raw PCM 到 WAV 的一一对应转换；
- package report、CSV、PNG、MAT 和音频命名；
- cleanup 保留/删除集合。

### 7.4 兼容垫片

垫片必须：

1. 保留旧函数名和显式签名；
2. 保留原 `nargin` 默认行为；
3. 只调用唯一新实现；
4. 原样返回输出；
5. 不复制逻辑；
6. 不使用泛化 `varargin/varargout` 掩盖原契约，除非原函数本身如此；
7. 注释目标 API 和兼容用途。

---

## 8. 分阶段实施流程

通用规则：先测试、再新实现、后旧垫片；每阶段保持仓库可运行。

### 阶段 0：冻结基线和 characterization

#### 步骤

1. 保存当前 `git status`，保护用户已有未提交文件。
2. 运行 `tests.runAll()`，记录每项 passed/skipped/status/reason。
3. 单独运行 capture header、sequential capture 和完整 capture/decode sequence。
4. fixture 可用时运行六模式、独立 TMO 和真实 tetra-kit。
5. 固定旧公共函数、internal 候选函数、identifier、reason、命令和产物树。
6. 建立旧 API 与新 API 差分 helper。
7. 为两个新公共入口定义 result/report characterization。

#### 退出门禁

- 原本 passed 的测试仍 passed；
- skip 条件明确；
- 差分框架自检通过；
- 尚未修改生产实现。

#### 回滚

仅回滚新增测试和规范化 helper，不修改生产行为迁就基线。

### 阶段 1：稳定 TMO stream 构造 seam

1. 在旧命名空间创建 `wbsr.tetraKit.makeInputStream`。
2. 原样提取公共构造器中的 TMO 字段构造。
3. 公共构造器按现有 status/standard 调用。
4. 其他制式继续进入 DSD 构造。
5. 不移动目录、不改 bit 恢复、字段或 reason。

门禁：recognition boundary、TETRA、DSD input、routing 和可用的真实 tetra-kit。

### 阶段 2：迁移叶子能力

按独立子阶段执行：

```text
2A defaultConfig/io
2B spectrum
2C extraction
2D 非 TETRA recognition
2E capture
```

每个子阶段：

```text
添加新路径
→ 更新新实现内部调用
→ 新旧差分
→ 旧实现改垫片
→ 领域 smoke
→ checkcode/静态检查
```

阶段门禁：`tests.runAll()`、capture 补充测试、新实现中无 `wbsr.` 或 `workflows.` 调用。

### 阶段 3：原子迁移 TETRA DMO/TMO

1. 同时创建两个平级 package。
2. 同时更新 DMO/TMO 自引用和跨模式 protocol 引用。
3. 更新统一 `identify`。
4. 运行新 API 测试。
5. 全绿后逐函数建立旧垫片。
6. 确认根目录 `tetra_tmo/` 无变化。

禁止算法优化、common 抽取和拆分 DMO/TMO 提交。

门禁：DMO、TMO synthetic/real、boundary、多候选、六模式、独立 TMO tests。

### 阶段 4：迁移 decoder 和后端

#### 4A unified decoder

迁移 input/result 模板、公共构造器和严格 router，固定所有 unsupported reason。

#### 4B DSD adapter

完整迁移 make stream、WAV writer、FME 调用、WAV inspect 和 decode。

#### 4C tetra-kit adapter

1. 迁移 make stream。
2. 搬移唯一 hard-bit writer，保留旧垫片。
3. 复制 launcher 到新 adapter 目录。
4. 迁移 decode 并验证相对定位。
5. 可选地纯提取 protocol log 和 raw conversion。
6. 旧 decode 改垫片后确认旧 launcher 不执行。

门禁：DSD input/backend、strict routing、hard-bit 字节比较、真实 tetra-kit WAV 逐 sample 比较。

### 阶段 5：迁移 viz DTO 与展示

1. 迁 package-spectrum 空模板和构造函数。
2. 更新新 viz 消费新 DTO。
3. 迁 plot/export 函数。
4. 最后整体迁移 sequence summary 展示。
5. 建立旧 viz 和 DTO 垫片。

不重写 HTML/CSS、Zenity、环境变量处理、warning 或临时文件逻辑。

门禁：DTO 差分、PNG 数量和尺寸、无图形会话自动测试、Desktop 与 Zenity 人工验收。

### 阶段 6：围绕两个用户任务迁移 workflows

#### 6A `internal.analyzeFile`

迁移现有完整多候选分析链，保持五输出。旧识别入口暂时仍运行旧实现，待新 internal 差分通过后改为转发。

门禁：单协议、boundary、多候选、六模式及全部 analysis report 字段差分。

#### 6B 公共 `decodeFile`

1. 调用 `internal.analyzeFile`。
2. 调用 `sigproc.decoder.decode`。
3. 构造 `fileResult/fileReport`。
4. 依据 `cfg.display` 完成单文件展示。
5. 改写 `examples/preview_psd_ddc.m` 的实验分支或新增测试 fixture，验证它只需一次公共任务调用。

门禁：候选、识别、streams、decoder results、音频和日志与当前 example 链路一致。

#### 6C `internal.previewPsdDdc`

迁移旧单候选诊断并建立旧入口垫片。它不是公共任务，不改变主 example。

门禁：`runPsdDdcPreviewSmoke` 和三输出差分。

#### 6D `internal.decodePackage`

1. 调用公共 `decodeFile`，worker 配置关闭 Figure。
2. 构造 package spectrum。
3. 把 file result/report 适配为现有 package result/report。
4. 保持逐包 MAT 文件。
5. 将旧 `decodeCaptureFile` 改为垫片。

门禁：现有单包字段、状态和 MAT 内容；不得复制 analysis/decoder 链。

#### 6E `internal.decodeCompletedFiles`

迁移 FIFO 等待、完成文件处理、逐包错误隔离和 worker report。内部只调用 `internal.decodePackage`。

门禁：worker package 路径解析和 sequence smoke。

#### 6F internal DTO、finalize 和 cleanup

迁移逐包空结果、最终汇总和 cleanup 白名单。不得删除原始 `.dat`、最终音频、CSV、PNG 或最终 MAT。

#### 6G 公共 `captureDecodeSequence`

1. 建立批次目录和 worker 配置。
2. `parfeval` 启动 `internal.decodeCompletedFiles`。
3. 主进程调用 `sigproc.capture.runSequence`。
4. 等待 worker。
5. finalize、cleanup、展示。
6. 旧 `runCaptureDecodeSequence` 改为转发。

门禁：两包假设备 + 假 DSD 完整测试；最终文件树、音频、CSV、PNG、MAT 和 cleanup 与基线一致。

#### 阶段 6 回滚顺序

```text
6G → 6F → 6E → 6D → 6C → 6B → 6A
```

不得先合并第二个公共入口，再补齐 worker/internal。

### 阶段 7：切换两个 examples、测试和文档

1. `preview_psd_ddc.m` 只通过 `workflows.decodeFile` 启动跨领域任务。
2. `capture_decode_ch9364_sequence.m` 只通过 `workflows.captureDecodeSequence` 启动任务。
3. 测试主体优先调用两个新入口和 `sigproc`。
4. 增加旧 API compatibility 分组。
5. README 只展示两个公共 workflow。
6. 更新正式架构、实现和总结文档。
7. `tests.runAll()` 继续作为测试入口。
8. 保留 `+wbsr` 和 `+tests`。

### 阶段 8：后续破坏性版本，当前不执行

仅当至少一个兼容发布周期、下游旧调用清零、真实后端/硬件/图形环境稳定后，再规划：

- 删除 `+wbsr`；
- identifier 改名；
- `+tests → +testing`；
- 删除弃用 API。

---

## 9. 不得合并的变更

1. characterization 测试与生产迁移；
2. 两个公共 workflow 的 API 设计与底层算法修改；
3. TETRA 包移动与算法优化/去重；
4. 后端 namespace 移动与命令、进程、目录改造；
5. `sigproc` 迁移与 workflow 迁移；
6. viz 移动与 Desktop/Zenity/HTML 重写；
7. 建立垫片与删除旧 package；
8. 测试 package 重命名与生产迁移；
9. DMO/TMO 平级迁移的两个部分；
10. tetra-kit code 与 launcher；
11. package-spectrum DTO 与消费者；
12. `decodeFile` 与 `captureDecodeSequence` 的首次落地提交。

---

## 10. 验证矩阵

所有命令从：

```text
/home/lzkj/lzkj_workspace/pattern_recognition
```

执行。

### 10.1 日常回归

```bash
matlab -batch "cd('/home/lzkj/lzkj_workspace/pattern_recognition'); startup; results=tests.runAll();"
```

阶段 0 记录真实通过和 skip；迁移后不允许原本 passed 的能力退化为 skip。

### 10.2 未纳入 runAll 的无硬件集成门禁

```bash
matlab -batch "cd('/home/lzkj/lzkj_workspace/pattern_recognition'); startup; a=tests.runCaptureHeaderSmoke(); b=tests.runSequentialCaptureSmoke(); c=tests.runCaptureDecodeSequenceSmoke(); assert(a.passed && b.passed && c.passed);"
```

### 10.3 decoder 边界

```bash
matlab -batch "cd('/home/lzkj/lzkj_workspace/pattern_recognition'); startup; a=tests.runDsdInputWavSmoke(); b=tests.runDsdBackendSmoke(); c=tests.runDecoderBackendRoutingSmoke(); assert(a.passed && b.passed && c.passed);"
```

### 10.4 TETRA

```bash
matlab -batch "cd('/home/lzkj/lzkj_workspace/pattern_recognition'); startup; a=tests.runTetraRecognitionSmoke(); b=tests.runTetraTmoRecognitionSmoke(); c=tests.runRecognitionBoundarySmoke(); assert(a.passed && b.passed && c.passed);"
```

真实 IQ：

```bash
matlab -batch "cd('/home/lzkj/lzkj_workspace/pattern_recognition'); startup; r=tests.runTetraTmoRealIqSmoke(); disp(r);"
```

若阶段 0 真实通过，迁移后必须真实通过。

### 10.5 六模式显式验收

```bash
matlab -batch "cd('/home/lzkj/lzkj_workspace/pattern_recognition'); startup; r=tests.runSixModeCompositeRecognitionSmoke(); assert(r.passed && strcmp(r.status,'passed'));"
```

### 10.6 独立 TMO Golden Reference

```bash
matlab -batch "cd('/home/lzkj/lzkj_workspace/pattern_recognition'); startup; addpath(fullfile(pwd,'tetra_tmo')); results=tetraTmo.tests.runAll(); disp(results);"
```

不得修改独立 package 适配主项目新路径。

### 10.7 真实 tetra-kit

```bash
matlab -batch "cd('/home/lzkj/lzkj_workspace/pattern_recognition'); startup; r=tests.runTetraKitRealDecodeSmoke(); assert(r.passed && strcmp(r.status,'decoded') && r.audioMatchesReference);"
```

继续验证 protocol message、TCH/S、sample count 和 WAV 逐 sample 相等。

### 10.8 两个公共任务的新增门禁

后续实施时增加两个测试入口，例如：

```text
tests.runDecodeFileWorkflowSmoke
tests.runCaptureDecodeSequenceWorkflowSmoke
```

第一个使用可控本地 fixture，比较：

- 当前 `previewPsdRecognitionFile + decoder.decode`；
- 新 `workflows.decodeFile`。

第二个复用现有假 CH9364 + 假 DSD 测试，比较：

- 旧 `wbsr.pipeline.runCaptureDecodeSequence`；
- 新 `workflows.captureDecodeSequence`。

两个测试都必须比较业务字段和产物，不比较 elapsed time 与随机临时根目录。

### 10.9 硬件和展示

```bash
matlab -batch "cd('/home/lzkj/lzkj_workspace/pattern_recognition'); startup; r=tests.runSequentialCaptureHardwareSmoke(); assert(r.passed);"
```

人工运行：

```matlab
run('examples/preview_psd_ddc.m')
run('examples/capture_decode_ch9364_sequence.m')
```

验收 Desktop、Linux/Zenity、无图形会话、真实后端、最终文件和 cleanup。

### 10.10 静态检查

每个修改的 `.m`：

```matlab
checkcode('修改的文件.m', '-id')
```

仓库：

```bash
git diff --check
grep -RIn 'workflows\.' +sigproc
grep -RIn 'wbsr\.' +sigproc +workflows
```

预期：

- `+sigproc` 中没有 workflow 依赖；
- 新正式实现没有 `wbsr.` 函数调用；
- 允许字符串字面量保留 `wbsr:*` identifier；
- 旧调用只在垫片、compatibility tests 和迁移文档。

---

## 11. 提交和回滚边界

建议变更集：

1. baseline/characterization；
2. TMO stream seam；
3. config/io；
4. spectrum；
5. extraction；
6. 非 TETRA protocols；
7. TETRA DMO/TMO 原子迁移；
8. unified decoder；
9. DSD adapter；
10. tetra-kit adapter + launcher；
11. viz DTO + consumers；
12. internal analyze；
13. public decodeFile；
14. internal sequence chain；
15. public captureDecodeSequence；
16. examples/tests/docs 切换。

每个变更集执行：

```text
确认前置门禁
→ 添加/更新测试
→ 添加新实现
→ 运行新 API 测试
→ 旧实现改垫片
→ 运行旧/新差分
→ 运行阶段回归
→ checkcode + 静态检查
→ 审查 git diff
→ 用户确认后进入下一阶段
```

回滚原则：

- 不覆盖整个工作区；
- 不覆盖用户已有未提交改动；
- 只撤销当前阶段路径；
- DMO/TMO 整体回滚；
- tetra-kit code/launcher 整体回滚；
- viz DTO/消费者整体回滚；
- workflow 按依赖逆序回滚。

---

## 12. 最终验收标准

### 12.1 用户任务

- `examples/preview_psd_ddc.m` 只通过 `workflows.decodeFile` 启动跨领域任务。
- `examples/capture_decode_ch9364_sequence.m` 只通过 `workflows.captureDecodeSequence` 启动完整任务。
- README 只展示这两个公共 workflow。
- internal 函数不作为用户入口。
- 不存在没有真实用例的第三个公共 workflow。

### 12.2 结构

- 新实现位于 `+sigproc`、两个公共 workflow 和 `workflows.internal`。
- `sigproc` 不依赖 workflow、测试、examples 或旧实现。
- TETRA DMO/TMO 平级。
- `tetra_tmo/` 和 `legacy/` 无变化。
- tetra-kit adapter 与 launcher 同目录。
- `+wbsr` 只保留垫片，`+tests` 仍是入口。

### 12.3 调用关系

- `decodeFile` 复用 `internal.analyzeFile`。
- `decodePackage` 复用公共 `decodeFile`，不复制处理链。
- `captureDecodeSequence` 以 `internal.decodeCompletedFiles` 为 worker 根入口。
- 构造前按 identification 分发，构造后按 stream 严格路由。
- DSD-FME 与 tetra-kit 不回退。
- 无新旧实现循环调用。

### 12.4 行为

- 配置、字段、类型、单位、sample 范围和排序与基线一致。
- PSD、DDC、六模式结果与基线一致。
- 后端输入、命令、输出和错误语义一致。
- CH9364、FIFO、worker、报告、展示和 cleanup 一致。
- 当前单文件 example 的详细诊断信息仍可获得。
- 原本 passed 的测试不退化为 skip。
- 新旧 API 差分通过。

### 12.5 兼容

- 旧公开入口仍可运行。
- `tests.runAll()` 仍可运行。
- `wbsr:*` identifier 不变。
- 旧 package 删除与测试 package 改名不混入本轮。

---

## 13. 开始实现前的确认项

开始修改代码前确认：

1. 接受只有两个公共 workflow；
2. 接受 `preview_psd_ddc.m` 对应完整 `decodeFile`，而不是只做 PSD/DDC；
3. 接受 `analyzeFile`、worker、单包包装、汇总和清理属于 internal；
4. 接受 sequence 复用公共 `decodeFile`；
5. 接受本轮保留 `+wbsr`、`+tests` 和旧 identifier；
6. 明确阶段 0 可用的 MATLAB、fixture、真实后端和硬件环境；
7. 保护当前工作区已有未提交文档改动。

确认前不开始 package 移动或生产代码修改。
