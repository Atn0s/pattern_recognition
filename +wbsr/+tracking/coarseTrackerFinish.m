function state = coarseTrackerFinish(state, track, closeReason)
%COARSETRACKERFINISH 关闭一条轨迹，并只长期保留已确认轨迹。
%
% 未达到最小活动时间的轨迹是逐帧检测毛刺，只累计 rejectedTrackCount；
% 已确认轨迹保留完整摘要，供 Overview、后续局部确认和 DDC 使用。

track.closeReason = closeReason;

if track.wasQualified
    track.status = 'CLOSED';
    state.completedQualifiedTracks(end + 1) = track;
else
    state.rejectedTrackCount = state.rejectedTrackCount + uint64(1);
end
end
