function [completedCaptures, packageResults, runReport] = runCaptureDecodeSequence(captureConfig, requestedPackageCount, cfg, sequenceDirectory)
%RUNCAPTUREDECODESEQUENCE 联动串行采集生产者和FIFO解码消费者。
%
% captureConfig和requestedPackageCount定义采集批次。cfg定义PSD、DDC、
% 制式识别和DSD参数。sequenceDirectory可省略；所有采集、语音和报告
% 都保存在同一个批次目录中。

runTimer = tic;
if nargin < 3
    cfg = wbsr.defaultConfig();
end
if nargin < 4
    sequenceStartedAt = datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS');
    sequenceDirectory = fullfile(captureConfig.output.directory, ['sequence_' char(sequenceStartedAt)]);
end

queueFilePattern = fullfile(sequenceDirectory, [captureConfig.output.filePrefix '_package_*.dat']);
cfg.display.showFigure = false;
cfg.dsd.outputRoot = fullfile(sequenceDirectory, 'decoder_output');

decoderPool = getDecoderProcessPool();
decoderFuture = parfeval(decoderPool, @wbsr.pipeline.decodeCaptureSequence, 2, ...
    sequenceDirectory, queueFilePattern, requestedPackageCount, cfg);
cancelDecoderOnFailure = onCleanup(@() cancelUnfinishedFuture(decoderFuture));

[completedCaptures, captureReport] = wbsr.capture.runSequentialCapture( ...
    captureConfig, requestedPackageCount, sequenceDirectory);
[packageResults, sequenceDecodeReport] = fetchOutputs(decoderFuture);
clear cancelDecoderOnFailure;

runReport.sequenceDirectory = sequenceDirectory;
runReport.requestedPackageCount = requestedPackageCount;
runReport.completedPackageCount = captureReport.completedPackageCount;
runReport.processedPackageCount = sequenceDecodeReport.processedPackageCount;
runReport.decodedPackageCount = sequenceDecodeReport.decodedPackageCount;
runReport.failedPackageCount = sequenceDecodeReport.failedPackageCount;
runReport.decodedAudioCount = sequenceDecodeReport.decodedAudioCount;
runReport.decoderFailedCount = sequenceDecodeReport.decoderFailedCount;
runReport.capture = captureReport;
runReport.decode = sequenceDecodeReport;
runReport.elapsedSec = toc(runTimer);
runReport.reportPath = fullfile(sequenceDirectory, 'capture_decode_run_report.mat');
save(runReport.reportPath, 'runReport');

if captureConfig.runtime.printProgress
    fprintf('CH9364 capture/decode complete: %d captured, %d processed, %d decoded audio\n', ...
        runReport.completedPackageCount, runReport.processedPackageCount, runReport.decodedAudioCount);
    fprintf('Capture/decode directory: %s\n', sequenceDirectory);
end
end

function decoderPool = getDecoderProcessPool()
decoderPool = gcp('nocreate');
if isempty(decoderPool)
    decoderPool = parpool('local', 1, 'SpmdEnabled', false);
    return;
end

if isa(decoderPool, 'parallel.ThreadPool')
    error('wbsr:pipeline:runCaptureDecodeSequence:ThreadPoolUnsupported', ...
        'Direct DDC requires a process-based parallel pool, but the current pool is thread-based.');
end
end

function cancelUnfinishedFuture(decoderFuture)
if ~strcmp(decoderFuture.State, 'finished')
    cancel(decoderFuture);
end
end
