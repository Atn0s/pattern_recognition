function [state, noiseFrames] = noiseModelFeed(state, spectrumFrames)
%NOISEMODELFEED 为新产生的粗频谱 Frame 估计背景噪声。
%
% spectrumFrames.powerLinear 的行是 FFT frequency bin，列是 STFT Frame。
% noiseFrames 使用相同布局，并为每列给出模型 maturity。

frameCount = size(spectrumFrames.powerLinear, 2);
frequencyBinCount = size(spectrumFrames.powerLinear, 1);

noiseFrames.noiseFloorDb = nan(frequencyBinCount, frameCount, 'single');
noiseFrames.powerAboveNoiseDb = nan(frequencyBinCount, frameCount, 'single');
noiseFrames.maturity = zeros(1, frameCount, 'single');

for frameIndex = 1:frameCount
    measuredPowerLinear = spectrumFrames.powerLinear(:, frameIndex);
    measuredPowerLinear(~state.noiseLearningMask) = NaN;

    % 窄带载波会拉高局部均值。频域移动中值更接近周围背景，能避免把占用频率快速学习成噪声。
    localNoisePowerLinear = movmedian(measuredPowerLinear, state.medianWindowBinCount, ...
        'omitnan', 'Endpoints', 'shrink');
    instantNoiseFloorDb = single(10 * log10(max(localNoisePowerLinear, realmin('single'))));
    instantNoiseFloorDb(~state.noiseLearningMask) = NaN;

    if state.processedFrameCount == 0
        state.noiseFloorDb = instantNoiseFloorDb;
    else
        noiseChangeDb = instantNoiseFloorDb - state.noiseFloorDb;

        % 上升使用较小权重以抵抗突发信号，下降使用较大权重以便噪声环境变安静后尽快恢复检测灵敏度。
        updateWeight = state.fallUpdateWeight * ones(size(noiseChangeDb), 'single');
        updateWeight(noiseChangeDb > 0) = state.riseUpdateWeight;
        state.noiseFloorDb = state.noiseFloorDb + updateWeight .* noiseChangeDb;
    end

    measuredPowerDb = single(10 * log10(max(spectrumFrames.powerLinear(:, frameIndex), realmin('single'))));

    state.processedFrameCount = state.processedFrameCount + uint64(1);
    state.maturity = min(single(1), state.maturity + state.maturityStep);

    noiseFrames.noiseFloorDb(:, frameIndex) = state.noiseFloorDb;
    noiseFrames.powerAboveNoiseDb(:, frameIndex) = measuredPowerDb - state.noiseFloorDb;
    noiseFrames.maturity(frameIndex) = state.maturity;
end
end
