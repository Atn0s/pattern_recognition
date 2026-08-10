# 架构重构设计：两个用户任务与清晰能力边界

> **历史设计文档｜状态：已实施、已归档**
>
> 日期：2026-08-06
>
> 本文保留兼容迁移阶段的设计决策和当时语义，不是当前 API 说明。文中的 `+wbsr`、`wbsr.*` 与 `wbsr:*` 均为已删除的旧路径/旧 identifier，不可作为当前调用接口。
>
> 当前入口与架构请参阅 [`README.md`](../../../README.md) 和 [`docs/architecture/整体架构设计.md`](../../architecture/整体架构设计.md)。
>
> 兼容迁移已实施；`+wbsr` 兼容层于 2026-08-07 后续破坏性阶段删除。

## 一、背景与真实用例

当前项目已经形成完整的采集、频率搜索、窄带提取、六种空口模式识别和外部语音解码能力，但代码集中在 `+wbsr`，其中 `+pipeline` 同时包含用户入口、领域编排、worker、结果模板、汇总和清理，模块职责不够清晰。

判断公共架构时，以当前真正面向用户的两个 example 为准：

1. `examples/preview_psd_ddc.m`
   - 处理一个已有宽带 IQ 文件；
   - 执行 PSD 搜索、Direct DDC、六模式识别；
   - 构造 DSD-FME/tetra-kit 输入并严格路由；
   - 输出详细识别信息和可用语音。
2. `examples/capture_decode_ch9364_sequence.m`
   - 配置 CH9364 并连续采集多个包；
   - 在独立 worker 中按 FIFO 处理完成的文件；
   - 汇总语音、CSV、频谱图和 MAT 报告；
   - 清理可重建的中间产物并显示批次结果。

因此，新架构只定义两个公共 workflow：

```text
workflows.decodeFile
workflows.captureDecodeSequence
```

其他流程函数是这两个任务的内部步骤，不提前提升为公共 API。

当前结构还存在以下问题：

1. `+wbsr` 不能直接表达模块职责。
2. `+pipeline` 混合了用户入口、内部 worker、结果模型、汇总、清理和展示 DTO。
3. `+detection` 只有 PSD 候选检测，与 `+spectrum` 边界过细。
4. DSD-FME 与 tetra-kit 的 adapter 边界不一致。
5. TETRA DMO/TMO 使用父子 package，而其他制式平级。
6. example 自己承担了过多跨领域调用，尤其单文件 example 需要先调用识别 pipeline，再单独调用 decoder。
7. 现有公开入口和 `wbsr:*` identifier 已被测试与文档使用，不能在兼容迁移中一次删除。

---

## 二、设计目标

### 2.1 核心目标

- 顶层结构直接对应“可复用能力”和“两个用户任务”。
- example 只负责配置、调用和必要的结果展示，不再实现跨领域业务流程。
- `+sigproc` 提供无业务流程依赖的可复用领域能力。
- `+workflows` 只暴露两个公共入口。
- 其他流程步骤明确归入 `+workflows/+internal`。
- 新实现依赖方向稳定且无循环。
- 六种空口模式在主识别 package 中平级。
- DSD-FME 与 tetra-kit 按真实能力建立清晰 adapter 边界。
- 每个迁移阶段结束时仓库可运行、可测试、可独立回滚。
- 兼容期保留旧入口和现有可观察契约。

### 2.2 不属于本次重构的目标

- 不增加第三个尚无实际用例的公共 workflow。
- 不改变 PSD、DDC、同步或协议识别算法。
- 不改变 `cfg` 字段名、默认值和含义。
- 不改变 DSD-FME/tetra-kit 命令行和输出语义。
- 不重构根目录独立 `tetra_tmo/` Golden Reference。
- 不重构 `legacy/`。
- 不引入通用 pipeline 框架、动态分发配置或复杂元编程。
- 不以 MATLAB 实际函数栈深度作为设计指标。
- 不在兼容迁移中删除 `+wbsr`、重命名 `+tests` 或修改 `wbsr:*` identifier。

