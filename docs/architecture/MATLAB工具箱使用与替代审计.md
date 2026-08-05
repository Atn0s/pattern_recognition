# MATLAB 工具箱使用与替代审计

> 更新时间：2026-07-30
>
> 范围：清理后的正式 PSD/DDC/六种空口模式识别链路

## 1. 当前结论

对
[`previewPsdRecognitionFile.m`](../../+wbsr/+pipeline/previewPsdRecognitionFile.m)
运行 `matlab.codetools.requiredFilesAndProducts` 后，正式识别链路依赖：

| 产品 | 当前用途 |
|---|---|
| MATLAB | 文件、数组、结构、JSON、图形和外部进程 |
| Signal Processing Toolbox | Welch PSD、窗函数、峰值、滤波、重采样和占用带宽 |
| DSP System Toolbox | `dsp.DigitalDownConverter` |
| Communications Toolbox | BCH、卷积码/Viterbi、符号同步和 RRC |

外部语音解码使用 DSD-FME，不属于 MATLAB 工具箱。

清理前使用过的 Phased Array System Toolbox、Image Processing Toolbox 和
Sensor Fusion and Tracking Toolbox 已随 CFAR、Region 和 Tracker 实验链路退出，
不再是项目依赖。

## 2. Signal Processing Toolbox

| 能力 | 当前调用 | 代码位置 |
|---|---|---|
| 周期 Hann 窗 | `hann(..., 'periodic')` | 整段 PSD、窄带参数和显示 |
| Welch 分段 PSD | `spectrogram(..., 'psd')` | `wbsr.spectrum`、参数估计 |
| 频率候选 | `findpeaks` | `findPsdCandidates`、同步搜索 |
| 99% 占用带宽 | `obw` | `estimateChannelParameters` |
| 重采样 | `resample` | 4FSK 鉴频、TETRA |
| FIR | `fir1` | 4FSK 鉴频低通 |
| RRC | `rcosdesign` | TETRA 匹配滤波 |

### 2.1 Welch PSD

项目没有手写 FFT 归一化。`wholeFilePsdFeed` 使用官方
`spectrogram(..., 'twosided', 'psd')`，随后立即沿 frame 维累加线性功率。
项目适配层只负责：

- Chunk 边界；
- 跨 Chunk 保留样点；
- `fftshift` 后的频率顺序；
- RF 中心频率平移；
- 源样点连续性和 EOF 尾部统计。

### 2.2 占用带宽

窄带 Welch PSD 先估计局部底噪并得到净信号功率，再把搜索范围内的功率密度和
频率轴交给 `obw(..., 99)`。该值描述当前波形 99% 功率范围，不替代制式标称
信道带宽。

## 3. DSP System Toolbox

Direct DDC 使用 `dsp.DigitalDownConverter`，由官方对象完成：

- 连续 NCO；
- CIC 和补偿滤波；
- 末级 FIR；
- 整数降采样；
- 跨调用滤波和相位状态。

项目代码只负责固定输入块、跨 Chunk 缓存、源样点范围、候选元数据和 flush。
当前 0.1 dB 通带纹波、80 dB 阻带衰减和 40 kHz 双边通带是原型基线。

在没有邻道、性能或部署证据之前，不应把该对象替换成手写 DDC。

## 4. Communications Toolbox

| 制式/模块 | 官方能力 |
|---|---|
| P25 Phase 1 | `bchdec`、`gf` |
| dPMR 定时 | `comm.SymbolSynchronizer` |
| NXDN96 | `poly2trellis`、`vitdec`、`convenc` |
| TETRA DMO | `poly2trellis`、`vitdec`、`convenc`、`rcosdesign` |
| TETRA TMO | `comm.SymbolSynchronizer`、`poly2trellis`、`vitdec`、`convenc`、`rcosdesign` |
| 自动测试 | `bchenc`、卷积编码和 RRC 合成 |

协议位序、交织、打孔、CRC、字段范围和决策门限属于项目协议适配层；BCH 和
Viterbi 数学实现继续以工具箱为参考。

## 5. 当前自研部分

以下内容没有直接可替代的单个 MathWorks 高层接口，或需要精确匹配协议位序：

- 六种空口模式同步模板和空口位序；
- dPMR shortened Hamming、加扰、交织和 CRC；
- DMR Slot Type 的项目门限；
- NXDN LICH、功能信道映射、CRC 和打孔布局；
- TETRA DSB 固定字段、SCH/S 解扰、交织和块码；
- TETRA TMO训练序列映射、BSCH位序、CRC residual和DMO布局冲突排除；
- `confirmed / unknown / ambiguous` 决策；
- DSD-FME 命令和产物契约。

这些实现均由独立回归覆盖。协议常量和接收机工程门限必须分开记录。

## 6. 已删除能力

下列模块已经不再使用，也不应重新出现在默认配置或依赖清单中：

```text
粗 STFT 时频概览
NoiseModel
一维 CA-CFAR
逐帧 Region
CandidateTracker
Tracker 时间线可视化
```

对应的 Phased Array、Image Processing 和 Tracking 工具箱依赖已经消失。
若未来出现明确的短突发或时频跟踪需求，应作为新阶段重新设计和验收，而不是恢复
旧实验代码。

## 7. Parallel Computing Toolbox

正式链路当前保持串行确定性基线，没有依赖 Parallel Computing Toolbox。

可独立并行的潜在位置：

- 多文件批处理；
- 多候选协议验证；
- 参数网格和低信噪比蒙特卡洛测试。

不应直接拆分：

- 同一个源文件的有序 Chunk 读取；
- 单个 DDC 的 NCO 和滤波状态；
- 单个符号同步器的连续状态；
- 同一次 DSD-FME 运行目录写入。

只有串行结果固定、性能瓶颈测量完成并且并行不会改变输出顺序时，才应增加并行路径。

## 8. 提交前检查

修改正式 MATLAB 链路后至少运行：

```matlab
startup;
results = tests.runAll();
```

并对修改文件运行：

```matlab
checkcode('path/to/file.m', '-id')
```

若新增工具箱调用，还应重新运行 `matlab.codetools.requiredFilesAndProducts` 并更新
本文档。
