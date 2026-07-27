function result = runCoarseTrackerSmoke()
%RUNCOARSETRACKERSMOKE 验证 TDMA 空档桥接、毛刺拒绝、超时和批次一致性。

capture.centerFrequencyHz = 100e6;
capture.sampleRateHz = 1e6;

% 合成测试每个 STFT Frame 推进 1 ms，便于直接核对秒级 Tracker 参数。
stftState.nfft = 1000;
stftState.hopSamples = 1000;

trackerConfig.associationFrequencyToleranceHz = 15e3;
trackerConfig.tentativeMaximumInactiveTimeSec = 2e-3;
trackerConfig.qualifiedMaximumInactiveTimeSec = 80e-3;
trackerConfig.qualificationMinimumActiveTimeSec = 2e-3;

[spectrumFrames, regionFrames] = makeSyntheticTdmaRegions(capture, stftState);

singleCallState = wbsr.tracking.coarseTrackerInit(capture, stftState, trackerConfig);
[singleCallState, singleCallOutput] = wbsr.tracking.coarseTrackerFeed(singleCallState, spectrumFrames, regionFrames);
[singleCallState, singleCallCatalog] = wbsr.tracking.coarseTrackerFlush(singleCallState);

firstBurstTrackId = singleCallOutput.regionTrackId(regionFrames.stftFrameIndex == 1);
secondBurstTrackId = singleCallOutput.regionTrackId(regionFrames.stftFrameIndex == 40);
lateBurstTrackId = singleCallOutput.regionTrackId(regionFrames.stftFrameIndex == 150);

% 30 ms TDMA 空档小于 qualified coasting，因此前两个 burst 属于同一轨迹。
assert(firstBurstTrackId(1) == secondBurstTrackId(1));

% 超过 80 ms 后同频再次出现必须新建轨迹，不能无限合并整段录制。
assert(firstBurstTrackId(1) ~= lateBurstTrackId(1));
assert(singleCallCatalog.totalTrackCount == 4);
assert(singleCallCatalog.qualifiedTrackCount == 3);
assert(singleCallCatalog.rejectedTrackCount == 1);
assert(singleCallCatalog.maximumActiveTrackCount == 3);

mainTrack = singleCallCatalog.qualifiedTracks([singleCallCatalog.qualifiedTracks.trackId] == firstBurstTrackId(1));
lateTrack = singleCallCatalog.qualifiedTracks([singleCallCatalog.qualifiedTracks.trackId] == lateBurstTrackId(1));
assert(mainTrack.detectionFrameCount == 21);
assert(abs(mainTrack.activeTimeSec - 0.021) < 1e-12);
assert(numel(mainTrack.activitySourceSampleStart) == 2);
assert(isequal(mainTrack.activitySourceSampleStart, uint64([0, 39000])));
assert(isequal(mainTrack.activitySourceSampleEnd, uint64([10000, 50000])));
assert(strcmp(mainTrack.closeReason, 'inactivity'));
assert(strcmp(lateTrack.closeReason, 'end_of_input'));

% 将同一 Frame 序列拆成两个 feed，官方分配和所有轨迹字段必须不变。
[firstSpectrumFrames, firstRegionFrames] = selectFrames(spectrumFrames, regionFrames, 1:73);
[secondSpectrumFrames, secondRegionFrames] = selectFrames(spectrumFrames, regionFrames, 74:200);

splitCallState = wbsr.tracking.coarseTrackerInit(capture, stftState, trackerConfig);
[splitCallState, firstGroupOutput] = wbsr.tracking.coarseTrackerFeed(splitCallState, firstSpectrumFrames, firstRegionFrames);
[splitCallState, secondGroupOutput] = wbsr.tracking.coarseTrackerFeed(splitCallState, secondSpectrumFrames, secondRegionFrames);
[splitCallState, splitCallCatalog] = wbsr.tracking.coarseTrackerFlush(splitCallState);

assert(isequal(singleCallOutput.regionTrackId, [firstGroupOutput.regionTrackId, secondGroupOutput.regionTrackId]));
assert(isequaln(singleCallCatalog, splitCallCatalog));
assert(singleCallState.processedFrameCount == splitCallState.processedFrameCount);

result.passed = true;
result.totalTrackCount = singleCallCatalog.totalTrackCount;
result.qualifiedTrackCount = singleCallCatalog.qualifiedTrackCount;
result.rejectedTrackCount = singleCallCatalog.rejectedTrackCount;
result.mainTrackActivityIntervalCount = numel(mainTrack.activitySourceSampleStart);
end

function [spectrumFrames, regionFrames] = makeSyntheticTdmaRegions(capture, stftState)
frameCount = 200;
frameIndices = 1:frameCount;
sourceSampleStart = uint64((frameIndices - 1) * stftState.hopSamples);

spectrumFrames.sourceSampleStart = sourceSampleStart;
spectrumFrames.sourceSampleEnd = sourceSampleStart + uint64(stftState.nfft);
spectrumFrames.timeCenterSec = (double(sourceSampleStart) + (stftState.nfft - 1) / 2) / capture.sampleRateHz;