---

## 三、架构原则

### 3.1 单向依赖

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

约束如下：

- `+sigproc` 不得依赖 `+workflows`、`+tests`、examples 或 `+wbsr` 实现。
- 两个公共 workflow 可以依赖 `sigproc.*` 和 `workflows.internal.*`。
- `+workflows/+internal` 可以依赖 `sigproc.*`，但不定义新的公共用户任务。
- `workflows.internal` 不放置 PSD、DDC 或协议算法实现。
- `+wbsr` 在兼容期只保存转发垫片和必要兼容资源，不保存第二份业务实现。
- 不允许新旧 package 之间形成循环依赖。

### 3.2 `sigproc` 的含义

`+sigproc` 是“面向无线信号采集、处理、识别、解码和展示的可复用领域能力库”，不是严格意义上的纯算法库。

其中：

- `spectrum`、`extraction`、`recognition` 是计算能力；
- `io`、`capture` 是文件和硬件边界；
- `decoder` 是外部后端边界；
- `viz` 是终端、Figure、Zenity 和图像导出边界。

这些能力都不知道完整用户任务，也不能决定批次生命周期。

### 3.3 公共 workflow 的判定规则

只有直接对应当前用户任务的入口才属于公共 workflow：

```text
已有 IQ 文件 → workflows.decodeFile
CH9364 连续采集与解码 → workflows.captureDecodeSequence
```

内部步骤不因为“可以被另一个函数调用”就提升为公共 API。例如：

- 只执行搜索、提取、识别和 stream 构造的步骤是 `workflows.internal.analyzeFile`；
- 等待完成文件的 worker 是 `workflows.internal.decodeCompletedFiles`；
- 单包批次结果包装是 `workflows.internal.decodePackage`；
- 汇总和清理属于 `workflows.internal`。

如果未来出现独立、稳定且有用户调用方的“只识别不解码”需求，再单独设计 `workflows.recognizeFile`；当前不预先公开。

### 3.4 调用链规则

- `decodeFile` 是单个已有文件的完整处理入口。
- `captureDecodeSequence` 是采集与批次解码入口。
- sequence worker 可以复用 `decodeFile`，因为“完整处理一个文件”是稳定用户任务。
- 内部 helper 必须承担明确职责，不创建一行转发、没有独立契约的文件。
- 领域函数可以调用必要的协议辅助函数；不为减少层数而内联算法。
- example 不重复实现搜索、提取、识别或后端路由。

---

## 四、目标目录结构

兼容迁移完成后：

```text
pattern_recognition/
├── +sigproc/                              # 可复用领域能力
│   ├── defaultConfig.m
│   ├── +io/
│   ├── +spectrum/
│   ├── +extraction/
│   ├── +recognition/
│   │   ├── +dmr/
│   │   ├── +dpmr/
│   │   ├── +nxdn/
│   │   ├── +p25/
│   │   ├── +tetra_dmo/
│   │   └── +tetra_tmo/
│   ├── +decoder/
│   │   ├── +dsd/
│   │   └── +tetraKit/
│   ├── +capture/
│   └── +viz/
│
├── +workflows/                            # 两个公共用户任务
│   ├── decodeFile.m
│   ├── captureDecodeSequence.m
│   └── +internal/                         # 非公共流程步骤
│       ├── analyzeFile.m
│       ├── previewPsdDdc.m
│       ├── decodePackage.m
│       ├── decodeCompletedFiles.m
│       ├── emptyPackageResult.m
│       ├── finalizeSequence.m
│       └── cleanupIntermediates.m
│
├── +wbsr/                                 # 兼容期转发垫片
├── +tests/                                # 本轮继续保留测试入口
├── examples/
│   ├── preview_psd_ddc.m
│   └── capture_decode_ch9364_sequence.m
├── tetra_tmo/                             # 保持不动
├── legacy/                                # 保持不动
├── docs/
├── startup.m
└── README.md
```

