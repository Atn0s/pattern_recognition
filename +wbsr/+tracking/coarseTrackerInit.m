function state = coarseTrackerInit(capture, stftState, trackerConfig)
%COARSETRACKERINIT 建立跨 STFT Frame 关联 Region 的增量状态。
%
% Tracker 只根据绝对 RF 频率和检测时间维护粗轨迹。它不判断制式，
% 也不把同频 TDMA 空档解释为信号结束。

frameHopSec = stftState.hopSamples / capture.sampleRateHz;

% 资格时间换算为 Frame 数后，修改采样率或 overlap 不会改变秒级语义。
qualificationMinimumDetectionFrameCount = ceil(trackerConfig.qualificationMinimumActiveTimeSec / frameHopSec);

state.sampleRateHz = capture.sampleRateHz;
state.frameHopSec = frameHopSec;
state.associationFrequencyToleranceHz = trackerConfig.associationFrequencyToleranceHz;
state.tentativeMaximumInactiveTimeSec = trackerConfig.tentativeMaximumInactiveTimeSec;
state.qualifiedMaximumInactiveTimeSec = trackerConfig.qualifiedMaximumInactiveTimeSec;
state.qualificationMinimumActiveTimeSec = trackerConfig.qualificationMinimumActiveTimeSec;
state.qualificationMinimumDetectionFrameCount = qualificationMinimumDetectionFrameCount;
state.assignmentMethod = 'assignDetectionsToTracks';

% activeTracks 只保留仍可能与后续 Region 关联的状态。已确认并结束的
% 轨迹进入 completedQualifiedTracks；未确认毛刺只累计数量，不长期保存。
state.activeTracks = emptyTrackArray();
state.completedQualifiedTracks = emptyTrackArray();
state.nextTrackId = uint64(1);
state.processedFrameCount = uint64(0);
state.createdTrackCount = uint64(0);
state.rejectedTrackCount = uint64(0);
state.maximumActiveTrackCount = uint32(0);
end

function tracks = emptyTrackArray()
% 零长度结构体仍显式给出 Track 字段，使首次追加与后续 C++ 数据契约一致。
track.trackId = uint64(0);
track.status = '';
track.wasQualified = false;
track.firstSourceSampleStart = uint64(0);
track.lastSourceSampleEnd = uint64(0);
track.firstDetectionTimeSec = 0;
track.lastDetectionTimeSec = 0;
track.firstStftFrameIndex = uint64(0);
track.lastStftFrameIndex = uint64(0);
track.estimatedRfFrequencyHz = 0;
track.averageLowerRfFrequencyHz = 0;
track.averageUpperRfFrequencyHz = 0;
track.detectionFrameCount = uint32(0);
track.activeTimeSec = 0;
track.maximumPeakPowerDbPerHz = single(0);
track.maximumPowerAboveCfarThresholdDb = single(0);
track.activitySourceSampleStart = zeros(1, 0, 'uint64');
track.activitySourceSampleEnd = zeros(1, 0, 'uint64');
track.closeReason = '';
tracks = track([]);
end