% 每个 cell 保存该 Frame 中各 Region 的绝对 RF 中心。主信号两个 burst
% 相隔 30 ms，随后在超过 coasting 后再次出现；另有一个稳定邻频和一个毛刺。
regionFrequencyHzByFrame = cell(1, frameCount);
mainBurstFrames = [1:10, 40:50];
mainFrequencyJitterHz = [-5e3, 0, 5e3];

for detectionIndex = 1:numel(mainBurstFrames)
    frameIndex = mainBurstFrames(detectionIndex);
    jitterIndex = mod(detectionIndex - 1, numel(mainFrequencyJitterHz)) + 1;
    regionFrequencyHzByFrame{frameIndex}(end + 1) = 100.100e6 + mainFrequencyJitterHz(jitterIndex);
end

for frameIndex = 5:8
    regionFrequencyHzByFrame{frameIndex}(end + 1) = 100.200e6;
end

regionFrequencyHzByFrame{20}(end + 1) = 100.300e6;

for frameIndex = 150:154
    regionFrequencyHzByFrame{frameIndex}(end + 1) = 100.100e6;
end

regionFrames.regionCountPerFrame = zeros(1, frameCount, 'uint32');
regionFrames.stftFrameIndex = zeros(1, 0, 'uint64');
regionFrames.sourceSampleStart = zeros(1, 0, 'uint64');
regionFrames.sourceSampleEnd = zeros(1, 0, 'uint64');
regionFrames.timeCenterSec = zeros(1, 0);
regionFrames.lowerRfFrequencyHz = zeros(1, 0);
regionFrames.upperRfFrequencyHz = zeros(1, 0);
regionFrames.centerRfFrequencyHz = zeros(1, 0);
regionFrames.peakPowerDbPerHz = zeros(1, 0, 'single');
regionFrames.maximumPowerAboveCfarThresholdDb = zeros(1, 0, 'single');

for frameIndex = 1:frameCount
    frameRegionFrequencyHz = sort(regionFrequencyHzByFrame{frameIndex});
    frameRegionCount = numel(frameRegionFrequencyHz);
    regionFrames.regionCountPerFrame(frameIndex) = uint32(frameRegionCount);

    for frameRegionIndex = 1:frameRegionCount
        centerRfFrequencyHz = frameRegionFrequencyHz(frameRegionIndex);
        regionFrames.stftFrameIndex(end + 1) = uint64(frameIndex);
        regionFrames.sourceSampleStart(end + 1) = spectrumFrames.sourceSampleStart(frameIndex);
        regionFrames.sourceSampleEnd(end + 1) = spectrumFrames.sourceSampleEnd(frameIndex);
        regionFrames.timeCenterSec(end + 1) = spectrumFrames.timeCenterSec(frameIndex);
        regionFrames.lowerRfFrequencyHz(end + 1) = centerRfFrequencyHz - 7.5e3;
        regionFrames.upperRfFrequencyHz(end + 1) = centerRfFrequencyHz + 7.5e3;
        regionFrames.centerRfFrequencyHz(end + 1) = centerRfFrequencyHz;
        regionFrames.peakPowerDbPerHz(end + 1) = single(-70);
        regionFrames.maximumPowerAboveCfarThresholdDb(end + 1) = single(8);
    end
end

regionFrames.regionCount = uint32(numel(regionFrames.stftFrameIndex));
end

function [selectedSpectrumFrames, selectedRegionFrames] = selectFrames(spectrumFrames, regionFrames, frameIndices)
selectedSpectrumFrames.sourceSampleStart = spectrumFrames.sourceSampleStart(frameIndices);
selectedSpectrumFrames.sourceSampleEnd = spectrumFrames.sourceSampleEnd(frameIndices);
selectedSpectrumFrames.timeCenterSec = spectrumFrames.timeCenterSec(frameIndices);

firstFrameIndex = frameIndices(1);
lastFrameIndex = frameIndices(end);
selectedRegionMask = regionFrames.stftFrameIndex >= firstFrameIndex & regionFrames.stftFrameIndex <= lastFrameIndex;

selectedRegionFrames.regionCountPerFrame = regionFrames.regionCountPerFrame(frameIndices);
selectedRegionFrames.stftFrameIndex = regionFrames.stftFrameIndex(selectedRegionMask);
selectedRegionFrames.sourceSampleStart = regionFrames.sourceSampleStart(selectedRegionMask);
selectedRegionFrames.sourceSampleEnd = regionFrames.sourceSampleEnd(selectedRegionMask);
selectedRegionFrames.timeCenterSec = regionFrames.timeCenterSec(selectedRegionMask);
selectedRegionFrames.lowerRfFrequencyHz = regionFrames.lowerRfFrequencyHz(selectedRegionMask);
selectedRegionFrames.upperRfFrequencyHz = regionFrames.upperRfFrequencyHz(selectedRegionMask);
selectedRegionFrames.centerRfFrequencyHz = regionFrames.centerRfFrequencyHz(selectedRegionMask);
selectedRegionFrames.peakPowerDbPerHz = regionFrames.peakPowerDbPerHz(selectedRegionMask);
selectedRegionFrames.maximumPowerAboveCfarThresholdDb = regionFrames.maximumPowerAboveCfarThresholdDb(selectedRegionMask);
selectedRegionFrames.regionCount = uint32(nnz(selectedRegionMask));
end
