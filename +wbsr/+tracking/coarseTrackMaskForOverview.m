function qualifiedTrackMask = coarseTrackMaskForOverview(overview, qualifiedTracks)
%COARSETRACKMASKFOROVERVIEW 将粗轨迹投影到降采样后的 Overview 坐标。
%
% 输出 logical 矩阵只用于绘图。每条轨迹从首次到末次检测连续显示，
% 因而 TDMA 空档会被桥接；机器可读轨迹仍使用原始 RF 和样点坐标。

qualifiedTrackMask = false(size(overview.frameRegionMask));

for trackIndex = 1:numel(qualifiedTracks)
    track = qualifiedTracks(trackIndex);
    frequencyRowIndices = find(overview.rfFrequencyHz >= track.averageLowerRfFrequencyHz ...
        & overview.rfFrequencyHz <= track.averageUpperRfFrequencyHz);

    % 显示频率行可能合并多个原始 bin。若平均边界正好落在两行之间，
    % 至少保留离估计中心最近的一行，避免合格轨迹在图上消失。
    if isempty(frequencyRowIndices)
        [~, nearestFrequencyRowIndex] = min(abs(overview.rfFrequencyHz - track.estimatedRfFrequencyHz));
        frequencyRowIndices = nearestFrequencyRowIndex;
    end

    timeColumnMask = overview.sourceSampleEnd > track.firstSourceSampleStart ...
        & overview.sourceSampleStart < track.lastSourceSampleEnd;
    qualifiedTrackMask(frequencyRowIndices, timeColumnMask) = true;
end
end
