%PREVIEW_BVSP 读取一个 BVSP 文件并弹出粗频谱与噪声模型结果。
projectRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(projectRoot);

% sourcePath 是本次要观察的完整录制文件，不会被一次性载入内存。
sourcePath = '/home/lzkj/lzkj_workspace/DMR_signal/6.bvsp';

cfg = wbsr.defaultConfig();
[overview, report] = wbsr.pipeline.previewFile(sourcePath, cfg);

fprintf('Capture: %.6f MHz center, %.3f MS/s, %.3f s\n', ...
    report.capture.centerFrequencyHz / 1e6, report.capture.sampleRateHz / 1e6, ...
    report.processedDurationSec);
fprintf('Overview: %d frequency bins x %d time bins\n', report.overviewFrequencyBinCount, report.overviewTimeBinCount);
fprintf('NoiseModel: %d-bin median window, %.0f%% readiness\n', ...
    report.noiseMedianWindowBinCount, 100 * report.noiseModelReadinessRatio);
fprintf('Elapsed: %.3f s (processing/signal ratio %.2f)\n', report.elapsedSec, report.processingToSignalRatio);
fprintf('Figure: displayed in a MATLAB window\n');
