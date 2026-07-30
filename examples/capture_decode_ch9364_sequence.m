%CAPTURE_DECODE_CH9364_SEQUENCE 采集十个一秒包并在独立进程中依次解码。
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
requestedPackageCount = 10;

cfg = wbsr.defaultConfig();
cfg.display.showFigure = false;
cfg.runtime.printProgress = true;

[completedCaptures, packageResults, runReport] = ...
    wbsr.pipeline.runCaptureDecodeSequence(captureConfig, requestedPackageCount, cfg);

fprintf('Completed captures: %d\n', numel(completedCaptures));
fprintf('Processed packages: %d\n', numel(packageResults));
fprintf('Decoded audio outputs: %d\n', runReport.decodedAudioCount);
fprintf('Run directory: %s\n', runReport.sequenceDirectory);
