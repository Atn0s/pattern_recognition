function figureHandle = plotTrackerTimeline(overview)
%PLOTTRACKERTIMELINE 在独立窗口中按轨迹分行显示检测活动和 coasting。
%
% 每一行对应一条 QUALIFIED Track，不再使用 52 MHz RF 纵轴压缩轨迹。
% 粗实线是实际检测区间，细虚线是首次到末次检测之间被桥接的跨度。

qualifiedTracks = overview.qualifiedTracks;
qualifiedTrackCount = numel(qualifiedTracks);
figureHeight = min(1000, max(600, 120 + 42 * qualifiedTrackCount));

figureHandle = figure('Color', 'w', 'Position', [140, 60, 1400, figureHeight], ...
    'Name', 'WBSR Qualified Track Timeline');
timelineAxes = axes(figureHandle, 'Position', [0.24, 0.11, 0.73, 0.80]);

if qualifiedTrackCount == 0
    axis(timelineAxes, 'off');
    text(timelineAxes, 0.5, 0.5, 'No qualified tracks', 'Units', 'normalized', ...
        'HorizontalAlignment', 'center', 'FontSize', 14);
    title(timelineAxes, sprintf('WBSR Tracker timeline: %s', overview.captureId), 'Interpreter', 'none');
    return;
end

[~, frequencyOrder] = sort([qualifiedTracks.estimatedRfFrequencyHz]);
qualifiedTracks = qualifiedTracks(frequencyOrder);
trackColors = turbo(qualifiedTrackCount);
trackLabels = cell(1, qualifiedTrackCount);

hold(timelineAxes, 'on');

for trackLaneIndex = 1:qualifiedTrackCount
    track = qualifiedTracks(trackLaneIndex);
    trackColor = trackColors(trackLaneIndex, :);
    coastingColor = 0.55 * trackColor + 0.40;

    trackStartSec = double(track.firstSourceSampleStart) / overview.sampleRateHz;
    trackEndSec = double(track.lastSourceSampleEnd) / overview.sampleRateHz;
    plot(timelineAxes, [trackStartSec, trackEndSec], [trackLaneIndex, trackLaneIndex], ...
        '--', 'Color', coastingColor, 'LineWidth', 1.2);

    [activityTimeSec, activityLane] = activityLineCoordinates(track, trackLaneIndex, overview.sampleRateHz);
    plot(timelineAxes, activityTimeSec, activityLane, '-', 'Color', trackColor, 'LineWidth', 5);

    trackLabels{trackLaneIndex} = sprintf('T%u | %.6f MHz | active %.1f ms', ...
        track.trackId, track.estimatedRfFrequencyHz / 1e6, 1000 * track.activeTimeSec);
end

hold(timelineAxes, 'off');

captureStartSec = double(overview.sourceSampleStart(1)) / overview.sampleRateHz;
captureEndSec = double(overview.sourceSampleEnd(end)) / overview.sampleRateHz;
xlim(timelineAxes, [captureStartSec, captureEndSec]);
ylim(timelineAxes, [0.5, qualifiedTrackCount + 0.5]);
yticks(timelineAxes, 1:qualifiedTrackCount);
yticklabels(timelineAxes, trackLabels);
timelineAxes.TickLabelInterpreter = 'none';
grid(timelineAxes, 'on');
box(timelineAxes, 'on');
xlabel(timelineAxes, 'Time (s)');
ylabel(timelineAxes, 'Track ID | estimated RF | detected time');
title(timelineAxes, {sprintf('WBSR Qualified Tracker timeline: %s', overview.captureId), ...
    'Thick solid: detected activity    Thin dashed: TDMA/coasting bridge'}, 'Interpreter', 'none');
end

function [activityTimeSec, activityLane] = activityLineCoordinates(track, trackLaneIndex, sampleRateHz)
% NaN 将同一 Track 的多个活动区间放进一个 Line 对象，避免产生数百个图元。
activityIntervalCount = numel(track.activitySourceSampleStart);
activityTimeSec = nan(1, 3 * activityIntervalCount);
activityLane = nan(1, 3 * activityIntervalCount);

intervalStartPositions = 1:3:numel(activityTimeSec);
intervalEndPositions = 2:3:numel(activityTimeSec);
activityTimeSec(intervalStartPositions) = double(track.activitySourceSampleStart) / sampleRateHz;
activityTimeSec(intervalEndPositions) = double(track.activitySourceSampleEnd) / sampleRateHz;
activityLane(intervalStartPositions) = trackLaneIndex;
activityLane(intervalEndPositions) = trackLaneIndex;
end
