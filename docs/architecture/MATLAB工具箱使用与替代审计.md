# MATLAB 工具箱使用策略与替代审计

> 审计日期：2026-07-27
>
> 当前环境：MATLAB R2022b（9.13），已安装 Signal Processing Toolbox、
> DSP System Toolbox、Phased Array System Toolbox、Image Processing Toolbox、
> Sensor Fusion and Tracking Toolbox、Parallel Computing Toolbox 等。

## 1. 结论

当前项目处于预研测试阶段，默认策略改为：

```text
先使用 MathWorks 官方函数或 System object
  -> 建立可信结果、参数基线和 Golden Reference
  -> 用薄适配层补充项目字段和坐标
  -> 只有确认存在语义、性能或部署缺口后才自研
```

“未来可能迁移到 C++”不能单独作为手写 MATLAB 已有算法的理由。生产候选仍需满足
增量、有界和绝对源样点可追溯，但这些约束应通过适配层和对照测试验证，不应在算法
尚未确认时阻止使用成熟工具箱。

Parallel Computing Toolbox 不再被禁止。项目保留确定性串行基线，同时允许用并行
和 GPU 加速独立实验、参数扫描与候选任务。

## 2. 本机已确认可用的相关能力

以下函数或对象均已通过当前 R2022b 环境中的 `which` 和 `help` 确认：

| 工具箱 | 可用能力 | 适用位置 |
|---|---|---|
| MATLAB | `fft`、`fftshift`、`movmedian`、`matlab.unittest` | 基础数值、NoiseModel、测试 |
| Signal Processing Toolbox | `hann`、`periodogram`、`stft`、`spectrogram`、`pspectrum`、`pwelch`、`obw`、`pow2db` | 窗函数、PSD、占用带宽、功率单位转换、时频参考和诊断 |
| Signal Processing Toolbox | `designfilt`、`kaiserord`、`lowpass`、`resample` | 滤波器设计、重采样参考 |
| DSP System Toolbox | `dsp.STFT`、`dsp.SpectrumAnalyzer` | 流式 STFT 和交互诊断 |
| DSP System Toolbox | `dsp.DigitalDownConverter`、`dsp.NCO` | DDC 与连续本振参考 |
| DSP System Toolbox | `dsp.FIRDecimator`、`dsp.FIRRateConverter` | 降采样和有理数采样率转换 |
| DSP System Toolbox | `dsp.Channelizer`、`dsp.ChannelSynthesizer` | PFB 分析/合成滤波器组 |
| Phased Array System Toolbox | `phased.CFARDetector`、`phased.CFARDetector2D` | 一维和二维 CFAR 基线 |
| Image Processing Toolbox | `imclose`、`bwconncomp`、`regionprops` | 频率缺口闭合、二值区域合并与属性统计 |
| Computer Vision Toolbox | `assignDetectionsToTracks` | Region 与 Track 的全局一对一分配 |
| Sensor Fusion and Tracking Toolbox | `trackerGNN`、`trackerJPDA` | 候选跟踪对照，是否适用需实测 |
| Parallel Computing Toolbox | `parfor`、`parfeval`、`parpool`、`gpuArray`、`batch` | 参数扫描、独立任务和性能试验 |

System object 或高级跟踪器不一定最终进入生产路径，但在预研阶段应先用它们确认算法
目标和参数范围。

## 3. 当前代码替代审计

### 3.1 Coarse STFT 初始化

周期 Hann 窗已经改用：

```matlab
analysisWindow = single(hann(nfft, 'periodic'));
```

R2022b 的 `hann` 不接受直接指定输出类型的第三个参数，因此先由官方函数生成
double 窗，再显式转为 single。原手写余弦公式已经删除。

### 3.2 Coarse STFT 功率谱

`coarseStftFeed` 已经改为直接调用：

```matlab
[~, ~, ~, powerTwosidedLinear] = spectrogram( ...
    stftInputBufferIq, analysisWindow, overlapSamples, ...
    nfft, sampleRateHz, 'twosided', 'psd');
powerLinear = fftshift(powerTwosidedLinear, 1);
```

这一次调用完成分帧、Hann 加窗、FFT 和 PSD 归一化。项目适配层只负责：

- 跨 Chunk 保留重叠样点和不足一帧的尾部；
- 把 `[0, Fs)` 双边频率顺序变换为 `[-Fs/2, Fs/2)`；
- 补充每列的零基绝对源样点范围和中心时间。