`+workflows/+internal` 是架构上的内部 package。README 和 examples 不直接调用它；旧兼容 API 可以在迁移期转发到对应 internal 函数。

---

## 五、可复用能力 `+sigproc`

### 5.1 `+io`：采集文件 I/O

```text
+sigproc/+io/
├── captureInfo.m
├── fileSourceInit.m
├── fileSourceRead.m
└── fileSourceClose.m
```

由 `+wbsr/+io` 直接迁移，只修改 package 引用，不改变文件格式、sample 范围或 chunk 语义。

### 5.2 `+spectrum`：PSD 与候选搜索

```text
+sigproc/+spectrum/
├── wholeFilePsdInit.m
├── wholeFilePsdFeed.m
├── wholeFilePsdFinish.m
├── findCandidates.m
└── searchFile.m
```

- `findCandidates` 来自 `wbsr.detection.findPsdCandidates`。
- `searchFile` 来自 `wbsr.pipeline.searchPsdCandidatesFile`。
- `searchFile` 负责一次完整文件遍历中的 `init → feed → finish → find`。
- 旧函数名在 `+wbsr` 中保留兼容转发。

### 5.3 `+extraction`：Direct DDC

```text
+sigproc/+extraction/
├── directDdcInit.m
├── directDdcFeed.m
├── directDdcFlush.m
└── extractFile.m
```

`extractFile` 来自 `wbsr.extraction.extractPsdCandidatesFile`，继续保证一次读取源文件、多个候选并行提取。

### 5.4 `+recognition`：六种空口模式

```text
+sigproc/+recognition/
├── identify.m
├── estimateChannelParameters.m
├── fsk4800SymbolViews.m
├── fsk2400SymbolView.m
├── fskDiscriminator.m
├── slice4FskBits.m
├── recognizeFsk4800PhaseBank.m
├── +dmr/
├── +dpmr/
├── +nxdn/
├── +p25/
├── +tetra_dmo/
└── +tetra_tmo/
```

- `identify` 来自 `identifyChannelizedSignal`，仍是统一识别与仲裁入口。
- 原 `+tetra` 的 DMO 文件迁入 `+tetra_dmo`。
- 原 `+tetra/+tmo` 文件迁入平级 `+tetra_tmo`。
- DMO/TMO 在同一原子阶段迁移。
- TMO 继续使用 DMO protocol 排除结构性冲突。
- `cfg.recognition.tetra` 和 `cfg.recognition.tetraTmo` 保持不变。

### 5.5 `+decoder`：统一输入、严格路由和后端 adapter

```text
+sigproc/+decoder/
├── decode.m
├── makeInputStream.m
├── emptyInputStream.m
├── emptyResult.m
├── +dsd/
│   ├── decode.m
│   ├── makeInputStream.m
│   ├── writeInputWav.m
│   ├── decodeWavWithFme.m
│   └── inspectDecodedWav.m
└── +tetraKit/
    ├── decode.m
    ├── makeInputStream.m
    ├── writeInputFile.m
    ├── inspectProtocolLog.m
    ├── convertRawAudio.m
    └── startRecorder.sh
```

后端按契约对称，不按文件数量对称：

- 公共 `makeInputStream` 根据 `identification.status/standard` 选择 adapter。
- 已确认 `TETRA_TMO` 进入 tetra-kit stream 构造。
- 其他结果交给 DSD stream 构造，由其决定 ready/unsupported。
- `backendHint` 是 stream 构造后的字段。
- 公共 `decode` 根据 `ready + backendHint + standard` 严格路由，不回退。
- 统一结果只使用 `decoder.emptyResult`。
- hard-bit writer 只保留一个实现。
- tetra-kit 的 protocol log 检查和 raw PCM 转换是两个不同职责。
- `decodeWavWithFme.m` 和 `startRecorder.sh` 均必须迁移。

### 5.6 `+capture`：CH9364 采集

```text
+sigproc/+capture/
├── defaultConfig.m
├── makeHeader.m
├── probe.m
└── runSequence.m
```

