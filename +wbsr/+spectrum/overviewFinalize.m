function overview = overviewFinalize(state)
%OVERVIEWFINALIZE 写入最后一组 Frame，并返回有界的公开显示数据。

% 文件结束时最后一组可能不足 framesPerDisplayColumn，但仍包含有效
% Frame，必须写入 Overview，避免丢失录制末尾的信号。
if state.pendingFrameCount > 0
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
end

usedTimeBinIndices = 1:state.writtenTimeBinCount;

% 四个功率矩阵的行对应 rfFrequencyHz，列对应 timeSec。源样点范围仍使用
% 零基半开区间，可从显示列追溯到输入文件。
overview.captureId = state.captureId;
overview.sourcePath = state.sourcePath;
overview.sampleRateHz = state.sampleRateHz;
overview.centerFrequencyHz = state.centerFrequencyHz;
overview.analogBandwidthHz = state.analogBandwidthHz;
overview.timeSec = state.timeSec(usedTimeBinIndices);
overview.rfFrequencyHz = state.displayFrequencyHz;
overview.powerDb = state.powerDb(:, usedTimeBinIndices);
overview.noiseFloorDb = state.noiseFloorDb(:, usedTimeBinIndices);
overview.powerAboveNoiseDb = state.powerAboveNoiseDb(:, usedTimeBinIndices);
overview.powerAboveCfarThresholdDb = state.powerAboveCfarThresholdDb(:, usedTimeBinIndices);
overview.noiseModelReadinessRatio = state.noiseModelReadinessRatio(usedTimeBinIndices);
overview.sourceSampleStart = state.sourceSampleStart(usedTimeBinIndices);
overview.sourceSampleEnd = state.sourceSampleEnd(usedTimeBinIndices);
overview.nfft = state.nfft;
overview.overlapSamples = state.overlapSamples;
overview.hopSamples = state.hopSamples;
overview.inputFrameCount = state.inputFrameCount;
overview.aggregationMethod = 'maximum measured/above-noise/above-CFAR power; average noise floor';
end