`periodogram` 继续作为第二条官方参考路径。合成测试把相同 Frame 矩阵交给
`periodogram(..., 'twosided', 'psd')`，结果与 `spectrogram` 逐元素一致。

注意事项：

- `periodogram(..., 'centered')` 对偶数 NFFT 使用 `(-Fs/2, Fs/2]` 频率约定；
- 项目使用 `[-Fs/2, Fs/2)`；
- 因此两条官方路径都先请求 `'twosided'`，再沿频率维 `fftshift`；
- Frame 的绝对源样点范围仍由项目适配层补充。

### 3.3 整段 `stft`、`spectrogram` 和流式 `dsp.STFT`

原来的 1 ms Frame 周期来自实时性妥协：

```text
nfft = 8192
sampleRateHz = 61.44e6
hopSamples = 61440
```

这会在相邻 Frame 之间留下 53248 个完全未分析的样点。当前处于离线预研阶段，
该稀疏策略已经取消。新默认值为：

```text
nfft = 8192
overlapSamples = 1638
hopSamples = 6554
frameHopSec = 106.673 us
```

`3.bvsp` 实测中，50%、20% 和 10% 重叠都保留了已知 DMR。对应完整流水线时间约为
19.0、13.5 和 12.9 秒；10% 相比 20% 只减少约 0.6 秒，但周期 Hann 窗交界位置的
最差权重更低，因此当前默认采用 20%。除 EOF 处不足完整分析窗的尾部外，中间样点
不会被跳过。

最终选择 `spectrogram` 作为当前批量 Chunk 的官方主路径，原因是：

- 它直接返回每个分析窗的双边 PSD，正好符合下游 `powerLinear` 数据契约；
- 一次调用可以处理缓存中的多个 Frame；
- `dsp.STFT` 要求每次输入行数不超过 hop length，现有大 Chunk 仍需拆成许多
  hop 调用，当前没有额外收益；
- Chunk 适配层仍保持有界内存，未把整个录制载入内存。

已完成的验证：

- 不规则 Chunk 切分与整段 `spectrogram` 逐元素一致；
- 相同 Frame 的 `spectrogram` 与 `periodogram` 逐元素一致；
- 1 秒 `3.bvsp` 在默认 20% 重叠下得到 9374 个 Frame；
- 10 ms 与 7.3 ms Chunk 的 0.1 秒真实数据结果逐元素一致。

### 3.4 NoiseModel

NoiseModel 的实现和回归测试保留，但它目前既不产生 CFAR 门限，也不参与 Region
判决，因此已从 `previewFile` 主路径旁路。以下内容记录独立参考模块的实现，不代表
当前预览每次都会执行。

频域背景估计已经改为沿第 1 维一次处理本批全部 Frame：

```matlab
instantNoiseFloorLinear = movmedian( ...
    powerForNoiseEstimationLinear, medianWindowBinCount, 1, ...
    'omitnan', 'Endpoints', 'shrink');
instantNoiseFloorDb = pow2db( ...
    max(instantNoiseFloorLinear, realmin('single')));
```

原实现对每个 Frame 单独调用一次 `movmedian`。新实现保持相同数学结果，但让 MATLAB
直接处理 `frequency bin x Frame` 矩阵，并使用官方 `pow2db` 明确功率单位。

时间方向仍需按 Frame 顺序递推：

$$
\alpha_{\uparrow}=1-\exp\left(-\frac{\Delta t}{\tau_{\uparrow}}\right),
\qquad
\alpha_{\downarrow}=1-\exp\left(-\frac{\Delta t}{\tau_{\downarrow}}\right)
$$

$$
N_k(f)=N_{k-1}(f)+
\begin{cases}
\alpha_{\uparrow}\left(\hat N_k(f)-N_{k-1}(f)\right),
& \hat N_k(f)>N_{k-1}(f),\\
\alpha_{\downarrow}\left(\hat N_k(f)-N_{k-1}(f)\right),
& \hat N_k(f)\le N_{k-1}(f).
\end{cases}
$$

这里 $\hat N_k(f)$ 是第 $k$ 个 Frame 的频域中值背景，$N_k(f)$ 是跟踪后的噪声底。
`dsp.MovingAverage` 只有一个遗忘因子，不能让同一 Frame 中不同 bin 根据上升或下降
方向选择不同时间常数，因此这段非线性递推保留普通顺序循环。

状态字段也已按语义重命名：

