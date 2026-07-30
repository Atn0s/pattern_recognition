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

% 整段宽带Welch相邻Frame的重叠比例。20%在真实采集和五载波合成
% 输入上保持候选数与粗中心，同时比50%减少约38%的Frame。
cfg.frequencySearch.frameOverlapRatio = 0.2;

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

% 窄带载频和99%占用带宽使用的Welch Frame重叠比例。20%在真实DMR
% 和四路合成候选上保持参数与协议结果，同时比50%减少约38%的Frame；
% 10%额外节省较小，但短时质心波动更明显。
cfg.recognition.channelEstimate.frameOverlapRatio = 0.2;

% DMR、P25 Phase 1和NXDN96共用48 kHz鉴频与4.8 ksymbol/s固定
% 10相位搜索。截止频率9.5 kHz覆盖12.5 kHz信道中的4FSK主能量。
cfg.recognition.fsk4800.frontendLowpassCutoffHz = 9.5e3;

% 24-symbol同步模板与软符号窗口的归一化相关门限。它只建立DMR同步
% 候选；最终确认还必须通过完整48 bit硬判决或Slot Type纠错。
cfg.recognition.dmr.softSyncCorrelationThreshold = 0.85;

% Voice Sync最多允许的48 bit硬判决误码数。该值是接收机工程门限，
% 不是协议常量；当前固定相位组在CH9364实录中选出的同步为0 bit。
cfg.recognition.dmr.maximumSyncBitErrors = 3;

% Golay(20,8)理论上可纠正3 bit。固定相位组把同步试探次数扩大到10倍，
% 快速分类只接受最多2 bit纠正，避免非线性镜像在纠错极限处被确认。
cfg.recognition.dmr.maximumSlotTypeBitErrors = 2;

% P25 48 bit Frame Sync软相关只建立候选，NID校验通过后才确认制式。
cfg.recognition.p25.softSyncCorrelationThreshold = 0.85;

% P25同步硬判决允许的误码数是接收机工程门限，不是协议常量。
cfg.recognition.p25.maximumSyncBitErrors = 3;

% BCH(63,16,23)理论上可纠正11 bit；快速分类只接受NID及附加parity
% 合计不超过5 bit，降低随机序列被强制纠正成合法NID的概率。
cfg.recognition.p25.maximumNidBitErrors = 5;

% dPMR使用2.4 ksymbol/s、最外层1050 Hz的4FSK。3.5 kHz低通覆盖
% 6.25 kHz信道中的有效基带，同时尽量隔离相邻窄带信号。
cfg.recognition.fsk2400.frontendLowpassCutoffHz = 3.5e3;
cfg.recognition.fsk2400.timingReferenceOuterDeviationHz = 1050;

% FS1/FS2/FS3/FS4软相关只产生候选；确认还必须通过对应CRC保护块。
cfg.recognition.dpmr.softSyncCorrelationThreshold = 0.85;

% dPMR同步硬判决允许的误码数是接收机工程门限。24 bit和48 bit
% 同步统一先使用2 bit，后续取得真实dPMR样本后分别标定。
cfg.recognition.dpmr.maximumSyncBitErrors = 2;

% 每个shortened Hamming(12,8)块最多纠正1 bit。该总数门限进一步
% 限制随机数据经过CRC碰撞后被确认的机会。
cfg.recognition.dpmr.maximumCorrectedHammingBits = 4;

% NXDN96使用20 bit FSW建立候选；LICH及当前功能信道的卷积码、CRC和
% 尾bit全部通过后才确认。6.5 kHz同时是输出给DSD的鉴频低通带宽。
cfg.recognition.nxdn.frontendLowpassCutoffHz = 6.5e3;
cfg.recognition.nxdn.softSyncCorrelationThreshold = 0.90;
cfg.recognition.nxdn.maximumSyncBitErrors = 1;

% TETRA DMO前端重采样到72 kS/s，即18 ksymbol/s下每symbol 4 sample。
% RRC参数来自空口成形；0.5 sample定时网格只用于离线快速同步搜索。
cfg.recognition.tetra.rrcRollOff = 0.35;
cfg.recognition.tetra.rrcSpanSymbols = 10;
cfg.recognition.tetra.timingPhaseStepSamples = 0.5;

% DSB的38 bit同步训练、12 bit P3、80 bit频率校正序列和2 bit尾字段
% 只负责筛选候选；最终确认仍要求SCH/S完整协议校验通过。
cfg.recognition.tetra.maximumSyncTrainingBitErrors = 4;
cfg.recognition.tetra.maximumPreambleBitErrors = 2;
cfg.recognition.tetra.maximumFrequencyBitErrors = 8;
cfg.recognition.tetra.maximumTailBitErrors = 1;

% DSD-FME输出根目录。每次调用建立独立run目录，其中input保存48 kHz
% 鉴频WAV，decoded/fme和logs/fme分别保存语音与协议日志。
cfg.dsd.outputRoot = fullfile(projectRoot, 'artifacts', 'dsd');

% 四种4FSK制式统一使用DSD-FME。适配器用stdout激活语音合成并丢弃
% 实时PCM，只保留-w写出的8 kHz语音WAV和stderr协议日志。
cfg.dsdFme.executablePath = '/usr/local/bin/dsd-fme';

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
