function [state, noiseFrames] = noiseModelFeed(state, spectrumFrames)
%NOISEMODELFEED 批量估计频域背景，再按时间顺序更新噪声底。
%
% spectrumFrames.powerLinear 和两个输出功率矩阵的行是 frequency bin，
% 列是 STFT Frame。readinessRatio 每列给出该 Frame 更新后的初始化充分度。

frameCount = size(spectrumFrames.powerLinear, 2);
frequencyBinCount = size(spectrumFrames.powerLinear, 1);

noiseFrames.noiseFloorDb = nan(frequencyBinCount, frameCount, 'single');
noiseFrames.powerAboveNoiseDb = nan(frequencyBinCount, frameCount, 'single');
noiseFrames.readinessRatio = zeros(1, frameCount, 'single');

if frameCount == 0
    return;
end

% 窄带载波会明显拉高局部均值。官方 movmedian 沿第 1 维一次处理
% 本批全部 Frame，可抵抗小于半个窗口的窄峰，也避免逐列重复调用。
powerForNoiseEstimationLinear = spectrumFrames.powerLinear;
powerForNoiseEstimationLinear(~state.noiseEstimationFrequencyMask, :) = NaN;
instantNoiseFloorLinear = movmedian( ...
    powerForNoiseEstimationLinear, state.medianWindowBinCount, 1, ...
    'omitnan', 'Endpoints', 'shrink');

% pow2db 明确表示输入是功率而不是幅度。下限只避免 log10(0)，
% DC 和频带边缘随后恢复为 NaN，防止被误当作低噪声区域。
instantNoiseFloorDb = pow2db(max(instantNoiseFloorLinear, realmin('single')));
instantNoiseFloorDb(~state.noiseEstimationFrequencyMask, :) = NaN;
measuredPowerDb = pow2db(max(spectrumFrames.powerLinear, realmin('single')));

% “慢升、快降”是依赖上一 Frame 状态的非线性时间跟踪，不能用
% 无状态矩阵滤波或无序 parfor 替代，因此这里只保留必要的顺序循环。
for frameIndex = 1:frameCount
    if state.processedFrameCount == 0
        state.noiseFloorDb = instantNoiseFloorDb(:, frameIndex);
    else
        noiseChangeDb = instantNoiseFloorDb(:, frameIndex) - state.noiseFloorDb;

        % 每个 bin 根据变化方向选择不同时间常数；同一 Frame 中上升和
        % 下降可能同时发生，因而不能用单一 dsp.MovingAverage 代替。
        frequencyUpdateWeight = state.fallWeightPerFrame * ones(frequencyBinCount, 1, 'single');
        frequencyUpdateWeight(noiseChangeDb > 0) = state.riseWeightPerFrame;
        state.noiseFloorDb = state.noiseFloorDb + frequencyUpdateWeight .* noiseChangeDb;
    end

    state.processedFrameCount = state.processedFrameCount + uint64(1);
    state.readinessRatio = min(single(1), ...
        state.readinessRatio + state.readinessIncreasePerFrame);

    noiseFrames.noiseFloorDb(:, frameIndex) = state.noiseFloorDb;
    noiseFrames.powerAboveNoiseDb(:, frameIndex) = measuredPowerDb(:, frameIndex) ...
        - state.noiseFloorDb;
    noiseFrames.readinessRatio(frameIndex) = state.readinessRatio;
end
end
