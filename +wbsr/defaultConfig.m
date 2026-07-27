function cfg = defaultConfig()
%DEFAULTCONFIG 当前宽带频谱预览使用的默认配置。

projectRoot = fileparts(fileparts(mfilename('fullpath')));

% 以下三个字段是可选的射频参数覆盖值；空数组表示使用采集文件头。
cfg.io.sampleRateHz = [];
cfg.io.centerFrequencyHz = [];
cfg.io.analogBandwidthHz = [];

% 每次文件读取覆盖的信号时长，只影响 I/O 批量，不改变 STFT 帧位置。
cfg.io.chunkDurationSec = 0.010;

% 一个 STFT Frame 使用的复数 IQ 样点数，也是每帧的 FFT bin 数。
cfg.spectrum.nfft = 8192;

% 相邻 STFT Frame 的重叠比例。20% 不跳过源样点，并将完整 3.bvsp
% 的 Frame 数从 14999 降到 9374；10% 额外收益很小且窗边缘更薄弱。
cfg.spectrum.frameOverlapRatio = 0.2;

% Overview 最多保留的频率行数和时间列数；只限制显示内存。
cfg.spectrum.maxDisplayFrequencyBins = 4096;
cfg.spectrum.maxDisplayTimeBins = 2000;

% 宽带搜索排除零中频 DC 附近，以及模拟带宽两侧不可靠的边缘。
cfg.search.dcGuardHalfWidthHz = 30e3;
cfg.search.edgeGuardWidthHz = 100e3;

% 新快速链路使用整段录制的 Welch 平均 PSD。nfft 同时决定 FFT
% frequency bin 数；8192 点在 61.44 MS/s 下对应 7.5 kHz 间隔。
cfg.frequencySearch.nfft = 8192;

% Welch 相邻分析窗的重叠比例。它只改善整段 PSD 统计，不形成供后续
% Tracker 使用的时间检测结果。
cfg.frequencySearch.frameOverlapRatio = 0.5;

% 平均 PSD 高出全带宽中值这么多时才形成频率候选。当前 20 dB 先
% 避开 3.bvsp 两侧频带边缘的大量弱起伏，后续用多制式数据再调整。
cfg.frequencySearch.minimumPowerAboveFloorDb = 20;

% 相距不足该值的谱峰视为同一个粗频带，避免把同一调制谱的多个峰
% 重复列为候选。
cfg.frequencySearch.minimumCandidateSpacingHz = 25e3;

% 第一遍保留的最大候选数。inf 表示所有超过功率门限且满足最小频率
% 间隔的候选都进入 DDC 和识别，不因功率排名被提前丢弃。
cfg.frequencySearch.maximumCandidateCount = inf;

% 单候选参考入口和窄带细节弹窗展示的功率排名。正式识别入口会处理
% 全部过门限候选，这个字段不再限制识别范围。
cfg.ddc.selectedCandidateRank = 1;

% Direct DDC 希望得到的窄带复数采样率。实际值等于输入采样率除以
% 整数降采样倍数，并在输出元数据中单独记录。
cfg.ddc.targetOutputSampleRateHz = 96e3;

% DDC 多级低通的双边通带宽度，40 kHz 可覆盖当前约 6.25、12.5 和
% 25 kHz 的目标信号，同时给粗频率误差留出余量。
cfg.ddc.channelBandwidthHz = 40e3;

% 轻量制式识别最多使用这么长的窄带 IQ。较长录制会先按 10 ms 功率
% 选择能量最集中的连续片段，避免识别开销随文件时长无限增长。
cfg.recognition.maximumAnalysisSec = 1.5;

% DSD-Neo AppImage 位于仓库根目录。适配器通过无 FUSE 解包模式启动，
% 因而不依赖当前失效的 /usr/local/bin/dsd-neo 软链接。
cfg.dsdNeo.appImagePath = fullfile(projectRoot, 'dsd-neo.AppImage');

