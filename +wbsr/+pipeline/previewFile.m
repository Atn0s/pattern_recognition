function [overview, report] = previewFile(sourcePath, cfg, outputPath)
%PREVIEWFILE 增量读取一个 IQ 文件，生成粗频谱、Region 和 Track 预览。
%
% sourcePath 是完整输入文件路径。overview 是有界显示摘要，不保存原始宽带 IQ；report 记录本次处理范围和运行时间。
%
% overview = wbsr.pipeline.previewFile(sourcePath)
% overview = wbsr.pipeline.previewFile(sourcePath, cfg)
% overview = wbsr.pipeline.previewFile(sourcePath, cfg, outputPath)

if nargin < 2
    cfg = wbsr.defaultConfig();
end
if nargin < 3
    outputPath = '';
end

capture = wbsr.io.captureInfo(sourcePath, cfg.io);

% maxDurationSec 只截短本次处理范围，不改变文件中的原始样点坐标。
processedSourceSampleCount = capture.sampleCount;
if isfinite(cfg.runtime.maxDurationSec)
    durationLimitedSampleCount = uint64(floor(cfg.runtime.maxDurationSec * capture.sampleRateHz));
    processedSourceSampleCount = min(processedSourceSampleCount, durationLimitedSampleCount);
end

fileSource = wbsr.io.fileSourceInit(capture, cfg.io, processedSourceSampleCount);

% 即使处理中途报错也要关闭文件；onCleanup 对应 C++ 中的 RAII 资源守卫。
closeFileWhenDone = onCleanup(@() wbsr.io.fileSourceClose(fileSource));

stftState = wbsr.spectrum.coarseStftInit(capture, cfg.spectrum);
searchFrequencyMask = wbsr.detection.coarseSearchMask(capture, stftState, cfg.search);
cfarState = wbsr.detection.coarseCfarInit(stftState, searchFrequencyMask, cfg.cfar);
regionState = wbsr.detection.coarseRegionInit(capture, stftState, cfg.region);
trackerState = wbsr.tracking.coarseTrackerInit(capture, stftState, cfg.tracker);
overviewState = wbsr.spectrum.overviewInit(capture, stftState, cfg.spectrum, processedSourceSampleCount);

processingTimer = tic;
inputChunkCount = uint64(0);
nextProgressPercent = 10;
sourceEnded = false;

% 所有模块按 Chunk 依次更新状态，但频谱 Frame 的位置只由 STFT 决定。
while ~sourceEnded
    [fileSource, iqChunk, sourceEnded] = wbsr.io.fileSourceRead(fileSource);
    if isempty(iqChunk)
        continue;
    end

    [stftState, spectrumFrames] = wbsr.spectrum.coarseStftFeed(stftState, iqChunk);
    [cfarState, cfarFrames] = wbsr.detection.coarseCfarFeed(cfarState, spectrumFrames);
    [regionState, regionFrames] = wbsr.detection.coarseRegionFeed(regionState, spectrumFrames, cfarFrames);
    [trackerState, ~] = wbsr.tracking.coarseTrackerFeed(trackerState, spectrumFrames, regionFrames);
    overviewState = wbsr.spectrum.overviewAppend(overviewState, spectrumFrames, cfarFrames, regionFrames);
    inputChunkCount = inputChunkCount + uint64(1);

    if cfg.runtime.printProgress
        processedPercent = floor(100 * double(iqChunk.sourceSampleEnd) / double(processedSourceSampleCount));
        while processedPercent >= nextProgressPercent
            fprintf('WBSR preview: %3d%%\n', nextProgressPercent);
            nextProgressPercent = nextProgressPercent + 10;
        end
    end
end

[stftState, stftFlushReport] = wbsr.spectrum.coarseStftFlush(stftState);
[~, trackCatalog] = wbsr.tracking.coarseTrackerFlush(trackerState);
overview = wbsr.spectrum.overviewFinalize(overviewState);
overview.qualifiedTrackMask = wbsr.tracking.coarseTrackMaskForOverview(overview, trackCatalog.qualifiedTracks);
overview.qualifiedTracks = trackCatalog.qualifiedTracks;
overview.qualifiedTrackCount = trackCatalog.qualifiedTrackCount;
overview.rejectedTrackCount = trackCatalog.rejectedTrackCount;
elapsedSec = toc(processingTimer);

% 无输出路径时只弹窗；隐藏 Figure 时仍允许显式保存诊断图。
shouldCreateFigure = cfg.display.showFigure || ~isempty(outputPath);
if shouldCreateFigure
    figureHandle = wbsr.viz.plotSpectrumOverview(overview, cfg.display, outputPath);
    if ~cfg.display.showFigure
        close(figureHandle);
    end
end

% Tracker 使用独立时间线窗口，每条轨迹占一行，避免全带宽 RF 纵轴
% 把相邻轨迹压缩成不可分辨的单像素线。隐藏导出时不额外创建该窗口。
if cfg.display.showFigure
    wbsr.viz.plotTrackerTimeline(overview);
end

processedDurationSec = double(processedSourceSampleCount) / capture.sampleRateHz;

% report 只描述本次运行，不包含逐 Frame 中间数据。
report.capture = capture;
report.processedSourceSampleCount = processedSourceSampleCount;
report.processedDurationSec = processedDurationSec;
report.inputChunkCount = inputChunkCount;
report.stftFrameCount = stftState.frameCount;
report.stftNfft = stftState.nfft;
report.stftOverlapSamples = stftState.overlapSamples;
report.stftHopSamples = stftState.hopSamples;
report.overviewTimeBinCount = numel(overview.timeSec);
report.overviewFrequencyBinCount = numel(overview.rfFrequencyHz);
report.cfarMethod = cfarState.method;
report.cfarGuardCellCountEachSide = cfarState.guardCellCountEachSide;
report.cfarTrainingCellCountEachSide = cfarState.trainingCellCountEachSide;
report.cfarFalseAlarmProbabilityPerCut = cfarState.falseAlarmProbabilityPerCut;
report.cfarProcessedCutCount = cfarState.processedCutCount;
report.cfarDetectionCellCount = cfarState.detectionCellCount;
report.cfarDetectionFraction = double(cfarState.detectionCellCount) / double(cfarState.processedCutCount);
report.regionMaximumGapBinCount = regionState.maximumGapBinCount;
report.frameRegionCount = regionState.frameRegionCount;
report.maximumRegionCountPerFrame = regionState.maximumRegionCountPerFrame;
report.trackerAssignmentMethod = trackCatalog.assignmentMethod;
report.totalTrackCount = trackCatalog.totalTrackCount;
report.qualifiedTrackCount = trackCatalog.qualifiedTrackCount;
report.rejectedTrackCount = trackCatalog.rejectedTrackCount;
report.maximumActiveTrackCount = trackCatalog.maximumActiveTrackCount;
report.qualifiedTracks = trackCatalog.qualifiedTracks;
report.discardedTailSampleCount = stftFlushReport.discardedTailSampleCount;
report.elapsedSec = elapsedSec;
report.processingToSignalRatio = elapsedSec / processedDurationSec;
report.figureWasDisplayed = cfg.display.showFigure;
report.outputPath = outputPath;
end
