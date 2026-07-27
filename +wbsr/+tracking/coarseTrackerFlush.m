function [state, trackCatalog] = coarseTrackerFlush(state)
%COARSETRACKERFLUSH 在 EOF 关闭剩余轨迹并形成当前粗轨迹目录。
%
% EOF 是离线输入的正式结束事件。即使信号持续到最后一个 Frame，
% 已确认轨迹也会进入目录，而不要求文件尾额外包含静音。

for activeTrackIndex = 1:numel(state.activeTracks)
    state = wbsr.tracking.coarseTrackerFinish(state, state.activeTracks(activeTrackIndex), 'end_of_input');
end

state.activeTracks = struct([]);

trackCatalog.assignmentMethod = state.assignmentMethod;
trackCatalog.qualifiedTracks = state.completedQualifiedTracks;
trackCatalog.totalTrackCount = state.createdTrackCount;
trackCatalog.qualifiedTrackCount = uint64(numel(state.completedQualifiedTracks));
trackCatalog.rejectedTrackCount = state.rejectedTrackCount;
trackCatalog.maximumActiveTrackCount = state.maximumActiveTrackCount;
end
