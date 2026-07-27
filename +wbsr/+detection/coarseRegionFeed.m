function [state, regionFrames] = coarseRegionFeed(state, spectrumFrames, cfarFrames)
%COARSEREGIONFEED 将每个 STFT Frame 内相邻的 CFAR 单元合并为频率区域。
%
% regionMask 的行是 frequency bin，列是本次 feed 的 STFT Frame。
% 其余同长度数组的每个元素描述一个 Frame 内区域；区域时间范围沿用
% 对应 STFT Frame 的零基半开源样点区间 [sourceSampleStart, sourceSampleEnd)。

frequencyBinCount = size(cfarFrames.detectionMask, 1);
frameCount = size(cfarFrames.detectionMask, 2);
maximumRegionCount = nnz(cfarFrames.detectionMask);

% 一个 CFAR 检测单元最多形成一个区域，因此检测单元总数是安全的本批
% 预分配上限。数组最终会裁剪到实际 regionCount。
regionFrames.regionMask = false(frequencyBinCount, frameCount);
regionFrames.regionCountPerFrame = zeros(1, frameCount, 'uint32');
regionFrames.stftFrameIndex = zeros(1, maximumRegionCount, 'uint64');
regionFrames.sourceSampleStart = zeros(1, maximumRegionCount, 'uint64');
regionFrames.sourceSampleEnd = zeros(1, maximumRegionCount, 'uint64');
regionFrames.timeCenterSec = zeros(1, maximumRegionCount);
regionFrames.firstFrequencyBinIndex = zeros(1, maximumRegionCount, 'uint32');
regionFrames.lastFrequencyBinIndex = zeros(1, maximumRegionCount, 'uint32');
regionFrames.detectionBinCount = zeros(1, maximumRegionCount, 'uint32');
regionFrames.spanBinCount = zeros(1, maximumRegionCount, 'uint32');
regionFrames.lowerRfFrequencyHz = zeros(1, maximumRegionCount);
regionFrames.upperRfFrequencyHz = zeros(1, maximumRegionCount);
regionFrames.centerRfFrequencyHz = zeros(1, maximumRegionCount);
regionFrames.peakRfFrequencyHz = zeros(1, maximumRegionCount);
regionFrames.peakPowerDbPerHz = zeros(1, maximumRegionCount, 'single');
regionFrames.maximumPowerAboveCfarThresholdDb = zeros(1, maximumRegionCount, 'single');
regionFrames.regionCount = uint32(0);

if frameCount == 0
    return;
end

% 竖直结构元素只沿频率方向闭合短缺口，不会把相邻 Frame 连接起来。
% 这是 Region 与 Tracker 的明确边界。非 CUT 位置随后恢复为 false，
% 防止跨越 DC 或模拟带宽保护区。
frequencyClosingNeighborhood = ones(state.maximumGapBinCount + 1, 1);
regionFrames.regionMask = imclose(cfarFrames.detectionMask, frequencyClosingNeighborhood);
regionFrames.regionMask(~isfinite(cfarFrames.thresholdPowerLinear)) = false;

regionCount = 0;