% 每次离线解码在该目录下建立独立 run 子目录，保存输入 WAV、解码语音
% 和控制台日志。artifacts 已由 Git 忽略。
cfg.dsdNeo.outputRoot = fullfile(projectRoot, 'artifacts', 'dsd');

% null 禁止 DSD-Neo 同时向声卡播放；解码语音仍由 -w 写入 WAV。
cfg.dsdNeo.audioOutput = 'null';

% NoiseModel 当前不进入 previewFile 主路径，以下参数只保留给独立参考
% 模块和回归测试，待需要长期背景或 SNR 估计时再接回。

% 频域移动中值窗口宽度。它用于估计局部背景，不是无线信道带宽。
cfg.noise.medianWindowHz = 400e3;

% 噪声底上升和下降的时间常数。上升较慢可避免持续信号被快速吸收。
cfg.noise.riseTimeConstantSec = 1.0;
cfg.noise.fallTimeConstantSec = 0.1;

% 模型累计更新这么长时间后 readinessRatio 达到 1；它只表示初始化
% 是否充分，不是信号存在概率或识别置信度。
cfg.noise.readinessTimeSec = 0.1;

% 第一版使用官方一维 CA-CFAR，沿每个 STFT Frame 的频率方向检测。
cfg.cfar.method = 'CA';

% CUT 每侧保留的保护带宽，避免目标本身的谱能量进入训练单元。
cfg.cfar.guardBandHalfWidthHz = 30e3;

% Guard 外侧每一边用于估计当前局部背景的训练带宽。
cfg.cfar.trainingBandWidthEachSideHz = 120e3;

% 理想噪声模型下单个 CUT 的理论虚警概率，不表示整段文件的虚警概率。
cfg.cfar.falseAlarmProbabilityPerCut = 1e-4;

% 同一 Frame 的 Region 内最多允许一个未通过 CFAR 的 frequency bin，
% 避免窄带频谱中的单 bin 凹口把一个候选机械切成两个区域。
cfg.region.maximumGapBinCount = 1;

% 两个相邻 Frame 的 Region 中心相差不超过该频率时，Tracker 才允许
% 建立关联。15 kHz 对应当前 8192 点 STFT 的两个 frequency bin。
cfg.tracker.associationFrequencyToleranceHz = 15e3;

% 尚未确认的轨迹只允许短暂丢失，避免单帧 CFAR 毛刺长期占用状态。
cfg.tracker.tentativeMaximumInactiveTimeSec = 2e-3;

% 已确认轨迹允许跨过 TDMA 关闭时隙；80 ms 大于当前 DMR 的典型
% 单时隙空档，但不会把长时间后再次出现的同频信号无限合并。
cfg.tracker.qualifiedMaximumInactiveTimeSec = 80e-3;

% Region 累计被检测到这么长时间后，轨迹由 TENTATIVE 变为 QUALIFIED。
% 使用秒而不是固定 Frame 数，使修改 STFT overlap 后语义保持不变。
cfg.tracker.qualificationMinimumActiveTimeSec = 2e-3;

% true 时弹出 Figure；即使为 false，指定 outputPath 仍会创建并保存图。
cfg.display.showFigure = true;

% 保存图片时使用的分辨率，不影响屏幕中的 Figure。
cfg.display.exportResolutionDpi = 160;

% 前两张功率图的完整色阶跨度。
cfg.display.powerRangeDb = 80;

% 典型背景功率在色图中的相对位置；0.55 对应黄绿色附近。
cfg.display.typicalPowerColorPosition = 0.55;

% 第二张图显示功率相对 CFAR 门限的余量；0 dB 是检测边界。
cfg.display.powerAboveCfarThresholdRangeDb = [-6, 15];

% 最多处理的信号时长；inf 表示处理整个输入文件。
cfg.runtime.maxDurationSec = inf;

% true 时每完成输入文件的 10% 打印一次进度。
cfg.runtime.printProgress = true;
end
