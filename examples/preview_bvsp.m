%PREVIEW_BVSP Display the coarse spectrum and current noise estimate.
projectRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(projectRoot);

inputPath = '/home/lzkj/lzkj_workspace/DMR_signal/1.bvsp';

cfg = wbsr.defaultConfig();
[overview, report] = wbsr.pipeline.previewFile(inputPath, cfg);

fprintf('Capture: %.6f MHz center, %.3f MS/s, %.3f s\n', ...
    report.capture.centerFrequencyHz / 1e6, ...
    report.capture.sampleRateHz / 1e6, ...
    report.processedDurationSec);
fprintf('Overview: %d frequency bins x %d time bins\n', ...
    report.overviewFrequencyBins, report.overviewTimeBins);
fprintf('NoiseModel: %d-bin median window, %.0f%% confidence\n', ...
    report.noiseWindowBins, 100 * report.noiseConfidence);
fprintf('Elapsed: %.3f s (processing/signal ratio %.2f)\n', ...
    report.elapsedSec, report.processingToSignalRatio);
fprintf('Figure: displayed in a MATLAB window\n');
