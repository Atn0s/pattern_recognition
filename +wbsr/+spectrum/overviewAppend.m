function state = overviewAppend(state, spectrumFrames, cfarFrames, regionFrames)
%OVERVIEWAPPEND 将新频谱 Frame 合并到有界显示摘要中。
%
% spectrumFrames、cfarFrames 和 regionFrames 的列一一对应。这里的
% 频率和时间合并只影响绘图，不反馈给检测算法。

frameCount = size(spectrumFrames.powerLinear, 2);
if frameCount == 0
    return;
end

displayPowerLinear = aggregatePowerForDisplay(state, spectrumFrames.powerLinear);
displayPowerAboveCfarThresholdDb = aggregatePowerDifferenceForDisplay(state, cfarFrames.powerAboveThresholdDb);
displayFrameRegionMask = aggregateMaskForDisplay(state, regionFrames.regionMask);

state.frameRegionCount = state.frameRegionCount + uint64(regionFrames.regionCount);
state.maximumRegionCountPerFrame = max(state.maximumRegionCountPerFrame, max(regionFrames.regionCountPerFrame));

for frameIndex = 1:frameCount
    if state.pendingFrameCount == 0
        state.pendingSourceSampleStart = spectrumFrames.sourceSampleStart(frameIndex);
    end

    % 功率和 CFAR 门限余量取最大值，避免短时窄带信号在显示降采样时消失。
    state.pendingPowerMaximumLinear = max(state.pendingPowerMaximumLinear, displayPowerLinear(:, frameIndex));
    state.pendingPowerAboveCfarThresholdMaximumDb = max(state.pendingPowerAboveCfarThresholdMaximumDb, ...
        displayPowerAboveCfarThresholdDb(:, frameIndex));
    state.pendingFrameRegionMask = state.pendingFrameRegionMask | displayFrameRegionMask(:, frameIndex);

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

function displayMask = aggregateMaskForDisplay(state, frequencyBinMask)
validMask = frequencyBinMask(state.validFrequencyBinIndices, :);
validFrequencyBinCount = size(validMask, 1);
frameCount = size(validMask, 2);
displayRowCount = numel(state.displayFrequencyHz);
paddedFrequencyBinCount = state.frequencyBinsPerDisplayRow * displayRowCount;

% false padding 不会产生额外 Region；同一显示行中任意原始 bin 被占用
% 时，该显示位置就保留 Region 标记。
paddedMask = false(paddedFrequencyBinCount, frameCount);
paddedMask(1:validFrequencyBinCount, :) = validMask;
maskByDisplayRow = reshape(paddedMask, state.frequencyBinsPerDisplayRow, displayRowCount, frameCount);
displayMask = reshape(any(maskByDisplayRow, 1), displayRowCount, frameCount);
end

function state = storePendingTimeBin(state)
% 将已凑满的一组 Frame 写入一个显示 time bin，并清空累计量。
timeBinIndex = state.writtenTimeBinCount + 1;

state.powerDb(:, timeBinIndex) = single(10 * log10(max(state.pendingPowerMaximumLinear, realmin('single'))));

powerAboveCfarThresholdDb = state.pendingPowerAboveCfarThresholdMaximumDb;
powerAboveCfarThresholdDb(~isfinite(powerAboveCfarThresholdDb)) = NaN;
state.powerAboveCfarThresholdDb(:, timeBinIndex) = powerAboveCfarThresholdDb;
state.frameRegionMask(:, timeBinIndex) = state.pendingFrameRegionMask;

state.timeSec(timeBinIndex) = state.pendingCenterTimeSumSec / state.pendingFrameCount;
state.sourceSampleStart(timeBinIndex) = state.pendingSourceSampleStart;
state.sourceSampleEnd(timeBinIndex) = state.pendingSourceSampleEnd;
state.writtenTimeBinCount = timeBinIndex;

displayRowCount = numel(state.displayFrequencyHz);
state.pendingPowerMaximumLinear = zeros(displayRowCount, 1, 'single');
state.pendingPowerAboveCfarThresholdMaximumDb = -inf(displayRowCount, 1, 'single');
state.pendingFrameRegionMask = false(displayRowCount, 1);
state.pendingFrameCount = 0;
state.pendingCenterTimeSumSec = 0;
state.pendingSourceSampleStart = uint64(0);
state.pendingSourceSampleEnd = uint64(0);
end
