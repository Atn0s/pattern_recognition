# 宽带信号快速识别与解码 MATLAB 原型

本项目用于从宽带 IQ 文件中发现候选信号，完成信道化、制式确认和语音解码，支持：

- DMR
- P25 Phase 1
- dPMR
- NXDN96
- TETRA DMO
- TETRA TMO

处理流程：

```text
BVSP / CH9364 DAT / RAWIQ
  -> Welch PSD 候选搜索
  -> Direct DDC 信道化及带宽估计
  -> 六种空口模式协议验证
  -> DSD-FME（4FSK）或 tetra-kit（TETRA TMO）语音解码
```

> 早期 STFT、CFAR、Region、Tracker 和 NoiseModel 实验链路已停用，不再作为项目入口。

## 快速开始

```matlab
cd('/home/lzkj/lzkj_workspace/pattern_recognition');
startup;
run('examples/preview_psd_ddc.m');
```

示例输入由 `examples/preview_psd_ddc.m` 中的 `sourcePath` 指定。默认使用已纳入 Git 的六模式合成验收文件：

```text
audio_signals/fixtures/multimode/synthesized_6mode_2.5MHz.rawiq
```

分析其他样本时修改 `sourcePath`；不要读取仍在写入的采集文件。

## 公共入口

离线文件识别与解码：

```matlab
cfg = sigproc.defaultConfig();
[fileResult, fileReport] = workflows.decodeFile(sourcePath, cfg);
```

CH9364 连续采集与解码：

```matlab
captureConfig = sigproc.capture.defaultConfig();
cfg = sigproc.defaultConfig();
[completedCaptures, packageResults, runReport] = ...
    workflows.captureDecodeSequence(captureConfig, requestedPackageCount, cfg);
```

`workflows.internal.*` 仅供内部复用，领域能力位于 `sigproc.*`。识别只有在协议证据通过时才返回 `confirmed`；无匹配返回 `unknown`，多个匹配返回 `ambiguous`。

## 输入格式

| 输入 | 数据格式 | 元数据来源 |
|---|---|---|
| `.bvsp` | 112 字节头 + CI16 小端交织 IQ | 文件头 |
| CH9364 二进制 `.dat` | 112 字节头 + 低 12 bit 有效 IQ | 文件头 |
| CH9364 文本 `.dat` | 有符号十进制 I/Q | 文件名 |
| `.rawiq` | 无头 CI16 小端交织 IQ | 同名 `.rawiq.json` |

BVSP/RAWIQ 按 32768 归一化，CH9364 输入按 2048 归一化，下游统一使用 `complex single` IQ。

## 解码后端与依赖

### MATLAB 环境

- MATLAB
- [Signal Processing Toolbox](https://www.mathworks.com/products/signal.html)：Welch PSD、峰值搜索、滤波、重采样和占用带宽
- [DSP System Toolbox](https://www.mathworks.com/products/dsp-system.html)：`dsp.DigitalDownConverter`
- [Communications Toolbox](https://www.mathworks.com/products/communications.html)：BCH、卷积码/Viterbi、符号同步和 RRC
- [Parallel Computing Toolbox](https://www.mathworks.com/products/parallel-computing.html)：仅 CH9364 采集/解码 workflow 的独立进程 worker 需要；单文件 `workflows.decodeFile` 不需要

### 外部语音后端

| 后端 | 上游仓库 | 本项目用途 | 默认位置 |
|---|---|---|---|
| DSD-FME | [GitHub：lwvmobile/dsd-fme](https://github.com/lwvmobile/dsd-fme) | DMR、P25 Phase 1、dPMR、NXDN96 的 48 kHz 鉴频 WAV 解码 | `/usr/local/bin/dsd-fme` |
| tetra-kit | [GitLab：larryth/tetra-kit](https://gitlab.com/larryth/tetra-kit) | TETRA TMO hard bits 经 `decoder/recorder` 输出 8 kHz WAV | `tetra_tmo/external/tetra-kit/` |


后端严格按制式路由：四种 4FSK 制式只进入 DSD-FME，TETRA TMO 只进入 tetra-kit；TETRA DMO 当前仅输出 SCH/S 参数。外部后端缺失或失败时不会跨制式回退。详细适配和版本边界见 [MATLAB 工具箱审计](docs/architecture/MATLAB工具箱使用与替代审计.md)与 [DSD-FME 音频输出机制](docs/research/DSD-FME音频输出机制.md)。

## 离线信号输入

项目支持的六种制式离线 I/Q 输入统一归档于 [`audio_signals/`](audio_signals/)，目录中包含来源清单、格式元数据和 SHA-256 校验值。`canonical/` 保存单制式原始或基准输入，`fixtures/` 保存可重复使用的多制式合成验收输入；解码语音、候选切片和运行目录等中间产物不进入该归档。

## 测试

运行日常回归：

```matlab
startup;
results = tests.runAll();
```

运行约 62 MiB 的六模式合成验收：

```matlab
result = tests.runSixModeCompositeRecognitionSmoke();
```

修改 MATLAB 文件后建议执行：

```matlab
checkcode('修改的文件.m', '-id')
```

## 文档

- [文档索引](docs/README.md)
- [项目总结](docs/总结文档.md)
- [整体架构设计](docs/architecture/整体架构设计.md)
- [快速识别链路](docs/implementation/快速识别链路完整说明.md)
- [连续采集与解码](docs/implementation/连续采集与解码联动.md)

完整的协议、工具箱、开发规范、研究和历史记录入口见[文档索引](docs/README.md)。

## 当前边界

本项目是离线识别原型，不是完整协议栈或实时接收机。当前尚未完成持续 TETRA recorder 会话、跨 Chunk 通话归并、镜像及非线性产物去重，以及低信噪比、时钟偏差、衰落和同频叠加的统一标定。详见[项目总结](docs/总结文档.md)。
