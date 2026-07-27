function [state, trackFrames] = coarseTrackerFeed(state, spectrumFrames, regionFrames)
%COARSETRACKERFEED 按时间顺序把本批 Region 关联到粗轨迹。
%
% regionTrackId 与 regionFrames 中的一维 Region 数组逐项对应。Tracker
% 状态跨 feed 保留，因此改变 I/O Chunk 大小不能改变轨迹身份。

frameCount = numel(spectrumFrames.timeCenterSec);
regionCount = double(regionFrames.regionCount);

trackFrames.regionTrackId = zeros(1, regionCount, 'uint64');
trackFrames.activeTrackCountPerFrame = zeros(1, frameCount, 'uint32');
trackFrames.qualifiedTrackCountPerFrame = zeros(1, frameCount, 'uint32');

if frameCount == 0
    return;
end

firstRegionIndex = 1;

for frameIndex = 1:frameCount
    currentTimeSec = spectrumFrames.timeCenterSec(frameIndex);
    state = closeExpiredTracks(state, currentTimeSec);

    currentRegionCount = double(regionFrames.regionCountPerFrame(frameIndex));
    currentRegionIndices = firstRegionIndex:(firstRegionIndex + currentRegionCount - 1);

    if currentRegionCount > 0
        [state, assignedTrackIds] = associateFrameRegions(state, regionFrames, currentRegionIndices);
        trackFrames.regionTrackId(currentRegionIndices) = assignedTrackIds;
    end

    firstRegionIndex = firstRegionIndex + currentRegionCount;
    trackFrames.activeTrackCountPerFrame(frameIndex) = uint32(numel(state.activeTracks));
    if ~isempty(state.activeTracks)
        trackFrames.qualifiedTrackCountPerFrame(frameIndex) = uint32(nnz([state.activeTracks.wasQualified]));
    end
    state.maximumActiveTrackCount = max(state.maximumActiveTrackCount, trackFrames.activeTrackCountPerFrame(frameIndex));
end

state.processedFrameCount = state.processedFrameCount + uint64(frameCount);
end

function state = closeExpiredTracks(state, currentTimeSec)
% 未确认轨迹快速过期以抑制毛刺；已确认轨迹使用更长 coasting 跨越 TDMA 空档。
activeTrackCount = numel(state.activeTracks);
keepTrack = true(1, activeTrackCount);

for activeTrackIndex = 1:activeTrackCount
    track = state.activeTracks(activeTrackIndex);

    if track.wasQualified
        maximumInactiveTimeSec = state.qualifiedMaximumInactiveTimeSec;
    else
        maximumInactiveTimeSec = state.tentativeMaximumInactiveTimeSec;
    end

    if currentTimeSec - track.lastDetectionTimeSec > maximumInactiveTimeSec
        state = wbsr.tracking.coarseTrackerFinish(state, track, 'inactivity');
        keepTrack(activeTrackIndex) = false;
    end
end

state.activeTracks = state.activeTracks(keepTrack);
end

function [state, assignedTrackIds] = associateFrameRegions(state, regionFrames, regionIndices)
currentRegionCount = numel(regionIndices);
activeTrackCount = numel(state.activeTracks);
assignedTrackIds = zeros(1, currentRegionCount, 'uint64');

if activeTrackCount == 0
    unassignedRegionPositions = uint32(1:currentRegionCount);
    assignments = zeros(0, 2, 'uint32');
else
    assignmentCost = buildAssignmentCost(state, regionFrames, regionIndices);

    % 官方 Hungarian 分配保证同一 Frame 中一个 Region 只属于一条轨迹，
    % 一条轨迹也不会同时吞并两个不同频率区域。
    [assignments, ~, unassignedRegionPositions] = assignDetectionsToTracks(assignmentCost, 1);
end

for assignmentIndex = 1:size(assignments, 1)
    activeTrackIndex = double(assignments(assignmentIndex, 1));
    regionPosition = double(assignments(assignmentIndex, 2));
    regionIndex = regionIndices(regionPosition);

    state.activeTracks(activeTrackIndex) = updateTrack(state, state.activeTracks(activeTrackIndex), regionFrames, regionIndex);
    assignedTrackIds(regionPosition) = state.activeTracks(activeTrackIndex).trackId;
end

for unassignedIndex = 1:numel(unassignedRegionPositions)
    regionPosition = double(unassignedRegionPositions(unassignedIndex));
    regionIndex = regionIndices(regionPosition);
    newTrack = startTrack(state, regionFrames, regionIndex);

    state.activeTracks(end + 1) = newTrack;
    state.nextTrackId = state.nextTrackId + uint64(1);
    state.createdTrackCount = state.createdTrackCount + uint64(1);
    assignedTrackIds(regionPosition) = newTrack.trackId;
end
end

function assignmentCost = buildAssignmentCost(state, regionFrames, regionIndices)
activeTrackCount = numel(state.activeTracks);
currentRegionCount = numel(regionIndices);
assignmentCost = inf(activeTrackCount, currentRegionCount);

