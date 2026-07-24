function cfg = defaultConfig()
%DEFAULTCONFIG 当前宽带频谱预览使用的默认配置。

% 以下三个字段是可选的射频参数覆盖值；空数组表示使用 BVSP 文件头。
cfg.io.sampleRateHz = [];
cfg.io.centerFrequencyHz = [];
cfg.io.analogBandwidthHz = [];

% CI16 转换为 single IQ 时使用的除数，32768 对应 int16 的满量程。
cfg.io.iqScale = 32768;

% 每次文件读取覆盖的信号时长，只影响 I/O 批量，不改变 STFT 帧位置。
cfg.io.chunkDurationSec = 0.010;

% 一个 STFT Frame 使用的复数 IQ 样点数，也是每帧的 FFT bin 数。
cfg.spectrum.nfft = 8192;

% 相邻 STFT Frame 的重叠比例，无量纲且范围为 [0, 1)。默认 50%
% 配合周期 Hann 窗，使连续样点不会只落在窗边缘的低权重区域。
cfg.spectrum.frameOverlapRatio = 0.5;

% Overview 最多保留的频率行数和时间列数；只限制显示内存。
cfg.spectrum.maxDisplayFrequencyBins = 4096;
cfg.spectrum.maxDisplayTimeBins = 2000;

% 频域移动中值窗口宽度。它用于估计局部背景，不是无线信道带宽。
cfg.noise.medianWindowHz = 400e3;

% 噪声底上升和下降的时间常数。上升较慢可避免持续信号被快速吸收。
cfg.noise.riseTimeConstantSec = 1.0;
cfg.noise.fallTimeConstantSec = 0.1;

% 模型累计更新这么长时间后 readinessRatio 达到 1；它只表示初始化
% 是否充分，不是信号存在概率或识别置信度。
cfg.noise.readinessTimeSec = 0.1;

% DC 两侧不参与噪声学习的半宽，以及模拟带宽每侧排除的边缘宽度。
cfg.noise.dcGuardHalfWidthHz = 30e3;
cfg.noise.edgeGuardWidthHz = 100e3;

% 第一版使用官方一维 CA-CFAR，沿每个 STFT Frame 的频率方向检测。
cfg.cfar.method = 'CA';

% CUT 每侧保留的保护带宽，避免目标本身的谱能量进入训练单元。
cfg.cfar.guardBandHalfWidthHz = 30e3;

% Guard 外侧每一边用于估计当前局部背景的训练带宽。
cfg.cfar.trainingBandWidthEachSideHz = 120e3;

% 理想噪声模型下单个 CUT 的理论虚警概率，不表示整段文件的虚警概率。
cfg.cfar.falseAlarmProbabilityPerCut = 1e-4;

% true 时弹出 Figure；即使为 false，指定 outputPath 仍会创建并保存图。
cfg.display.showFigure = true;

% 保存图片时使用的分辨率，不影响屏幕中的 Figure。
cfg.display.exportResolutionDpi = 160;

% 前两张功率图的完整色阶跨度。
cfg.display.powerRangeDb = 80;

% 典型背景功率在色图中的相对位置；0.55 对应黄绿色附近。
cfg.display.typicalPowerColorPosition = 0.55;

% 第三张超噪声图固定显示的 [下限, 上限] dB。
cfg.display.powerAboveNoiseRangeDb = [-6, 30];

% 第四张图显示功率相对 CFAR 门限的余量；0 dB 是检测边界。
cfg.display.powerAboveCfarThresholdRangeDb = [-6, 15];

% 最多处理的信号时长；inf 表示处理整个输入文件。
cfg.runtime.maxDurationSec = inf;

% true 时每完成输入文件的 10% 打印一次进度。
cfg.runtime.printProgress = true;
end
