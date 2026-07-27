function result = runCoarseRegionSmoke()
%RUNCOARSEREGIONSMOKE 验证逐帧区域合并、坐标统计和批次一致性。

capture.centerFrequencyHz = 100e6;
stftState.sampleRateHz = 1e6;
stftState.nfft = 16;
frequencyBinSpacingHz = stftState.sampleRateHz / stftState.nfft;
stftState.frequencyOffsetHz = (-stftState.nfft / 2:stftState.nfft / 2 - 1)' * frequencyBinSpacingHz;

% maximumGapBinCount=1 应合并中间只有一个未检测 bin 的频率区域。
regionConfig.maximumGapBinCount = 1;

frameCount = 3;
spectrumFrames.powerLinear = 1e-9 * ones(stftState.nfft, frameCount, 'single');
spectrumFrames.sourceSampleStart = uint64([0, 8, 16]);
spectrumFrames.sourceSampleEnd = uint64([16, 24, 32]);
spectrumFrames.timeCenterSec = [7.5, 15.5, 23.5] / stftState.sampleRateHz;

cfarFrames.detectionMask = false(stftState.nfft, frameCount);
cfarFrames.detectionMask([3, 4, 6, 10], 1) = true;
cfarFrames.detectionMask([7, 8, 12, 14], 3) = true;
cfarFrames.thresholdPowerLinear = 1e-8 * ones(stftState.nfft, frameCount, 'single');
cfarFrames.powerAboveThresholdDb = -3 * ones(stftState.nfft, frameCount, 'single');
cfarFrames.powerAboveThresholdDb(cfarFrames.detectionMask) = 6;

% bin 13 模拟 DC 或带宽保护区。即使两侧都有检测，也不能跨越非 CUT
% 位置形成一个区域。
cfarFrames.thresholdPowerLinear(13, :) = NaN;
cfarFrames.powerAboveThresholdDb(13, :) = NaN;

signalPowerLinear = single([1e-6, 2e-6, 3e-6, 4e-6]);
spectrumFrames.powerLinear([3, 4, 6, 10], 1) = signalPowerLinear;
spectrumFrames.powerLinear([7, 8, 12, 14], 3) = signalPowerLinear;

singleCallState = wbsr.detection.coarseRegionInit(capture, stftState, regionConfig);
[singleCallState, singleCallOutput] = wbsr.detection.coarseRegionFeed(singleCallState, spectrumFrames, cfarFrames);

% 官方频率向闭运算和逐列连通域是当前 Region 的 Golden Reference。
referenceRegionMask = imclose(cfarFrames.detectionMask, ones(2, 1));
referenceRegionMask(~isfinite(cfarFrames.thresholdPowerLinear)) = false;
assert(isequal(singleCallOutput.regionMask, referenceRegionMask));

referenceRegionCountPerFrame = zeros(1, frameCount, 'uint32');
for frameIndex = 1:frameCount
    connectedRegions = bwconncomp(referenceRegionMask(:, frameIndex), 4);
    referenceRegionCountPerFrame(frameIndex) = uint32(connectedRegions.NumObjects);
end

assert(isequal(singleCallOutput.regionCountPerFrame, referenceRegionCountPerFrame));
assert(singleCallOutput.regionCount == 5);
assert(isequal(singleCallOutput.stftFrameIndex, uint64([1, 1, 3, 3, 3])));
assert(isequal(singleCallOutput.firstFrequencyBinIndex, uint32([3, 10, 7, 12, 14])));
assert(isequal(singleCallOutput.lastFrequencyBinIndex, uint32([6, 10, 8, 12, 14])));
assert(isequal(singleCallOutput.detectionBinCount, uint32([3, 1, 2, 1, 1])));
assert(isequal(singleCallOutput.spanBinCount, uint32([4, 1, 2, 1, 1])));
assert(all(singleCallOutput.upperRfFrequencyHz - singleCallOutput.lowerRfFrequencyHz == double(singleCallOutput.spanBinCount) * frequencyBinSpacingHz));
assert(singleCallOutput.peakRfFrequencyHz(1) == capture.centerFrequencyHz + stftState.frequencyOffsetHz(6));
assert(singleCallOutput.maximumPowerAboveCfarThresholdDb(1) == 6);
assert(singleCallState.processedFrameCount == frameCount);
assert(singleCallState.frameRegionCount == singleCallOutput.regionCount);
assert(singleCallState.maximumRegionCountPerFrame == 3);