- `noiseEstimationFrequencyMask`：允许估计背景的频率位置；
- `riseWeightPerFrame`、`fallWeightPerFrame`：每帧慢升/快降权重；
- `readinessIncreasePerFrame`、`readinessRatio`：模型初始化充分度，不是概率；
- `processedFrameCount`：已经顺序更新的 Frame 数。

合成数值基线和不同 Chunk 切分结果保持不变。搜索频带、DC 保护和模拟带宽边缘保护
已经移到独立的 `coarseSearchMask`，因此旁路 NoiseModel 不会改变 CFAR 的有效 CUT。

### 3.5 SpectrumOverview

当前频率和时间合并使用 `reshape`、`max` 和逻辑索引。这些本身就是 MATLAB
适合矩阵批处理的基础函数，且明确实现了：

- 功率和 CFAR 门限余量取最大值；
- Region mask 取逻辑并集；
- `NaN` 和补齐值使用不同规则。

`blockproc`、`imresize` 等图像函数会隐藏这些聚合语义并增加依赖。

采用建议：**保留现有矩阵实现**。不为了“使用工具箱”而替换已经清楚且向量化的基础
矩阵操作。

### 3.6 绘图

当前已经使用 `tiledlayout`、`imagesc`、`colorbar`、`linkaxes` 和 `exportgraphics`。

采用建议：

- 主三联图继续使用当前公共 `SpectrumOverview`，合格 Track 使用独立时间线窗口；
- 交互式观察单个流或快速检查参数时，可用 `dsp.SpectrumAnalyzer`；
- 原始时频图快速诊断可用无输出参数的 `stft`、`spectrogram` 或 `pspectrum`；
- 工具箱诊断图不替代最终可追溯的 Overview。

### 3.7 DetectionRegion

当前 Region 对本批 `frequency bin x Frame` 检测矩阵调用频率向 `imclose`，填补每个
Frame 内最多一个未检测 bin，再逐列调用 `bwconncomp(..., 4)`。逐列处理是有意的：
时间方向关联属于 Tracker，不能在 Region 阶段用二维连通域提前合并。

项目适配层只补充源样点范围、绝对 RF 边界、峰值和门限余量。`regionprops` 暂未
加入，因为这些坐标已经由 SpectrumFrame 和频率轴直接给出，额外属性转换没有收益。

真实 `3.bvsp` 在 20% 重叠且旁路 NoiseModel 后，完整 STFT、CFAR、Region 和
Overview 约需 12.3 秒，Overview 约 55.9 MiB，未引入整段宽带 IQ 缓存。合成测试
以官方闭运算和连通域结果作为 Golden Reference，并确认改变 Chunk 切分不改变
Region。

### 3.8 CandidateTracker

当前使用 `assignDetectionsToTracks` 对每个 Frame 的轨迹和 Region 代价矩阵执行
Hungarian 全局分配。代价是归一化 RF 中心距离，超过 15 kHz 的组合为 `Inf`。
`trackerGNN` 需要额外构造运动状态和滤波器，而当前载波在 RF 轴上近似静止，因此
暂不增加这层复杂度。

Tracker 明确保留跨 feed 状态：未确认轨迹最多空档 2 ms，累计检测 2 ms 后确认，
已确认轨迹最多 coasting 80 ms 以桥接 DMR TDMA。真实 `3.bvsp` 将 53568 个逐帧
Region 收敛为 15 条合格 Track，完整流水线约 15.6 秒。合成测试确认 TDMA 空档、
超时新建、毛刺拒绝、EOF 关闭和不同 Chunk 切分结果一致。

### 3.9 BVSP 输入

BVSP 的 112 字节头、字段偏移和 CI16 payload 是项目特定格式。当前 `fopen`、`fseek`
和 `fread` 已经是 MATLAB 标准库函数。

采用建议：**保留自定义薄解析层**。没有必要为使用 `memmapfile` 或 datastore 而增加
复杂度；只有基准测试证明文件读取成为瓶颈时再比较。

### 3.10 测试

当前 `+tests/run...Smoke.m` 使用普通 `assert` 和手工 `runAll`。

已经新增 `runCoarseStftSmoke`，覆盖：

- 非规则 Chunk 边界；
- 50% 重叠的连续 Frame 起点；
- 整段 `spectrogram` Golden Reference；
- 矩阵 `periodogram` 独立对照；
- EOF 未覆盖尾样点计数。

采用建议：**迁移到 `matlab.unittest`**，优先获得：