for activeTrackIndex = 1:activeTrackCount
    trackFrequencyHz = state.activeTracks(activeTrackIndex).estimatedRfFrequencyHz;
    frequencyDistanceHz = abs(regionFrames.centerRfFrequencyHz(regionIndices) - trackFrequencyHz);
    allowedRegionPositions = frequencyDistanceHz <= state.associationFrequencyToleranceHz;
    assignmentCost(activeTrackIndex, allowedRegionPositions) = ...
        frequencyDistanceHz(allowedRegionPositions) / state.associationFrequencyToleranceHz;
end
end

function track = startTrack(state, regionFrames, regionIndex)
% Track 的频率边界是历次 Region 边界的运行平均，不是最终占用带宽。
track.trackId = state.nextTrackId;
track.status = 'TENTATIVE';
track.wasQualified = false;
track.firstSourceSampleStart = regionFrames.sourceSampleStart(regionIndex);
track.lastSourceSampleEnd = regionFrames.sourceSampleEnd(regionIndex);
track.firstDetectionTimeSec = regionFrames.timeCenterSec(regionIndex);
track.lastDetectionTimeSec = regionFrames.timeCenterSec(regionIndex);
track.firstStftFrameIndex = regionFrames.stftFrameIndex(regionIndex);
track.lastStftFrameIndex = regionFrames.stftFrameIndex(regionIndex);
track.estimatedRfFrequencyHz = regionFrames.centerRfFrequencyHz(regionIndex);
track.averageLowerRfFrequencyHz = regionFrames.lowerRfFrequencyHz(regionIndex);
track.averageUpperRfFrequencyHz = regionFrames.upperRfFrequencyHz(regionIndex);
track.detectionFrameCount = uint32(1);
track.activeTimeSec = state.frameHopSec;
track.maximumPeakPowerDbPerHz = regionFrames.peakPowerDbPerHz(regionIndex);
track.maximumPowerAboveCfarThresholdDb = regionFrames.maximumPowerAboveCfarThresholdDb(regionIndex);
track.activitySourceSampleStart = regionFrames.sourceSampleStart(regionIndex);
track.activitySourceSampleEnd = regionFrames.sourceSampleEnd(regionIndex);
track.closeReason = '';

track = qualifyTrackIfReady(state, track);
end

function track = updateTrack(state, track, regionFrames, regionIndex)
newDetectionFrameCount = double(track.detectionFrameCount) + 1;
frequencyUpdateWeight = 1 / newDetectionFrameCount;

% 载波在粗频谱上应近似静止，运行平均可以减小 Region 边缘随 CFAR
% 起伏造成的单 bin 抖动，又不引入不必要的运动模型。
track.estimatedRfFrequencyHz = track.estimatedRfFrequencyHz + frequencyUpdateWeight * ...
    (regionFrames.centerRfFrequencyHz(regionIndex) - track.estimatedRfFrequencyHz);
track.averageLowerRfFrequencyHz = track.averageLowerRfFrequencyHz + frequencyUpdateWeight * ...
    (regionFrames.lowerRfFrequencyHz(regionIndex) - track.averageLowerRfFrequencyHz);
track.averageUpperRfFrequencyHz = track.averageUpperRfFrequencyHz + frequencyUpdateWeight * ...
    (regionFrames.upperRfFrequencyHz(regionIndex) - track.averageUpperRfFrequencyHz);

track.lastSourceSampleEnd = regionFrames.sourceSampleEnd(regionIndex);
track.lastDetectionTimeSec = regionFrames.timeCenterSec(regionIndex);
track.lastStftFrameIndex = regionFrames.stftFrameIndex(regionIndex);
track.detectionFrameCount = uint32(newDetectionFrameCount);
track.activeTimeSec = newDetectionFrameCount * state.frameHopSec;
track.maximumPeakPowerDbPerHz = max(track.maximumPeakPowerDbPerHz, regionFrames.peakPowerDbPerHz(regionIndex));
track.maximumPowerAboveCfarThresholdDb = max(track.maximumPowerAboveCfarThresholdDb, ...
    regionFrames.maximumPowerAboveCfarThresholdDb(regionIndex));

% 连续或重叠的 STFT Frame 合并为一个活动区间；TDMA 空档保留为两个
% 区间，但仍属于同一条已确认轨迹。
if regionFrames.sourceSampleStart(regionIndex) <= track.activitySourceSampleEnd(end)
    track.activitySourceSampleEnd(end) = max(track.activitySourceSampleEnd(end), regionFrames.sourceSampleEnd(regionIndex));
else
    track.activitySourceSampleStart(end + 1) = regionFrames.sourceSampleStart(regionIndex);
    track.activitySourceSampleEnd(end + 1) = regionFrames.sourceSampleEnd(regionIndex);
end

track = qualifyTrackIfReady(state, track);
end

function track = qualifyTrackIfReady(state, track)
if ~track.wasQualified && track.detectionFrameCount >= state.qualificationMinimumDetectionFrameCount
    track.wasQualified = true;
    track.status = 'QUALIFIED';
end
end