% Region 没有跨 Frame 递推算法状态，因此改变 feed 批次不能改变结果。
firstFrameIndexGroup = 1;
secondFrameIndexGroup = 2:3;
[firstSpectrumFrames, firstCfarFrames] = selectFrames(spectrumFrames, cfarFrames, firstFrameIndexGroup);
[secondSpectrumFrames, secondCfarFrames] = selectFrames(spectrumFrames, cfarFrames, secondFrameIndexGroup);

splitCallState = wbsr.detection.coarseRegionInit(capture, stftState, regionConfig);
[splitCallState, firstGroupOutput] = wbsr.detection.coarseRegionFeed(splitCallState, firstSpectrumFrames, firstCfarFrames);
[splitCallState, secondGroupOutput] = wbsr.detection.coarseRegionFeed(splitCallState, secondSpectrumFrames, secondCfarFrames);

assert(isequal(singleCallOutput.regionMask, [firstGroupOutput.regionMask, secondGroupOutput.regionMask]));
assert(isequal(singleCallOutput.regionCountPerFrame, [firstGroupOutput.regionCountPerFrame, secondGroupOutput.regionCountPerFrame]));
assert(isequal(singleCallOutput.stftFrameIndex, [firstGroupOutput.stftFrameIndex, secondGroupOutput.stftFrameIndex]));
assert(isequal(singleCallOutput.sourceSampleStart, [firstGroupOutput.sourceSampleStart, secondGroupOutput.sourceSampleStart]));
assert(isequal(singleCallOutput.sourceSampleEnd, [firstGroupOutput.sourceSampleEnd, secondGroupOutput.sourceSampleEnd]));
assert(isequal(singleCallOutput.firstFrequencyBinIndex, [firstGroupOutput.firstFrequencyBinIndex, secondGroupOutput.firstFrequencyBinIndex]));
assert(isequal(singleCallOutput.lastFrequencyBinIndex, [firstGroupOutput.lastFrequencyBinIndex, secondGroupOutput.lastFrequencyBinIndex]));
assert(isequal(singleCallOutput.peakRfFrequencyHz, [firstGroupOutput.peakRfFrequencyHz, secondGroupOutput.peakRfFrequencyHz]));
assert(splitCallState.processedFrameCount == singleCallState.processedFrameCount);
assert(splitCallState.frameRegionCount == singleCallState.frameRegionCount);
assert(splitCallState.maximumRegionCountPerFrame == singleCallState.maximumRegionCountPerFrame);

result.passed = true;
result.frameCount = frameCount;
result.frameRegionCount = singleCallState.frameRegionCount;
result.maximumRegionCountPerFrame = singleCallState.maximumRegionCountPerFrame;
result.maximumGapBinCount = singleCallState.maximumGapBinCount;
end

function [selectedSpectrumFrames, selectedCfarFrames] = selectFrames(spectrumFrames, cfarFrames, frameIndices)
% 测试只改变 feed 边界，所有被选择 Frame 的数值和绝对坐标保持不变。
selectedSpectrumFrames.powerLinear = spectrumFrames.powerLinear(:, frameIndices);
selectedSpectrumFrames.sourceSampleStart = spectrumFrames.sourceSampleStart(frameIndices);
selectedSpectrumFrames.sourceSampleEnd = spectrumFrames.sourceSampleEnd(frameIndices);
selectedSpectrumFrames.timeCenterSec = spectrumFrames.timeCenterSec(frameIndices);
selectedCfarFrames.detectionMask = cfarFrames.detectionMask(:, frameIndices);
selectedCfarFrames.thresholdPowerLinear = cfarFrames.thresholdPowerLinear(:, frameIndices);
selectedCfarFrames.powerAboveThresholdDb = cfarFrames.powerAboveThresholdDb(:, frameIndices);
end