- 参数化 Chunk 大小、NFFT、Frame 周期和随机种子；
- setup/teardown 与临时文件 fixture；
- 数值容差、诊断消息和结构化报告；
- 按测试标签选择快速、真实数据和长时间测试；
- 可由 Parallel Computing Toolbox 并行执行独立测试文件。

现有 Smoke 测试在迁移完成前保留，避免一次性失去回归基线。

## 4. 后续阶段优先评估的官方实现

| 后续模块 | 首选官方原型 | 需要重点核对 |
|---|---|---|
| Coarse CFAR | `phased.CFARDetector` | CA/GOCA/SOCA/OS 模式、保护单元、训练单元、Pfa、边界 |
| 二维时频 CFAR | `phased.CFARDetector2D` | 时间与频率保护区、输出坐标 |
| DetectionRegion | `bwconncomp`、`regionprops` | 4/8 连通、时间频率尺度、跨 Frame 延续 |
| Direct DDC | `dsp.DigitalDownConverter` | NCO 相位连续性、滤波器群时延、任意中心频率 |
| 独立 NCO/FIR | `dsp.NCO`、`dsp.FIRDecimator` | 跨 Chunk 状态、相位和延迟映射 |
| 重采样 | `resample`、`dsp.FIRRateConverter` | 有理数比例、边界和群时延 |
| PFB | `dsp.Channelizer` | bin 顺序、过采样率、混叠、原型滤波器和延迟 |
| 滤波器设计 | `designfilt`、`kaiserord`、`fvtool` | 通带纹波、阻带衰减、阶数和量化 |
| CandidateTracker 进阶对照 | `trackerGNN`、`trackerJPDA` | 是否比当前一维全局分配更适合频率—时间区域 |

每个模块先建立官方基线，再决定是否需要项目自己的轻量实现。

## 5. Parallel Computing Toolbox 是什么

Parallel Computing Toolbox 提供：

- `parfor`：并行执行相互独立的循环迭代；
- `parfeval`：异步提交函数任务并在以后收集结果；
- `parpool`：管理本机 worker 池；
- `gpuArray`：把支持的矩阵运算放到 GPU；
- `batch`：把长时间 MATLAB 任务提交为独立作业。

它不会自动让任意 MATLAB 程序变快。只有工作之间足够独立、每个任务计算量足够大，
并且调度或数据传输开销小于节省的计算时间时才有收益。

### 5.1 适合并行的位置

- 多个 BVSP 文件独立扫描；
- 同一数据上的参数网格、窗函数、CFAR 和阈值比较；
- 多个随机种子和合成数据场景；
- 已相互独立的候选执行 Level 1/Level 2 分析；
- 大批量 Frame 的 FFT、PFB 或特征矩阵 GPU 基准；
- 独立测试文件和长时间回归。

### 5.2 不应直接并行的位置

- 同一个文件句柄的顺序读取；
- NoiseModel 的逐 Frame 状态更新；
- Tracker 的状态转移；
- 连续 NCO、FIR、重采样器和 PFB 的跨 Chunk 状态；
- 任何依赖前一 Frame 结果才能处理后一 Frame 的循环。

这些流程可以在更高层按文件或候选并行，不能简单把内部时间循环改成 `parfor`。

### 5.3 并行采用条件

每个并行实验必须记录：

- 串行和并行的输入是否完全相同；
- 输出是否逐元素相同，或允许的浮点误差是多少；
- worker 启动、数据复制和 GPU 往返是否计入时间；
- 峰值内存和显存；
- 随机 seed；
- MATLAB、工具箱和设备版本。

串行实现继续作为正确性基线。并行是可选加速路径，不改变算法定义。

## 6. 建议执行顺序

1. 已完成 `hann`、`spectrogram` 主路径和 `periodogram` 对照；
2. 已取消稀疏 Frame，实测 50%/20%/10% 后默认采用 20% 重叠；
3. 已确认连续 Coarse STFT 的图像效果；
4. NoiseModel 独立模块已完成，当前从预览主路径旁路；
5. 把 Smoke 测试逐步迁移到 `matlab.unittest`；
6. 已接入 `phased.CFARDetector` 一维 CA-CFAR 基线和第二张门限余量图；
7. 已接入频率向 `imclose` 和逐帧 `bwconncomp` Region 基线；
8. 已接入 `assignDetectionsToTracks` 和 TDMA coasting Tracker 基线；
9. 当前只确认 Tracker 图，不开始局部确认或 DDC；
10. 只有官方实现不能满足已确认需求时，才新增自研算法。
