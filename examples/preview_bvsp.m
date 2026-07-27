%PREVIEW_BVSP 读取一个 BVSP 文件并弹出粗频谱、Region 和 Track。
projectRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(projectRoot);

% sourcePath 是本次要观察的完整录制文件，不会被一次性载入内存。
sourcePath = '/home/lzkj/lzkj_workspace/DMR_signal/3.bvsp';

cfg = wbsr.defaultConfig();
[overview, report] = wbsr.pipeline.previewFile(sourcePath, cfg);

fprintf('Capture: %.6f MHz center, %.3f MS/s, %.3f s\n', ...
    report.capture.centerFrequencyHz / 1e6, report.capture.sampleRateHz / 1e6, ...
    report.processedDurationSec);
fprintf('Overview: %d frequency bins x %d time bins\n', report.overviewFrequencyBinCount, report.overviewTimeBinCount);
fprintf('CFAR: %s, %d+%d cells each side, Pfa %.1e, detected %.4f%%\n', ...
    report.cfarMethod, report.cfarGuardCellCountEachSide, report.cfarTrainingCellCountEachSide, ...
    report.cfarFalseAlarmProbabilityPerCut, 100 * report.cfarDetectionFraction);
fprintf('Region: %d frame-level regions, at most %d in one frame, gap <= %d bin\n', ...
    report.frameRegionCount, report.maximumRegionCountPerFrame, report.regionMaximumGapBinCount);
fprintf('Tracker: %d qualified, %d rejected, at most %d active at once\n', ...
    report.qualifiedTrackCount, report.rejectedTrackCount, report.maximumActiveTrackCount);
fprintf('Elapsed: %.3f s (processing/signal ratio %.2f)\n', report.elapsedSec, report.processingToSignalRatio);
fprintf('Figures: spectrum/Region and Tracker timeline displayed in separate MATLAB windows\n');
