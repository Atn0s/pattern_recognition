function state = overviewAppend(state, spectrumFrames, noiseFrames, cfarFrames)
%OVERVIEWAPPEND 将新频谱 Frame 合并到有界显示摘要中。
%
% spectrumFrames、noiseFrames 和 cfarFrames 的列一一对应。这里进行的
% 频率和时间合并只影响绘图，不反馈给 NoiseModel 或检测算法。

frameCount = size(spectrumFrames.powerLinear, 2);
if frameCount == 0
    return;
end

displayPowerLinear = aggregatePowerForDisplay(state, spectrumFrames.powerLinear);
displayNoiseFloorDb = averageNoiseForDisplay(state, noiseFrames.noiseFloorDb);
displayPowerAboveNoiseDb = aggregatePowerDifferenceForDisplay(state, noiseFrames.powerAboveNoiseDb);
displayPowerAboveCfarThresholdDb = aggregatePowerDifferenceForDisplay(state, cfarFrames.powerAboveThresholdDb);

for frameIndex = 1:frameCount
    if state.pendingFrameCount == 0
        state.pendingSourceSampleStart = spectrumFrames.sourceSampleStart(frameIndex);
    end

    % 功率和两个门限余量都取最大值，避免短时窄带信号在显示降采样时消失。
    state.pendingPowerMaximumLinear = max(state.pendingPowerMaximumLinear, displayPowerLinear(:, frameIndex));
    state.pendingPowerAboveNoiseMaximumDb = max(state.pendingPowerAboveNoiseMaximumDb, ...
        displayPowerAboveNoiseDb(:, frameIndex));
    state.pendingPowerAboveCfarThresholdMaximumDb = max(state.pendingPowerAboveCfarThresholdMaximumDb, ...
        displayPowerAboveCfarThresholdDb(:, frameIndex));

    % 噪声底是缓慢变化的背景量，显示时取平均比取峰值更有代表性。
    hasNoiseEstimate = isfinite(displayNoiseFloorDb(:, frameIndex));
    state.pendingNoiseFloorSumDb(hasNoiseEstimate) = state.pendingNoiseFloorSumDb(hasNoiseEstimate) ...
        + displayNoiseFloorDb(hasNoiseEstimate, frameIndex);
    state.pendingNoiseValueCount(hasNoiseEstimate) = state.pendingNoiseValueCount(hasNoiseEstimate) + 1;

    state.pendingReadinessRatioSum = state.pendingReadinessRatioSum ...
        + noiseFrames.readinessRatio(frameIndex);
    state.pendingCenterTimeSumSec = state.pendingCenterTimeSumSec + spectrumFrames.timeCenterSec(frameIndex);
    state.pendingSourceSampleEnd = spectrumFrames.sourceSampleEnd(frameIndex);
    state.pendingFrameCount = state.pendingFrameCount + 1;
    state.inputFrameCount = state.inputFrameCount + uint64(1);

    if state.pendingFrameCount == state.framesPerDisplayColumn
        state = storePendingTimeBin(state);
    end
end
end

function displayPowerLinear = aggregatePowerForDisplay(state, powerLinear)
validPowerLinear = powerLinear(state.validFrequencyBinIndices, :);
validFrequencyBinCount = size(validPowerLinear, 1);
frameCount = size(validPowerLinear, 2);
displayRowCount = numel(state.displayFrequencyHz);

% 补零后可以一次 reshape 并沿每个显示行包含的 FFT bin 取最大值。
paddedFrequencyBinCount = state.frequencyBinsPerDisplayRow * displayRowCount;
paddedPowerLinear = zeros(paddedFrequencyBinCount, frameCount, 'single');
paddedPowerLinear(1:validFrequencyBinCount, :) = validPowerLinear;

powerByDisplayRow = reshape(paddedPowerLinear, state.frequencyBinsPerDisplayRow, displayRowCount, frameCount);
displayPowerLinear = reshape(max(powerByDisplayRow, [], 1), displayRowCount, frameCount);
end

function displayNoiseFloorDb = averageNoiseForDisplay(state, noiseFloorDb)
validNoiseFloorDb = noiseFloorDb(state.validFrequencyBinIndices, :);
hasFiniteNoise = isfinite(validNoiseFloorDb);
validNoiseFloorDb(~hasFiniteNoise) = 0;

validFrequencyBinCount = size(validNoiseFloorDb, 1);
frameCount = size(validNoiseFloorDb, 2);
displayRowCount = numel(state.displayFrequencyHz);
paddedFrequencyBinCount = state.frequencyBinsPerDisplayRow * displayRowCount;

