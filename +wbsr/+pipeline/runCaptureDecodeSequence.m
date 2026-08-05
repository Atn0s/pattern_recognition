function [completedCaptures, packageResults, runReport] = runCaptureDecodeSequence(captureConfig, requestedPackageCount, cfg, sequenceDirectory)
%RUNCAPTUREDECODESEQUENCE 联动串行采集生产者和FIFO解码消费者。
%
% captureConfig和requestedPackageCount定义采集批次。cfg定义PSD、DDC、
% 制式识别、外部后端、最终弹窗和中间文件保留策略。sequenceDirectory可省略；
% 原始.dat、统一语音目录和最终报告都保存在同一个批次目录中。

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

% worker报告仍持有外部后端临时语音路径。必须先把最终语音复制到稳定目录并
% 保存逐信号汇总，确认成功后才能删除中间目录。
presentationReport = wbsr.pipeline.finalizeCaptureDecodeSequence( ...
    sequenceDirectory, packageResults, cfg);

cleanupReport.enabled = false;
cleanupReport.removedFilePaths = cell(0, 1);
cleanupReport.removedDirectoryPaths = cell(0, 1);
cleanupReport.removedFileCount = 0;
cleanupReport.removedDirectoryCount = 0;
cleanupReport.completedAt = '';
if ~cfg.dsd.keepIntermediateFiles
    cleanupReport = wbsr.pipeline.cleanupCaptureDecodeIntermediates(sequenceDirectory);
    cleanupReport.enabled = true;

    % 返回结构只暴露仍然存在的路径；批次级采集与解码元数据继续保存在
    % 最终runReport中，但不再留下指向已清理文件的失效路径。
    for packageIndex = 1:numel(completedCaptures)
        completedCaptures(packageIndex).captureReportPath = '';
    end
    for packageIndex = 1:numel(packageResults)
        packageResults(packageIndex).decoderRunDirectory = '';
        packageResults(packageIndex).reportPath = '';
    end
    captureReport.completedCaptures = completedCaptures;
    captureReport.reportPath = '';
    sequenceDecodeReport.packageResults = packageResults;
    sequenceDecodeReport.reportPath = '';
end

summaryDisplay.requested = cfg.display.showCaptureDecodeSummary;
summaryDisplay.mode = 'disabled';
summaryDisplay.windowOpened = false;
summaryDisplay.summaryWindowCount = 0;
summaryDisplay.spectrumWindowCount = 0;
summaryDisplay.exitCode = NaN;
summaryDisplay.message = '';
runReport.sequenceDirectory = sequenceDirectory;
runReport.requestedPackageCount = requestedPackageCount;
runReport.completedPackageCount = captureReport.completedPackageCount;
runReport.processedPackageCount = sequenceDecodeReport.processedPackageCount;
runReport.decodedPackageCount = sequenceDecodeReport.decodedPackageCount;
runReport.failedPackageCount = sequenceDecodeReport.failedPackageCount;
runReport.decodedAudioCount = presentationReport.decodedAudioFileCount;
runReport.decoderFailedCount = sequenceDecodeReport.decoderFailedCount;
runReport.capture = captureReport;
runReport.decode = sequenceDecodeReport;
runReport.presentation = presentationReport;
runReport.intermediateFilesKept = cfg.dsd.keepIntermediateFiles;
runReport.cleanup = cleanupReport;
runReport.summaryDisplay = summaryDisplay;
runReport.summaryFigureWasDisplayed = false;
runReport.elapsedSec = toc(runTimer);
runReport.reportPath = fullfile(sequenceDirectory, 'capture_decode_run_report.mat');
save(runReport.reportPath, 'runReport');

if captureConfig.runtime.printProgress
    fprintf('CH9364 capture/decode complete: %d captured, %d processed, %d decoded audio\n', ...
        runReport.completedPackageCount, runReport.processedPackageCount, runReport.decodedAudioCount);
    fprintf('Capture/decode directory: %s\n', sequenceDirectory);
    fprintf('Decoded audio directory: %s\n', presentationReport.audioDirectory);
    fprintf('Signal summary: %s\n', presentationReport.summaryCsvPath);
end

if summaryDisplay.requested
    summaryDisplay = wbsr.viz.showCaptureDecodeSummary(presentationReport);
    summaryDisplay.requested = true;
    runReport.summaryDisplay = summaryDisplay;
    runReport.summaryFigureWasDisplayed = summaryDisplay.windowOpened;
    save(runReport.reportPath, 'runReport');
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
