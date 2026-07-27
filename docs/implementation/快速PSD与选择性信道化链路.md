# 快速 PSD 与选择性信道化链路

> 更新时间：2026-07-27
> 当前状态：60 dB 单候选测试链路已自动接入 DSD-Neo

## 当前流程

```text
第一遍：BVSP/CH9364 -> 整段 Welch 平均 PSD -> 候选频带列表
第二遍：BVSP/CH9364 -> 所有过门限候选 -> 各自 Direct DDC -> 完整窄带 IQ
识别：每个窄带 IQ -> 调制家族 -> 同步字/帧周期 -> 制式和信道参数
适配：每个已确认 4FSK -> 48 kHz int16；TETRA -> 72 kS/s complex IQ
解码：兼容的 int16 流 -> 输入 WAV -> DSD-Neo -> 语音 WAV 和日志
```

这条链路不调用 CFAR、Region 或 Tracker。`examples/preview_bvsp.m` 仍然打开原来的
精密时频链路；新入口是：

```matlab
run('examples/preview_psd_ddc.m');
```

底层仍支持处理全部过门限候选。当前测试入口把
`minimumPowerAboveFloorDb` 临时覆盖为 60 dB，只让 `3.bvsp` 的最强主峰进入后续
链路；默认配置中的 20 dB 搜索门限和多候选实现没有删除。

## CH9364 输入

快速链路现在可以直接读取采集软件自动生成的二进制
`ch9364Capture.dat`，不需要先转换为 BVSP：

```matlab
sourcePath = '/home/lzkj/lzkj_workspace/capture/ch9364Capture.dat';
cfg = wbsr.defaultConfig();
[frequencySearch, channelizedSignals, identifications, dsdStreams, report] = ...
    wbsr.pipeline.previewPsdRecognitionFile(sourcePath, cfg);
```

CH9364 payload 的每个 16-bit 容器只有低 12 bit 有效。Reader 在 I/O 边界
完成符号扩展并除以 2048；普通 BVSP CI16 仍除以 32768。两种输入都形成相同
满量程的 `complex single IQ`，后续 PSD、DDC、识别和 DSD 适配不增加分支。

采集 GUI 通过“保存数据”生成的时间戳 `.dat` 是十进制文本，不是这里支持的
二进制文件。当前输入只按已验证的 AD9364 单通道 `I,Q` 排列解释；引擎文件头
没有提供足以可靠区分 AD9361 双通道的数据，因此不能把 AD9361 文件交给该入口。

## 当前输出

- `frequencySearch`：频率轴、整段平均 PSD、搜索底、门限和候选列表；
- `channelizedSignals`：全部候选的完整时长 complex single 窄带 IQ；
- `identifications`：每个候选的确认状态、制式、载频、带宽和符号率；
- `identifications(k).probeResults`：第 k 个候选的五种制式证据；
- `dsdStreams`：每个已确认候选对应的 DSD 内存流；
- `neoResults`：每个候选的 DSD-Neo 状态及输入、语音和日志路径；
- `neoReport.runDirectory`：本次自动解码的独立输出目录；
- 三个弹窗：全部宽带候选、一个详细窄带预览、候选×制式证据矩阵。

## 快速识别策略

1. 最多取 1.5 s 窄带 IQ；长文件用 10 ms 功率块选择能量最集中的连续片段。
2. 用差分相位四阶矩和分位数先区分 4FSK 与 pi/4-DQPSK；证据模糊时不排除任何制式。
3. DMR/P25 共用一次 48 kHz 鉴频前端，dPMR 和 NXDN 只使用各自带宽的因果 FIR。
4. 4FSK 探针只计算同步字归一化相关，不恢复 PDU；随后检查命中间隔是否符合帧周期。
5. TETRA 只恢复差分硬判决 bit，检查 38 bit DMO 同步训练序列及 510 bit 周期。

`confidence` 是便于排序的证据分数，不是“识别正确概率”。4FSK 使用四项相对门槛：

```text
同步命中数、最大相关分数、周期命中对数、周期命中比例
```

四项全部达到 1 倍门槛才是 `confirmed`。未确认分数使用门槛完成度；确认分数再使用
最高截断到 2 倍门槛的余量，并在调制家族一致时小幅加分。TETRA 使用同样结构，只把
四项换成定时误差、训练序列命中数、周期命中对数和训练序列相关分数。

## `3.bvsp` 实测

```text
输入：61.44 MS/s，1 s，中心频率 430.999 MHz
Welch：NFFT 8192，50% 重叠，14999 Frame
测试入口门限：60 dB
60 dB 门限以上候选：1
窄带细节弹窗：功率排名 #1，432.234240 MHz
PSD 扫描：约 2.11 s
单候选 DDC：约 8.15 s
单候选识别：约 0.24 s
#1 432.234240 MHz -> DMR confirmed，分数 0.922，DSD PCM ready
DSD-Neo 自动适配：约 0.93 s，语音 WAV ready
检测到 DSD 输入：约 13.95 s
```

60 dB 只是当前文件的链路联调参数，不是通用检测门限。原来 20 dB 门限下还会发现
429.763712 MHz 镜像和 427.293634 MHz 候选；镜像去重和弱信号门限将在基本链路
接通后单独处理。

测试入口在上述流程结束后自动调用仓库根目录的 `dsd-neo.AppImage`。每次运行建立：

```text
artifacts/dsd/run_<时间>/
├── input/     DSD-Neo 的 48 kHz 单声道鉴频 WAV
├── decoded/   DSD-Neo 输出的解码语音 WAV
└── logs/      每个候选的控制台日志
```

当前使用阻塞 WAV 模式，多个候选按顺序启动独立 DSD-Neo 调用。外部解码没有进入
`previewPsdRecognitionFile`，因此检测、识别和 DSD 进程适配仍保持独立。

最新真实回归目录是 `artifacts/dsd/run_20260727_172216_183/`。输入为 48 kHz
单声道 16-bit WAV，输出为 8 kHz 双声道 16-bit 语音 WAV；日志确认 DMR、
Color Code 04、TGT/SRC 1、Group Call，Header error 为 0。

旧工程已有的五份基带样本也分别得到唯一确认结果：DMR、P25 Phase 1 C4FM、dPMR、
NXDN96 和 TETRA DMO。该结果只确认物理层制式，不表示已经得到有效 PDU。

## 下一步

先确认自动生成的 DSD-Neo 日志和语音。确认后再决定是否换成 stdin 增量传输；
恢复低门限和全部候选前，仍需处理镜像去重。