paddedNoiseFloorDb = zeros(paddedFrequencyBinCount, frameCount, 'single');
paddedNoiseValueCount = zeros(paddedFrequencyBinCount, frameCount, 'single');
paddedNoiseFloorDb(1:validFrequencyBinCount, :) = validNoiseFloorDb;
paddedNoiseValueCount(1:validFrequencyBinCount, :) = single(hasFiniteNoise);

noiseFloorByDisplayRow = reshape(paddedNoiseFloorDb, state.frequencyBinsPerDisplayRow, displayRowCount, frameCount);
noiseValueCountByDisplayRow = reshape(paddedNoiseValueCount, state.frequencyBinsPerDisplayRow, displayRowCount, frameCount);

noiseFloorSumDb = reshape(sum(noiseFloorByDisplayRow, 1), displayRowCount, frameCount);
noiseValueCount = reshape(sum(noiseValueCountByDisplayRow, 1), displayRowCount, frameCount);

displayNoiseFloorDb = nan(displayRowCount, frameCount, 'single');
hasNoiseEstimate = noiseValueCount > 0;
displayNoiseFloorDb(hasNoiseEstimate) = noiseFloorSumDb(hasNoiseEstimate) ./ noiseValueCount(hasNoiseEstimate);
end

function displayPowerDifferenceDb = aggregatePowerDifferenceForDisplay(state, powerDifferenceDb)
validPowerDifferenceDb = powerDifferenceDb(state.validFrequencyBinIndices, :);
validPowerDifferenceDb(~isfinite(validPowerDifferenceDb)) = -inf;

validFrequencyBinCount = size(validPowerDifferenceDb, 1);
frameCount = size(validPowerDifferenceDb, 2);
displayRowCount = numel(state.displayFrequencyHz);
paddedFrequencyBinCount = state.frequencyBinsPerDisplayRow * displayRowCount;

% -Inf padding 不会改变每个显示行的最大功率差值。
paddedPowerDifferenceDb = -inf(paddedFrequencyBinCount, frameCount, 'single');
paddedPowerDifferenceDb(1:validFrequencyBinCount, :) = validPowerDifferenceDb;

powerDifferenceByDisplayRow = reshape(paddedPowerDifferenceDb, ...
    state.frequencyBinsPerDisplayRow, displayRowCount, frameCount);
displayPowerDifferenceDb = reshape(max(powerDifferenceByDisplayRow, [], 1), displayRowCount, frameCount);
end

function state = storePendingTimeBin(state)
% 将已凑满的一组 Frame 写入一个显示 time bin，并清空累计量。
timeBinIndex = state.writtenTimeBinCount + 1;

state.powerDb(:, timeBinIndex) = single(10 * log10(max(state.pendingPowerMaximumLinear, realmin('single'))));

hasNoiseEstimate = state.pendingNoiseValueCount > 0;
state.noiseFloorDb(hasNoiseEstimate, timeBinIndex) = state.pendingNoiseFloorSumDb(hasNoiseEstimate) ...
    ./ state.pendingNoiseValueCount(hasNoiseEstimate);

powerAboveNoiseDb = state.pendingPowerAboveNoiseMaximumDb;
powerAboveNoiseDb(~isfinite(powerAboveNoiseDb)) = NaN;
state.powerAboveNoiseDb(:, timeBinIndex) = powerAboveNoiseDb;

powerAboveCfarThresholdDb = state.pendingPowerAboveCfarThresholdMaximumDb;
powerAboveCfarThresholdDb(~isfinite(powerAboveCfarThresholdDb)) = NaN;
state.powerAboveCfarThresholdDb(:, timeBinIndex) = powerAboveCfarThresholdDb;
state.noiseModelReadinessRatio(timeBinIndex) = state.pendingReadinessRatioSum ...
    / state.pendingFrameCount;

state.timeSec(timeBinIndex) = state.pendingCenterTimeSumSec / state.pendingFrameCount;
state.sourceSampleStart(timeBinIndex) = state.pendingSourceSampleStart;
state.sourceSampleEnd(timeBinIndex) = state.pendingSourceSampleEnd;
state.writtenTimeBinCount = timeBinIndex;

displayRowCount = numel(state.displayFrequencyHz);
state.pendingPowerMaximumLinear = zeros(displayRowCount, 1, 'single');
state.pendingNoiseFloorSumDb = zeros(displayRowCount, 1, 'single');
state.pendingNoiseValueCount = zeros(displayRowCount, 1, 'single');
state.pendingPowerAboveNoiseMaximumDb = -inf(displayRowCount, 1, 'single');
state.pendingPowerAboveCfarThresholdMaximumDb = -inf(displayRowCount, 1, 'single');
state.pendingReadinessRatioSum = single(0);
state.pendingFrameCount = 0;
state.pendingCenterTimeSumSec = 0;
state.pendingSourceSampleStart = uint64(0);
state.pendingSourceSampleEnd = uint64(0);
end
