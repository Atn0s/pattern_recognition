function [packageResult, packageReport] = decodeCaptureFile(capturePath, packageIndex, cfg, decodeReportDirectory)
%DECODECAPTUREFILE 对一个完整采集包执行识别和外部语音解码。
%
% capturePath只允许指向已经完成的.dat文件。packageIndex是批次内从1
% 开始的FIFO序号。返回结果只保存元数据和输出路径，不保留窄带IQ或
% 后端输入 PCM/hard bits。

packageTimer = tic;

% 自动解码运行在后台进程，禁止创建Figure，避免显示开销影响批次处理。
cfg.display.showFigure = false;
[frequencySearch, ~, identifications, decoderStreams, recognitionReport] = ...
    wbsr.pipeline.previewPsdRecognitionFile(capturePath, cfg);
[decoderResults, decoderReport] = wbsr.decoder.decode(decoderStreams, cfg.dsd, cfg.dsdFme, cfg.tetraKit);
packageSpectrum = wbsr.pipeline.makeCapturePackageSpectrum( ...
    packageIndex, capturePath, recognitionReport.capture, frequencySearch, ...
    recognitionReport.processedDurationSec);

packageResult = wbsr.pipeline.emptyCaptureDecodeResult();
packageResult.packageIndex = packageIndex;
packageResult.capturePath = capturePath;
packageResult.candidateCount = recognitionReport.candidateCount;
packageResult.confirmedCandidateCount = recognitionReport.confirmedCandidateCount;
packageResult.identifiedStandards = recognitionReport.identifiedStandards;
packageResult.decoderStartedCount = decoderReport.startedCount;
packageResult.decodedAudioCount = decoderReport.decodedAudioCount;
packageResult.decoderFailedCount = decoderReport.failedCount;
packageResult.decoderSkippedCount = decoderReport.skippedCount;
packageResult.decoderRunDirectory = decoderReport.runDirectory;
packageResult.elapsedSec = toc(packageTimer);
packageResult.status = decodeStatus(decoderReport);

if ~isfolder(decodeReportDirectory)
    mkdir(decodeReportDirectory);
end
packageResult.reportPath = fullfile(decodeReportDirectory, sprintf('package_%06d_decode_report.mat', packageIndex));

packageReport.packageResult = packageResult;
packageReport.recognition = recognitionReport;
packageReport.spectrum = packageSpectrum;
packageReport.identifications = identifications;
packageReport.decoder = decoderReport;
packageReport.decoderResults = decoderResults;
save(packageResult.reportPath, 'packageReport');
end

function status = decodeStatus(decoderReport)
if decoderReport.failedCount > 0
    status = 'completed_with_decoder_failures';
elseif decoderReport.decodedAudioCount > 0
    status = 'decoded';
elseif decoderReport.startedCount > 0
    status = 'completed_without_decoded_audio';
else
    status = 'no_decodable_signal';
end
end