for frameIndex = 1:frameCount
    % 对 nfft x 1 列向量使用 4 连通时，官方 bwconncomp 只合并连续
    % frequency bin。PixelIdxList 中的线性索引就是该列的频率 bin 索引。
    connectedRegions = bwconncomp(regionFrames.regionMask(:, frameIndex), 4);
    regionFrames.regionCountPerFrame(frameIndex) = uint32(connectedRegions.NumObjects);

    for frameRegionIndex = 1:connectedRegions.NumObjects
        regionCount = regionCount + 1;
        regionFrequencyBinIndices = connectedRegions.PixelIdxList{frameRegionIndex};
        firstFrequencyBinIndex = regionFrequencyBinIndices(1);
        lastFrequencyBinIndex = regionFrequencyBinIndices(end);

        measuredRegionPowerLinear = spectrumFrames.powerLinear(regionFrequencyBinIndices, frameIndex);
        [peakPowerLinear, peakPositionInRegion] = max(measuredRegionPowerLinear);
        peakFrequencyBinIndex = regionFrequencyBinIndices(peakPositionInRegion);

        lowerRfFrequencyHz = state.rfFrequencyHz(firstFrequencyBinIndex) - state.frequencyBinSpacingHz / 2;
        upperRfFrequencyHz = state.rfFrequencyHz(lastFrequencyBinIndex) + state.frequencyBinSpacingHz / 2;

        regionFrames.stftFrameIndex(regionCount) = state.processedFrameCount + uint64(frameIndex);
        regionFrames.sourceSampleStart(regionCount) = spectrumFrames.sourceSampleStart(frameIndex);
        regionFrames.sourceSampleEnd(regionCount) = spectrumFrames.sourceSampleEnd(frameIndex);
        regionFrames.timeCenterSec(regionCount) = spectrumFrames.timeCenterSec(frameIndex);
        regionFrames.firstFrequencyBinIndex(regionCount) = uint32(firstFrequencyBinIndex);
        regionFrames.lastFrequencyBinIndex(regionCount) = uint32(lastFrequencyBinIndex);
        regionFrames.detectionBinCount(regionCount) = uint32(nnz(cfarFrames.detectionMask(regionFrequencyBinIndices, frameIndex)));
        regionFrames.spanBinCount(regionCount) = uint32(numel(regionFrequencyBinIndices));
        regionFrames.lowerRfFrequencyHz(regionCount) = lowerRfFrequencyHz;
        regionFrames.upperRfFrequencyHz(regionCount) = upperRfFrequencyHz;
        regionFrames.centerRfFrequencyHz(regionCount) = (lowerRfFrequencyHz + upperRfFrequencyHz) / 2;
        regionFrames.peakRfFrequencyHz(regionCount) = state.rfFrequencyHz(peakFrequencyBinIndex);
        regionFrames.peakPowerDbPerHz(regionCount) = pow2db(max(peakPowerLinear, realmin('single')));
        regionFrames.maximumPowerAboveCfarThresholdDb(regionCount) = max(cfarFrames.powerAboveThresholdDb(regionFrequencyBinIndices, frameIndex), [], 'omitnan');
    end
end

% 只公开实际区域，避免下游把预分配尾部误认为合法的零频率区域。
usedRegionIndices = 1:regionCount;
regionFrames.stftFrameIndex = regionFrames.stftFrameIndex(usedRegionIndices);
regionFrames.sourceSampleStart = regionFrames.sourceSampleStart(usedRegionIndices);
regionFrames.sourceSampleEnd = regionFrames.sourceSampleEnd(usedRegionIndices);
regionFrames.timeCenterSec = regionFrames.timeCenterSec(usedRegionIndices);
regionFrames.firstFrequencyBinIndex = regionFrames.firstFrequencyBinIndex(usedRegionIndices);
regionFrames.lastFrequencyBinIndex = regionFrames.lastFrequencyBinIndex(usedRegionIndices);
regionFrames.detectionBinCount = regionFrames.detectionBinCount(usedRegionIndices);
regionFrames.spanBinCount = regionFrames.spanBinCount(usedRegionIndices);
regionFrames.lowerRfFrequencyHz = regionFrames.lowerRfFrequencyHz(usedRegionIndices);
regionFrames.upperRfFrequencyHz = regionFrames.upperRfFrequencyHz(usedRegionIndices);
regionFrames.centerRfFrequencyHz = regionFrames.centerRfFrequencyHz(usedRegionIndices);
regionFrames.peakRfFrequencyHz = regionFrames.peakRfFrequencyHz(usedRegionIndices);
regionFrames.peakPowerDbPerHz = regionFrames.peakPowerDbPerHz(usedRegionIndices);
regionFrames.maximumPowerAboveCfarThresholdDb = regionFrames.maximumPowerAboveCfarThresholdDb(usedRegionIndices);
regionFrames.regionCount = uint32(regionCount);

state.processedFrameCount = state.processedFrameCount + uint64(frameCount);
state.frameRegionCount = state.frameRegionCount + uint64(regionCount);
state.maximumRegionCountPerFrame = max(state.maximumRegionCountPerFrame, max(regionFrames.regionCountPerFrame));
end
