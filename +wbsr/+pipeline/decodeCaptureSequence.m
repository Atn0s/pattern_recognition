function [packageResults, sequenceDecodeReport] = decodeCaptureSequence(sequenceDirectory, queueFilePattern, requestedPackageCount, cfg)
%DECODECAPTURESEQUENCE 按包序号等待并串行解码一个采集批次。
%
% sequenceDirectory是本批次目录。queueFilePattern只匹配完成后的.dat，
% 因此不会读取采集进程仍在写入的.part。函数在独立进程worker中运行，
% 一个包处理结束后才消费下一个包。

sequenceTimer = tic;
decodeReportDirectory = fullfile(sequenceDirectory, 'decode_reports');
packageResults = repmat(wbsr.pipeline.emptyCaptureDecodeResult(), requestedPackageCount, 1);

for packageIndex = 1:requestedPackageCount
    capturePath = waitForCompletedCapture(queueFilePattern, packageIndex, cfg.runtime.captureQueuePollIntervalSec);

    if cfg.runtime.printProgress
        fprintf('WBSR decode queue: starting package %d of %d\n', packageIndex, requestedPackageCount);
    end

    try
        [packageResult, ~] = wbsr.pipeline.decodeCaptureFile(capturePath, packageIndex, cfg, decodeReportDirectory);
    catch exception
        packageResult = recordPackageFailure(capturePath, packageIndex, exception, decodeReportDirectory);
    end
    packageResults(packageIndex) = packageResult;

    if cfg.runtime.printProgress
        fprintf('WBSR decode queue: package %d finished with status %s\n', packageIndex, packageResult.status);
    end
end

sequenceDecodeReport.sequenceDirectory = sequenceDirectory;
sequenceDecodeReport.requestedPackageCount = requestedPackageCount;
sequenceDecodeReport.processedPackageCount = numel(packageResults);
sequenceDecodeReport.decodedPackageCount = nnz([packageResults.decodedAudioCount] > 0);
sequenceDecodeReport.failedPackageCount = nnz(strcmp({packageResults.status}, 'failed'));
sequenceDecodeReport.decodedAudioCount = sum([packageResults.decodedAudioCount]);
sequenceDecodeReport.decoderFailedCount = sum([packageResults.decoderFailedCount]);
sequenceDecodeReport.packageResults = packageResults;
sequenceDecodeReport.elapsedSec = toc(sequenceTimer);
sequenceDecodeReport.reportPath = fullfile(sequenceDirectory, 'decode_sequence_report.mat');
save(sequenceDecodeReport.reportPath, 'sequenceDecodeReport');
end

function capturePath = waitForCompletedCapture(queueFilePattern, packageIndex, pollIntervalSec)
expectedPackageMarker = sprintf('_package_%06d_', packageIndex);

while true
    queueFiles = dir(queueFilePattern);
    matchingMask = contains({queueFiles.name}, expectedPackageMarker);
    matchingFiles = queueFiles(matchingMask);
    if numel(matchingFiles) == 1
        capturePath = fullfile(matchingFiles.folder, matchingFiles.name);
        return;
    end
    if numel(matchingFiles) > 1
        error('wbsr:pipeline:decodeCaptureSequence:DuplicatePackage', ...
            'Multiple completed capture files have package index %d.', packageIndex);
    end
    pause(pollIntervalSec);
end
end

function packageResult = recordPackageFailure(capturePath, packageIndex, exception, decodeReportDirectory)
if ~isfolder(decodeReportDirectory)
    mkdir(decodeReportDirectory);
end

packageResult = wbsr.pipeline.emptyCaptureDecodeResult();
packageResult.packageIndex = packageIndex;
packageResult.capturePath = capturePath;
packageResult.status = 'failed';
packageResult.errorIdentifier = exception.identifier;
packageResult.errorMessage = exception.message;
packageResult.reportPath = fullfile(decodeReportDirectory, sprintf('package_%06d_decode_report.mat', packageIndex));

packageReport.packageResult = packageResult;
packageReport.errorIdentifier = exception.identifier;
packageReport.errorMessage = exception.message;
packageReport.errorReport = getReport(exception, 'extended', 'hyperlinks', 'off');
save(packageResult.reportPath, 'packageReport');
end
