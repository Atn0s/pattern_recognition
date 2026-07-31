# WBSR MATLAB prototype

本仓库实现宽带 IQ 文件中的候选发现、信道化、五制式快速确认和 DSD-FME
语音解码。当前正式链路为：

```text
BVSP / CH9364 DAT / RAWIQ
  -> 第一遍：整段 Welch 平均 PSD
  -> 频率候选
  -> 第二遍：全部候选 Direct DDC
  -> 载频、频偏和 99% 占用带宽估计
  -> DMR / P25 Phase 1 / dPMR / NXDN96 / TETRA DMO 协议验证
  -> 四种 4FSK 制式生成鉴频 WAV 并调用 DSD-FME
```

早期的粗 STFT、CFAR、Region、Tracker 和 NoiseModel 实验链路已经退出项目，
不再作为可运行入口或后续实现基础。

## 快速运行

```matlab
cd('/home/lzkj/lzkj_workspace/pattern_recognition');
startup;
run('examples/preview_psd_ddc.m');
```

示例默认读取采集程序生成的文件：

```text
/home/lzkj/lzkj_workspace/capture/ch9364Capture.dat
```

需要分析其他文件时，修改
[`examples/preview_psd_ddc.m`](examples/preview_psd_ddc.m) 中的 `sourcePath`。
不要在采集程序仍在写文件时启动分析。

只调用库而不启动外部解码器：

```matlab
cfg = wbsr.defaultConfig();
cfg.display.showFigure = false;

[frequencySearch, channelizedSignals, identifications, dsdStreams, report] = ...
    wbsr.pipeline.previewPsdRecognitionFile(sourcePath, cfg);
```

随后可显式调用：

```matlab
[decoderResults, decoderReport] = wbsr.dsd.decode( ...
    dsdStreams, cfg.dsd, cfg.dsdFme);
```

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
- `dsdStreams(k)`：确认后的 48 kHz 单声道 `int16` 鉴频流；
- `decoderResults(k)`：DSD-FME 输入、语音、日志和执行状态；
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

TETRA DMO 当前只确认制式并输出 SCH/S 参数，不生成 DSD 输入。

## 测试

```matlab
startup;
results = tests.runAll();
```

当前包含 14 项回归，覆盖输入、PSD、Direct DDC、五制式协议确认、边界决策、
多候选处理和 DSD-FME 适配器。修改 MATLAB 文件后还应运行：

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

这是离线快速识别原型，不是完整协议栈或实时接收机。当前不解析完整业务 PDU，
不输出 TETRA 语音，不对共轭镜像和非线性产物做前置去重，也没有统一完成低信噪比、
时钟偏差、衰落和同频叠加标定。详细边界见
[项目总结](docs/项目总结.md)。
