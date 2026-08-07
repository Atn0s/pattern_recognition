function [fileResult, fileReport] = decodeFile(sourcePath, cfg)
%DECODEFILE 搜索、提取、识别并解码一个已有宽带IQ文件。

if nargin < 2
    cfg = sigproc.defaultConfig();
end

fileTimer = tic;
[frequencySearch, channelizedSignals, identifications, decoderStreams, analysisReport] = ...
    workflows.internal.analyzeFile(sourcePath, cfg);
[decoderResults, decoderReport] = sigproc.decoder.decode( ...
    decoderStreams, cfg.dsd, cfg.dsdFme, cfg.tetraKit);

fileResult.sourcePath = sourcePath;
fileResult.status = decodeStatus(decoderReport);
fileResult.candidateCount = analysisReport.candidateCount;
fileResult.confirmedCandidateCount = analysisReport.confirmedCandidateCount;
fileResult.identifiedStandards = analysisReport.identifiedStandards;
fileResult.decoderStartedCount = decoderReport.startedCount;
fileResult.decodedAudioCount = decoderReport.decodedAudioCount;
fileResult.decoderFailedCount = decoderReport.failedCount;
fileResult.decoderSkippedCount = decoderReport.skippedCount;
fileResult.decoderRunDirectory = decoderReport.runDirectory;
fileResult.elapsedSec = toc(fileTimer);

fileReport.analysis.capture = analysisReport.capture;
fileReport.analysis.frequencySearch = frequencySearch;
fileReport.analysis.channelizedSignals = channelizedSignals;
fileReport.analysis.identifications = identifications;
fileReport.analysis.decoderStreams = decoderStreams;
fileReport.analysis.report = analysisReport;
fileReport.decoder = decoderReport;
fileReport.decoderResults = decoderResults;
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