由现有 capture 函数迁移，不改变硬件命令、有限采集、`.part` 改名和 capture report 语义。

这里的 `sigproc.capture.runSequence` 只负责连续采集，不负责识别、解码、汇总或清理，因此它仍是领域能力，不是用户 workflow。

### 5.7 `+viz`：展示和展示 DTO

```text
+sigproc/+viz/
├── plotRecognition.m
├── plotPsdDdc.m
├── emptyPackageSpectrum.m
├── makePackageSpectrum.m
├── plotPackageSpectrum.m
├── plotSequenceSummary.m
├── exportPackageSpectrumImages.m
└── showSequenceSummary.m
```

现有可视化函数按职责更名迁移。原 pipeline 中的 package-spectrum 空模板和构造函数迁入 `sigproc.viz`，使 viz 不依赖 workflow。

`showSequenceSummary` 第一轮整体迁移 Desktop Figure、Linux/Zenity、HTML/system 和无图形会话逻辑，不同时重写。

### 5.8 `defaultConfig`

迁移为 `sigproc.defaultConfig`，字段和默认值不变。

---

## 六、两个公共用户任务 `+workflows`

### 6.1 `workflows.decodeFile`

#### 对应用例

```text
examples/preview_psd_ddc.m
```

虽然 example 名称保留历史上的 PSD/DDC 表述，但其实际行为已包含识别和外部解码，因此新的任务入口命名为 `decodeFile`。

#### 建议接口

```matlab
[fileResult, fileReport] = workflows.decodeFile(sourcePath, cfg)
```

`fileResult` 保存调用方最常用的稳定摘要，例如：

- `status`；
- `sourcePath`；
- `candidateCount`；
- `confirmedCandidateCount`；
- `decoderStartedCount`；
- `decodedAudioCount`；
- `decoderFailedCount`；
- `decoderSkippedCount`；
- `decoderRunDirectory`；
- `elapsedSec`。

`fileReport` 保存完整诊断数据：

- capture metadata；
- frequency search；
- channelized signals；
- identifications；
- decoder streams；
- decoder results/report；
- 各阶段耗时。

#### 调用关系

```text
workflows.decodeFile
├── workflows.internal.analyzeFile
│   ├── sigproc.spectrum.searchFile
│   ├── sigproc.extraction.extractFile
│   ├── sigproc.recognition.identify
│   └── sigproc.decoder.makeInputStream
├── sigproc.decoder.decode
└── 根据 cfg.display 调用 sigproc.viz
```

`decodeFile` 不保存批次 packageIndex，也不管理 sequence cleanup。它是处理一个已有文件的稳定任务。

### 6.2 `workflows.captureDecodeSequence`

#### 对应用例

```text
examples/capture_decode_ch9364_sequence.m
```

#### 接口

保持当前主任务形态：

```matlab
[completedCaptures, packageResults, runReport] = ...
    workflows.captureDecodeSequence(captureConfig, requestedPackageCount, cfg)
```

#### 主进程职责

```text
workflows.captureDecodeSequence
├── 创建批次目录
├── parfeval 启动 workflows.internal.decodeCompletedFiles
├── 主进程调用 sigproc.capture.runSequence
├── 等待 worker
├── workflows.internal.finalizeSequence
├── workflows.internal.cleanupIntermediates
└── sigproc.viz.showSequenceSummary
```

#### worker 职责

```text
workflows.internal.decodeCompletedFiles
└── FIFO 等待每个完整 .dat
    └── workflows.internal.decodePackage
        ├── workflows.decodeFile（worker cfg 禁止 Figure）
        ├── sigproc.viz.makePackageSpectrum
        ├── 构造 package result
        └── 保存逐包 MAT report
```

worker 复用公共 `decodeFile`，避免维护第二套搜索、提取、识别和后端路由流程。

### 6.3 `workflows.internal`

#### `analyzeFile`

完成：

```text
search → extract → identify → makeInputStream
```

它服务于 `decodeFile` 和旧识别兼容入口，但当前不是公共用户任务。

