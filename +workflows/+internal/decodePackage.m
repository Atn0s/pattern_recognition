function [packageResult, packageReport] = decodePackage(capturePath, packageIndex, cfg, decodeReportDirectory)
%DECODEPACKAGE 用公共单文件任务构造批次逐包结果和兼容报告。

packageTimer = tic;
cfg.display.showFigure = false;
[fileResult, fileReport] = workflows.decodeFile(capturePath, cfg);
analysis = fileReport.analysis;
packageSpectrum = sigproc.viz.makePackageSpectrum( ...
    packageIndex, capturePath, analysis.capture, analysis.frequencySearch, ...
    analysis.report.processedDurationSec);

packageResult = workflows.internal.emptyPackageResult();
packageResult.packageIndex = packageIndex;
packageResult.capturePath = capturePath;
packageResult.status = fileResult.status;
packageResult.candidateCount = fileResult.candidateCount;
packageResult.confirmedCandidateCount = fileResult.confirmedCandidateCount;
packageResult.identifiedStandards = fileResult.identifiedStandards;
packageResult.decoderStartedCount = fileResult.decoderStartedCount;
packageResult.decodedAudioCount = fileResult.decodedAudioCount;
packageResult.decoderFailedCount = fileResult.decoderFailedCount;
packageResult.decoderSkippedCount = fileResult.decoderSkippedCount;
packageResult.decoderRunDirectory = fileResult.decoderRunDirectory;
packageResult.elapsedSec = toc(packageTimer);

if ~isfolder(decodeReportDirectory)
    mkdir(decodeReportDirectory);
end
packageResult.reportPath = fullfile(decodeReportDirectory, ...
    sprintf('package_%06d_decode_report.mat', packageIndex));

packageReport.packageResult = packageResult;
packageReport.recognition = analysis.report;
packageReport.spectrum = packageSpectrum;
packageReport.identifications = analysis.identifications;
packageReport.decoder = fileReport.decoder;
packageReport.decoderResults = fileReport.decoderResults;
save(packageResult.reportPath, 'packageReport');
end
