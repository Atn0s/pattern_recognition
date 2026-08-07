# 宽带信号快速识别与解码 MATLAB 原型

本仓库实现宽带 IQ 文件中的候选发现、信道化、六种空口模式快速确认和统一
语音解码。当前正式链路为：

```text
BVSP / CH9364 DAT / RAWIQ
  -> 第一遍：整段 Welch 平均 PSD
  -> 频率候选
  -> 第二遍：全部候选 Direct DDC
  -> 载频、频偏和 99% 占用带宽估计
  -> DMR / P25 Phase 1 / dPMR / NXDN96 / TETRA DMO / TETRA TMO 协议验证
  -> 四种 4FSK 生成鉴频 PCM 并调用 DSD-FME
  -> TETRA TMO 生成 hard bits 并调用 tetra-kit
```

早期的粗 STFT、CFAR、Region、Tracker 和 NoiseModel 实验链路已经退出项目，
不再作为可运行入口或后续实现基础。

## 快速运行

```matlab
cd('/home/lzkj/lzkj_workspace/pattern_recognition');
startup;
run('examples/preview_psd_ddc.m');
```

示例默认读取项目忽略目录中的六路合成验收文件：

```text
tetra_tmo/artifacts/synthesized_6mode_2.5MHz.rawiq
```

该文件保留原 DMR、P25、dPMR、NXDN96 和 TETRA DMO，并在 `-200 kHz`
加入真实 TETRA TMO 下行。可用以下命令从本机五路 Golden Fixture 和公开 TMO
WAV 重新生成：

```matlab
outputPath = fullfile(pwd, 'tetra_tmo', 'artifacts', 'synthesized_6mode_2.5MHz.rawiq');
tests.synthesizeSixModeCompositeFixture( ...
    '/home/lzkj/lzkj_workspace/matlab_docs/signal_data/synthesized_5sync_2.5MHz.rawiq', ...
    fullfile(pwd, 'tetra_tmo', 'data', '12-04-29_423375kHz.wav'), outputPath);
```

需要分析采集文件或其他样本时，修改
[`examples/preview_psd_ddc.m`](examples/preview_psd_ddc.m) 中的 `sourcePath`。
不要在采集程序仍在写文件时启动分析。

## 公共任务入口

项目只公开两个 workflow，对应两个 example：

```matlab
cfg = sigproc.defaultConfig();
[fileResult, fileReport] = workflows.decodeFile(sourcePath, cfg);
```

该入口完成 PSD 搜索、全部候选 Direct DDC、六模式识别、严格后端路由和语音解码。
完整诊断数据位于 `fileReport.analysis`、`fileReport.decoderResults` 和
`fileReport.decoder`。

CH9364 连续采集与解码使用：

```matlab
captureConfig = sigproc.capture.defaultConfig();
cfg = sigproc.defaultConfig();
[completedCaptures, packageResults, runReport] = ...
    workflows.captureDecodeSequence(captureConfig, requestedPackageCount, cfg);
```

`workflows.internal.*` 是两个公共任务复用的内部步骤，不作为用户入口。
领域能力由 `sigproc.*` 提供；兼容 API 与历史 identifier 已移除。

## 输入格式

| 输入 | 数据格式 | 元数据来源 |
|---|---|---|
| `.bvsp` | 112 字节头 + CI16 小端交织 IQ | 文件头 |
| CH9364 二进制 `.dat` | 112 字节头 + 低 12 bit 有效 IQ | 文件头 |
| CH9364 文本 `.dat` | 有符号十进制 I/Q | `capture.m` 生成的文件名 |
| `.rawiq` | 无头 CI16 小端交织 IQ | 同名 `.rawiq.json` |

BVSP 和 RAWIQ 按 32768 归一化；两种 CH9364 输入按 2048 归一化。下游统一
接收 `complex single` IQ。

## 主要输出

- `frequencySearch`：整段平均 PSD、搜索底、门限和候选列表；
- `channelizedSignals(k)`：第 `k` 个候选的完整窄带复数 IQ；
- `identifications(k)`：载频、带宽、制式、同步和最短协议验证结果；
- `decoderStreams(k)`：4FSK 的鉴频 PCM 或 TMO 的 36 kbit/s hard bits；
- `decoderResults(k)`：匹配后端的输入、语音、日志和执行状态；
- `report`：PSD、DDC、识别和资源统计。

识别结果只在协议证据通过时输出 `confirmed`。没有验证器通过时输出
`unknown`；多个验证器同时通过时输出 `ambiguous`。

## 依赖

正式 MATLAB 链路需要：

- MATLAB；
- Signal Processing Toolbox；
- DSP System Toolbox；
- Communications Toolbox。

语音解码另外需要 DSD-FME，默认路径为：

```text
/usr/local/bin/dsd-fme
```

TMO 使用项目内固定版本的 tetra-kit `decoder/recorder`。严格路由只把
`TETRA_TMO` 送给 tetra-kit；TETRA DMO 只输出 SCH/S 参数，不启动后端。

## 测试

```matlab
startup;
results = tests.runAll();
```

当前日常回归覆盖输入、领域能力、两个公共任务、PSD、Direct DDC、
六模式协议确认、边界决策、严格后端路由以及真实 tetra-kit 语音。另有一项约 62 MiB
的六路合成显式验收：

```matlab
result = tests.runSixModeCompositeRecognitionSmoke();
```

修改 MATLAB 文件后还应运行：

```matlab
checkcode('修改的文件.m', '-id')
```

## 文档

- [项目总结](docs/项目总结.md)
- [整体架构设计](docs/architecture/整体架构设计.md)
- [连续采集与解码联动](docs/implementation/连续采集与解码联动.md)
- [快速识别链路完整说明](docs/implementation/快速识别链路完整说明.md)
- [五制式快速识别分类方案](docs/architecture/五制式快速识别分类方案.md)
- [快速 PSD 与选择性信道化链路验收记录](docs/implementation/快速PSD与选择性信道化链路.md)
- [MATLAB 工具箱使用与替代审计](docs/architecture/MATLAB工具箱使用与替代审计.md)
- [MATLAB 原型代码规范](docs/development/代码规范.md)

## 当前边界

这是离线快速识别原型，不是完整协议栈或实时接收机。当前 TMO 可以离线输出语音，
但尚未实现 hard-bit `init/feed/flush`、持续 recorder 会话和跨 Chunk 通话归并；也
未对共轭镜像和非线性产物做前置去重，未统一完成低信噪比、时钟偏差、衰落和同频
叠加标定。详细边界见
[项目总结](docs/项目总结.md)。