#### `previewPsdDdc`

保留旧单候选两遍式 PSD/DDC 诊断行为，仅供兼容 API 和相关测试使用；README 和主 example 不把它作为新的公共入口。

#### `decodePackage`

把 `decodeFile` 的结果包装为 sequence package result，增加：

- packageIndex；
- package spectrum；
- package report path；
- 批次需要的状态摘要。

#### `decodeCompletedFiles`

作为 `parfeval` worker 根入口，负责 FIFO、完成文件等待和逐包错误隔离。

#### `emptyPackageResult`、`finalizeSequence`、`cleanupIntermediates`

分别负责：

- 批次逐包结果模板；
- 最终音频、信号结果、CSV、频谱图和 MAT 汇总；
- 只删除可以从原始 `.dat` 重建的固定中间产物。

---

## 七、两个用例的最终调用关系

### 7.1 处理已有 IQ 文件

```text
examples/preview_psd_ddc.m
└── workflows.decodeFile
    ├── workflows.internal.analyzeFile
    │   ├── sigproc.spectrum.searchFile
    │   ├── sigproc.extraction.extractFile
    │   ├── sigproc.recognition.identify
    │   └── sigproc.decoder.makeInputStream
    ├── sigproc.decoder.decode
    └── sigproc.viz.*
```

### 7.2 CH9364 连续采集与解码

```text
examples/capture_decode_ch9364_sequence.m
└── workflows.captureDecodeSequence
    ├── worker: workflows.internal.decodeCompletedFiles
    │   └── workflows.internal.decodePackage
    │       └── workflows.decodeFile
    ├── sigproc.capture.runSequence
    ├── workflows.internal.finalizeSequence
    ├── workflows.internal.cleanupIntermediates
    └── sigproc.viz.showSequenceSummary
```

只有两个 example 和两个公共 workflow 一一对应。internal 函数不在 README 中作为用户入口展示。

---

## 八、数据流与契约

主数据流保持：

```text
sourcePath
→ sigproc.spectrum.searchFile
→ sigproc.extraction.extractFile
→ sigproc.recognition.identify
→ sigproc.decoder.makeInputStream
→ sigproc.decoder.decode
→ fileResult / fileReport
```

批次增加：

```text
完整 .dat
→ workflows.decodeFile
→ internal.decodePackage
→ internal.finalizeSequence
→ 最终语音、CSV、PNG、MAT
```

必须保持：

- source sample 使用零基右开区间；
- stream、identification、decoder result 和现有报告字段兼容；
- `TETRA_DMO` 只识别，不启动外部后端；
- `TETRA_TMO` 只进入 tetra-kit；
- DMR、P25 Phase 1、dPMR、NXDN96 只进入 DSD-FME；
- 未确认、歧义和不支持结果不启动进程；
- 外部解码失败不跨后端回退；
- sequence 保持 FIFO、逐包错误隔离和 cleanup 白名单；
- 兼容期保留现有 `wbsr:*` error/warning identifier。

---

## 九、现有文件迁移映射

### 9.1 pipeline 到两个公共 workflow 与 internal

| 当前文件 | 目标 | 性质 |
|---|---|---|
| `searchPsdCandidatesFile.m` | `+sigproc/+spectrum/searchFile.m` | 领域能力 |
| `previewPsdRecognitionFile.m` | `+workflows/+internal/analyzeFile.m` | 内部分析步骤 |
| `previewPsdDdcFile.m` | `+workflows/+internal/previewPsdDdc.m` | 兼容诊断步骤 |
| `decodeCaptureFile.m` | `+workflows/+internal/decodePackage.m` | 批次单包包装 |
| 新公共入口 | `+workflows/decodeFile.m` | 已有文件任务 |
| `decodeCaptureSequence.m` | `+workflows/+internal/decodeCompletedFiles.m` | worker |
| `runCaptureDecodeSequence.m` | `+workflows/captureDecodeSequence.m` | 采集批次任务 |
| `emptyCaptureDecodeResult.m` | `+workflows/+internal/emptyPackageResult.m` | 结果模板 |
| `finalizeCaptureDecodeSequence.m` | `+workflows/+internal/finalizeSequence.m` | 汇总 |
| `cleanupCaptureDecodeIntermediates.m` | `+workflows/+internal/cleanupIntermediates.m` | 清理 |
| `makeCapturePackageSpectrum.m` | `+sigproc/+viz/makePackageSpectrum.m` | 展示 DTO 构造 |
| `emptyCapturePackageSpectrum.m` | `+sigproc/+viz/emptyPackageSpectrum.m` | 展示 DTO 模板 |

