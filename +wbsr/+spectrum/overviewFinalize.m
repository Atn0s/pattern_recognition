function overview = overviewFinalize(state)
%OVERVIEWFINALIZE 写入最后一组 Frame，并返回有界的公开显示数据。

% 文件结束时最后一组可能不足 framesPerDisplayColumn，但仍包含有效
% Frame，必须写入 Overview，避免丢失录制末尾的信号。
if state.pendingFrameCount > 0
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
end

usedTimeBinIndices = 1:state.writtenTimeBinCount;

% 两个功率矩阵和 Region mask 的行对应 rfFrequencyHz，列对应 timeSec。
% 源样点范围仍使用零基半开区间，可从显示列追溯到输入文件。
overview.captureId = state.captureId;
overview.sourcePath = state.sourcePath;
overview.sampleRateHz = state.sampleRateHz;
overview.centerFrequencyHz = state.centerFrequencyHz;
overview.analogBandwidthHz = state.analogBandwidthHz;
overview.timeSec = state.timeSec(usedTimeBinIndices);
overview.rfFrequencyHz = state.displayFrequencyHz;
overview.powerDb = state.powerDb(:, usedTimeBinIndices);
overview.powerAboveCfarThresholdDb = state.powerAboveCfarThresholdDb(:, usedTimeBinIndices);
overview.frameRegionMask = state.frameRegionMask(:, usedTimeBinIndices);
overview.sourceSampleStart = state.sourceSampleStart(usedTimeBinIndices);
overview.sourceSampleEnd = state.sourceSampleEnd(usedTimeBinIndices);
overview.nfft = state.nfft;
overview.overlapSamples = state.overlapSamples;
overview.hopSamples = state.hopSamples;
overview.inputFrameCount = state.inputFrameCount;
overview.frameRegionCount = state.frameRegionCount;
overview.maximumRegionCountPerFrame = state.maximumRegionCountPerFrame;
overview.aggregationMethod = 'maximum measured/above-CFAR power; any frame region';
end
