%CAPTURE_DECODE_CH9364_SEQUENCE 采集多个一秒包并在独立进程中依次解码。
projectRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(projectRoot);

captureConfig = wbsr.capture.defaultProbeConfig();

% durationSec只表示单包RF采集时长；requestedPackageCount决定批次包数。
captureConfig.receiver.sampleRateHz = 15.36e6;
captureConfig.receiver.centerFrequencyHz = 431e6;
captureConfig.receiver.analogBandwidthHz = 15.36e6;
captureConfig.receiver.agcMode = 1;
captureConfig.receiver.gainDb = 45;
captureConfig.capture.durationSec = 1;
captureConfig.output.directory = fullfile(projectRoot, 'artifacts', 'capture_decode_sequences');
captureConfig.output.filePrefix = 'ch9364';
requestedPackageCount = 4;

cfg = wbsr.defaultConfig();
% worker不绘图；批次结束后用轻量PSD结果显示汇总表和每包宽带频谱。
cfg.display.showFigure = false;
cfg.display.showCaptureDecodeSummary = true;
cfg.dsd.keepIntermediateFiles = false;
cfg.runtime.printProgress = true;

[completedCaptures, packageResults, runReport] = ...
    wbsr.pipeline.runCaptureDecodeSequence(captureConfig, requestedPackageCount, cfg);

fprintf('Completed captures: %d\n', numel(completedCaptures));
fprintf('Processed packages: %d\n', numel(packageResults));
fprintf('Decoded audio outputs: %d\n', runReport.decodedAudioCount);
fprintf('Run directory: %s\n', runReport.sequenceDirectory);
fprintf('Decoded audio directory: %s\n', runReport.presentation.audioDirectory);
fprintf('Signal summary: %s\n', runReport.presentation.summaryCsvPath);