### 9.2 其他迁移

| 当前文件或目录 | 目标 |
|---|---|
| `+wbsr/defaultConfig.m` | `+sigproc/defaultConfig.m` |
| `+wbsr/+io/*.m` | `+sigproc/+io/*.m` |
| `+wbsr/+spectrum/*.m` | `+sigproc/+spectrum/*.m` |
| `+wbsr/+detection/findPsdCandidates.m` | `+sigproc/+spectrum/findCandidates.m` |
| `+wbsr/+extraction/*.m` | `+sigproc/+extraction/*.m` |
| 非 TETRA recognition | `+sigproc/+recognition/` 对应位置 |
| `+wbsr/+recognition/+tetra/*.m` | `+sigproc/+recognition/+tetra_dmo/*.m` |
| `+wbsr/+recognition/+tetra/+tmo/*.m` | `+sigproc/+recognition/+tetra_tmo/*.m` |
| `+wbsr/+decoder/*.m` | `+sigproc/+decoder/` 对应位置 |
| `+wbsr/+dsd/*.m` | `+sigproc/+decoder/+dsd/*.m` |
| `+wbsr/+tetraKit/decode.m` | `+sigproc/+decoder/+tetraKit/decode.m` |
| `+wbsr/+tetraKit/startRecorder.sh` | `+sigproc/+decoder/+tetraKit/startRecorder.sh` |
| `+wbsr/+capture/*.m` | `+sigproc/+capture/` 对应位置 |
| `+wbsr/+viz/*.m` | `+sigproc/+viz/` 对应位置 |

### 9.3 旧 API 兼容映射

| 旧 API | 兼容期转发目标 |
|---|---|
| `wbsr.pipeline.previewPsdRecognitionFile` | `workflows.internal.analyzeFile`，并适配原五输出 |
| `wbsr.pipeline.previewPsdDdcFile` | `workflows.internal.previewPsdDdc` |
| `wbsr.pipeline.decodeCaptureFile` | `workflows.internal.decodePackage` |
| `wbsr.pipeline.decodeCaptureSequence` | `workflows.internal.decodeCompletedFiles` |
| `wbsr.pipeline.runCaptureDecodeSequence` | `workflows.captureDecodeSequence` |
| 其他 `wbsr.*` 领域 API | 对应 `sigproc.*` 新实现 |

兼容垫片保留原显式签名、默认参数和输出数量，不复制实现。

---

## 十、分阶段实施顺序

详细门禁和命令见配套实现文档。设计层面的固定顺序为：

### 阶段 0：基线与契约冻结

- 运行当前回归和显式集成测试；
- 记录 passed/skipped；
- 固定输出结构、reason、identifier、外部命令和产物树；
- 建立新旧 API 差分框架。

### 阶段 1：稳定 decoder adapter seam

- 在旧命名空间先提取 tetra-kit stream 构造；
- 保持构造前按 identification、构造后按 backendHint 的边界；
- 不移动大目录。

### 阶段 2：迁移叶子能力

顺序：

```text
defaultConfig/io
→ spectrum
→ extraction
→ 非 TETRA recognition
→ capture
```

每完成一个子包，新实现验证通过后才把旧实现改为垫片。

### 阶段 3：原子迁移 TETRA DMO/TMO

同时平级化 DMO/TMO，保留现有跨模式冲突判定，不改算法和独立 Golden Reference。

