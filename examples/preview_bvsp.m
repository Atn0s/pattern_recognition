%PREVIEW_BVSP 读取一个 BVSP 文件并弹出粗频谱、噪声模型和 CFAR 结果。
projectRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(projectRoot);

% sourcePath 是本次要观察的完整录制文件，不会被一次性载入内存。
sourcePath = '/home/lzkj/lzkj_workspace/DMR_signal/5.bvsp';

cfg = wbsr.defaultConfig();
[overview, report] = wbsr.pipeline.previewFile(sourcePath, cfg);

fprintf('Capture: %.6f MHz center, %.3f MS/s, %.3f s\n', ...
    report.capture.centerFrequencyHz / 1e6, report.capture.sampleRateHz / 1e6, ...
    report.processedDurationSec);
fprintf('Overview: %d frequency bins x %d time bins\n', report.overviewFrequencyBinCount, report.overviewTimeBinCount);
fprintf('NoiseModel: %d-bin median window, %.0f%% readiness\n', ...
    report.noiseMedianWindowBinCount, 100 * report.noiseModelReadinessRatio);
fprintf('CFAR: %s, %d+%d cells each side, Pfa %.1e, detected %.4f%%\n', ...
    report.cfarMethod, report.cfarGuardCellCountEachSide, report.cfarTrainingCellCountEachSide, ...
    report.cfarFalseAlarmProbabilityPerCut, 100 * report.cfarDetectionFraction);
fprintf('Elapsed: %.3f s (processing/signal ratio %.2f)\n', report.elapsedSec, report.processingToSignalRatio);
fprintf('Figure: displayed in a MATLAB window\n');
