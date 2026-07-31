function cfg = defaultConfig()
%DEFAULTCONFIG 当前快速频率搜索、五制式识别和DSD适配使用的默认配置。

projectRoot = fileparts(fileparts(mfilename('fullpath')));

% 以下三个字段是可选的射频参数覆盖值；空数组表示使用采集文件头。
cfg.io.sampleRateHz = [];
cfg.io.centerFrequencyHz = [];
cfg.io.analogBandwidthHz = [];

% 每次文件读取覆盖的信号时长，只影响I/O批量，不改变Welch frame位置或结果。
cfg.io.chunkDurationSec = 0.010;

% 宽带搜索排除零中频 DC 附近，以及模拟带宽两侧不可靠的边缘。
cfg.search.dcGuardHalfWidthHz = 30e3;
cfg.search.edgeGuardWidthHz = 100e3;

% 当前频率搜索使用整段录制的Welch平均PSD。nfft同时决定FFT
% frequency bin 数；8192 点在 61.44 MS/s 下对应 7.5 kHz 间隔。
cfg.frequencySearch.nfft = 8192;

% 整段宽带Welch相邻Frame的重叠比例。20%在真实采集和五载波合成
% 输入上保持候选数与粗中心，同时比50%减少约38%的Frame。
cfg.frequencySearch.frameOverlapRatio = 0.2;

% 平均PSD高出全带宽中值这么多时才形成频率候选。当前35 dB用于临时
% 抑制实录中的约32.6 dB I/Q镜像；20 dB仍是早期多格式验收基线。
cfg.frequencySearch.minimumPowerAboveFloorDb = 35;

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

% false表示采集解码批次完成后，只保留原始.dat、统一语音目录和最终
% 汇总报告；DSD输入WAV、逐包报告和协议日志属于可从.dat重建的中间产物。
cfg.dsd.keepIntermediateFiles = false;

% 四种4FSK制式统一使用DSD-FME。适配器用stdout激活语音合成并丢弃
% 实时PCM，只保留-w写出的8 kHz语音WAV和stderr协议日志。
cfg.dsdFme.executablePath = '/usr/local/bin/dsd-fme';

% true时显示宽带PSD、单候选窄带时频图和识别结果表。
cfg.display.showFigure = true;

% true时在批次结束后显示逐信号汇总和每包宽带频谱窗口。VS Code会话
% 使用系统HTML汇总表，逐包频谱始终使用MATLAB原生Figure。
cfg.display.showCaptureDecodeSummary = true;

% 单候选窄带时频图的完整功率色阶跨度。
cfg.display.powerRangeDb = 80;

% 典型背景功率在窄带时频图色阶中的相对位置；0.55对应黄绿色附近。
cfg.display.typicalPowerColorPosition = 0.55;

% 最多处理的信号时长；inf 表示处理整个输入文件。
cfg.runtime.maxDurationSec = inf;

% true 时每完成输入文件的 10% 打印一次进度。
cfg.runtime.printProgress = true;

% FIFO消费者没有发现下一个完整.dat包时的轮询间隔。该参数只影响
% 文件调度响应，不改变采集sample范围或识别结果。
cfg.runtime.captureQueuePollIntervalSec = 0.1;
end
