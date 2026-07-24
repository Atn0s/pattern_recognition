function state = noiseModelInit(capture, stftState, noiseConfig)
%NOISEMODELINIT 建立逐帧更新的宽带噪声模型状态。
%
% stftState 提供 FFT 频率轴和 Frame 周期，noiseConfig 的 Hz 与秒参数在这里转换为 bin 数和每帧更新权重。

frequencyBinSpacingHz = capture.sampleRateHz / stftState.nfft;
medianWindowBinCount = round(noiseConfig.medianWindowHz / frequencyBinSpacingHz);

% 奇数窗口能够让待估计 bin 位于移动中值窗口的正中央。
medianWindowBinCount = max(3, 2 * floor(medianWindowBinCount / 2) + 1);

% 模拟带宽边缘和零中频 DC 附近不适合学习普通背景噪声。
noiseLearningHalfBandwidthHz = capture.analogBandwidthHz / 2 - noiseConfig.edgeGuardWidthHz;
frequencyOffsetHz = stftState.frequencyOffsetHz;
noiseLearningMask = abs(frequencyOffsetHz) <= noiseLearningHalfBandwidthHz ...
    & abs(frequencyOffsetHz) >= noiseConfig.dcGuardHalfWidthHz;

framePeriodSec = stftState.hopSamples / capture.sampleRateHz;

% 时间常数转换为每个 Frame 使用的指数更新权重。
state.noiseLearningMask = noiseLearningMask;
state.medianWindowBinCount = medianWindowBinCount;
state.riseUpdateWeight = single(1 - exp(-framePeriodSec / noiseConfig.riseTimeConstantSec));
state.fallUpdateWeight = single(1 - exp(-framePeriodSec / noiseConfig.fallTimeConstantSec));
state.maturityStep = single(framePeriodSec / noiseConfig.maturityTimeSec);

% noiseFloorDb 每行对应一个 FFT frequency bin；maturity 只表示模型积累是否充分，不表示识别置信概率。
state.noiseFloorDb = nan(stftState.nfft, 1, 'single');
state.maturity = single(0);
state.processedFrameCount = uint64(0);
end
