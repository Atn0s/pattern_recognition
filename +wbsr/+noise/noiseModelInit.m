function state = noiseModelInit(capture, stftState, noiseConfig)
%NOISEMODELINIT 将 Hz 和秒配置转换为逐 Frame 噪声跟踪状态。
%
% capture 和 stftState 决定频率 bin、Frame hop 及可学习频带。
% state 只保留下一批 Frame 仍需要的噪声底和固定派生参数。

% medianWindowHz 是频域背景估计宽度，不是信道带宽。转换为奇数个
% frequency bin 后，待估计 bin 才能位于移动中值窗口中央。
frequencyBinSpacingHz = capture.sampleRateHz / stftState.nfft;
medianWindowBinCount = round(noiseConfig.medianWindowHz / frequencyBinSpacingHz);
medianWindowBinCount = max(3, 2 * floor(medianWindowBinCount / 2) + 1);

% 模拟带宽边缘可能已被前端滤波器压低，零中频 DC 附近可能包含固定
% 杂散；这些位置不应学习为普通背景，也不输出噪声估计。
noiseLearningHalfBandwidthHz = capture.analogBandwidthHz / 2 - noiseConfig.edgeGuardWidthHz;
frequencyOffsetHz = stftState.frequencyOffsetHz;
noiseEstimationFrequencyMask = abs(frequencyOffsetHz) <= noiseLearningHalfBandwidthHz ...
    & abs(frequencyOffsetHz) >= noiseConfig.dcGuardHalfWidthHz;

% frameHopSec 是相邻 Frame 起点的时间差，不是 nfft/Fs 的分析窗时长。
% alpha = 1-exp(-dt/tau) 使相同的秒级时间常数不依赖 STFT hop。
frameHopSec = stftState.hopSamples / capture.sampleRateHz;
riseWeightPerFrame = single(1 - exp(-frameHopSec / noiseConfig.riseTimeConstantSec));
fallWeightPerFrame = single(1 - exp(-frameHopSec / noiseConfig.fallTimeConstantSec));
readinessIncreasePerFrame = single(frameHopSec / noiseConfig.readinessTimeSec);

% state 字段含义：
%   noiseEstimationFrequencyMask
%       nfft x 1 logical。true 表示该 frequency bin 可以估计背景；
%       false 表示 DC 或模拟带宽边缘，输出保持 NaN。
%   medianWindowBinCount
%       频域移动中值窗口包含的 bin 数，奇数标量。
%   riseWeightPerFrame / fallWeightPerFrame
%       噪声底每个 Frame 向上/向下变化的指数权重，无量纲 single。
%       上升较慢以抵抗信号污染，下降较快以恢复检测灵敏度。
%   readinessIncreasePerFrame
%       每处理一个 Frame 增加的初始化充分度，达到 1 后饱和。
%   noiseFloorDb
%       nfft x 1 single，每个 frequency bin 当前的 dBFS/Hz 背景估计。
%   readinessRatio
%       [0, 1] single，只表示累计更新是否达到 readinessTimeSec。
%   processedFrameCount
%       从输入开始已经顺序更新的 Frame 总数。
state.noiseEstimationFrequencyMask = noiseEstimationFrequencyMask;
state.medianWindowBinCount = medianWindowBinCount;
state.riseWeightPerFrame = riseWeightPerFrame;
state.fallWeightPerFrame = fallWeightPerFrame;
state.readinessIncreasePerFrame = readinessIncreasePerFrame;
state.noiseFloorDb = nan(stftState.nfft, 1, 'single');
state.readinessRatio = single(0);
state.processedFrameCount = uint64(0);
end
