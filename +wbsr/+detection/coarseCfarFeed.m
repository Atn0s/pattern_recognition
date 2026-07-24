function [state, cfarFrames] = coarseCfarFeed(state, spectrumFrames)
%COARSECFARFEED 沿每个 STFT Frame 的频率方向运行官方一维 CFAR。
%
% 三个输出矩阵的行是 frequency bin，列是 Frame。未参与检测的位置
% 保持 false 或 NaN，避免 DC 和频带边缘被解释为低门限区域。

frequencyBinCount = size(spectrumFrames.powerLinear, 1);
frameCount = size(spectrumFrames.powerLinear, 2);

cfarFrames.detectionMask = false(frequencyBinCount, frameCount);
cfarFrames.thresholdPowerLinear = nan(frequencyBinCount, frameCount, 'single');
cfarFrames.powerAboveThresholdDb = nan(frequencyBinCount, frameCount, 'single');

if frameCount == 0
    return;
end

cutFrequencyBinIndices = state.cutFrequencyBinIndices;

% 不同 Chunk 产生的 Frame 列数可能不同。CFAR 没有跨 Frame 递推状态，
% 因此每批解除 System object 的输入尺寸锁定不会改变检测结果。
release(state.detector);
[detectionAtCuts, thresholdPowerAtCutsLinear] = state.detector( ...
    spectrumFrames.powerLinear, cutFrequencyBinIndices);

% 门限余量使用 dB 表示以便绘图；CFAR 本身始终在线性功率域工作。
measuredPowerAtCutsDb = pow2db(max(spectrumFrames.powerLinear(cutFrequencyBinIndices, :), realmin('single')));
thresholdPowerAtCutsDb = pow2db(max(thresholdPowerAtCutsLinear, realmin('single')));

cfarFrames.detectionMask(cutFrequencyBinIndices, :) = detectionAtCuts;
cfarFrames.thresholdPowerLinear(cutFrequencyBinIndices, :) = thresholdPowerAtCutsLinear;
cfarFrames.powerAboveThresholdDb(cutFrequencyBinIndices, :) = measuredPowerAtCutsDb - thresholdPowerAtCutsDb;

state.processedCutCount = state.processedCutCount + uint64(numel(cutFrequencyBinIndices) * frameCount);
state.detectionCellCount = state.detectionCellCount + uint64(nnz(detectionAtCuts));
end