### 阶段 4：迁移 decoder 与后端

依次迁移统一 decoder、DSD adapter、tetra-kit adapter 和 launcher，保持所有外部契约。

### 阶段 5：迁移展示 DTO 与 viz

先迁 package-spectrum DTO，再迁消费者；`showSequenceSummary` 整体迁移。

### 阶段 6：围绕两个用户任务迁移 workflow

固定顺序：

```text
internal.analyzeFile
→ public decodeFile
→ internal.previewPsdDdc
→ internal.decodePackage
→ internal.decodeCompletedFiles
→ internal.emptyPackageResult/finalizeSequence/cleanupIntermediates
→ public captureDecodeSequence
```

首先使 `examples/preview_psd_ddc.m` 可只调用 `workflows.decodeFile`，随后使采集 example 只调用 `workflows.captureDecodeSequence`。

### 阶段 7：切换 examples、测试和文档

- 两个 example 分别切换到两个公共入口；
- README 只展示两个公共 workflow；
- 测试主体调用新 API，并保留旧入口 compatibility tests；
- `+wbsr` 和 `+tests` 继续保留。

### 后续破坏性版本

至少一个兼容发布周期后，另行决定删除 `+wbsr`、identifier 改名和测试 package 重命名。

---

## 十一、最终验收标准

### 11.1 用户任务

- `examples/preview_psd_ddc.m` 的跨领域处理只通过 `workflows.decodeFile` 启动。
- `examples/capture_decode_ch9364_sequence.m` 只通过 `workflows.captureDecodeSequence` 启动完整任务。
- README 不把 internal 函数作为用户入口。
- 不存在第三个没有真实用户场景的公共 workflow。

### 11.2 结构

- 新实现位于 `+sigproc`、两个公共 workflow 和 `+workflows/+internal`。
- `sigproc` 不引用 workflow、测试、examples 或旧实现。
- TETRA DMO/TMO 在主识别 package 中平级。
- `tetra_tmo/` 与 `legacy/` 不变。
- tetra-kit adapter 与 `startRecorder.sh` 同目录。
- `+wbsr` 只保留兼容垫片；`+tests` 仍是测试入口。

### 11.3 行为

- 配置、结果字段、类型、单位、sample 范围和候选排序不变。
- PSD、DDC、六模式识别结果与基线一致。
- DSD-FME/tetra-kit 输入、命令和输出与基线一致。
- sequence FIFO、worker、逐包隔离、报告、展示和 cleanup 与基线一致。
- 原本 passed 的能力不退化为 skipped。
- 新旧 API 差分和完整回归通过。

### 11.4 兼容

- 旧公开入口仍可运行。
- `tests.runAll()` 仍可运行。
- 既有 `wbsr:*` identifier 保持。
- 旧 package 删除不混入本轮重构。

---

## 十二、风险与回滚

### 12.1 公共 `decodeFile` 与批次单包契约不一致

sequence 不应复制文件处理链。`internal.decodePackage` 必须复用 `workflows.decodeFile`，只增加 packageIndex、package spectrum 和逐包报告。

### 12.2 example 输出漂移

单文件 example 当前打印大量协议细节。切换入口时必须确保 `fileReport` 仍包含其展示所需的 identifications、streams、decoder results 和耗时，不以简化 API 为由丢失诊断数据。

### 12.3 worker 路径和 package 缓存

`internal.decodeCompletedFiles` 在独立 worker 中运行，必须通过完整 sequence 测试确认新 package 可解析。

### 12.4 后端资源遗漏

必须迁移 `decodeWavWithFme.m` 和 `startRecorder.sh`。代码和相对资源作为同一回滚单元。

### 12.5 回滚策略

- 每阶段独立提交；
- 优先增加新实现和测试，再切旧垫片；
- 失败只回滚当前阶段；
- 不覆盖用户已有未提交改动；
- DMO/TMO、tetra-kit code/launcher、viz DTO/消费者分别作为原子回滚单元。
