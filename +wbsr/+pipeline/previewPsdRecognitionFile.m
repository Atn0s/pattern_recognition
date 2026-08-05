function [frequencySearch, channelizedSignals, identifications, decoderStreams, report] = previewPsdRecognitionFile(sourcePath, cfg)
%PREVIEWPSDRECOGNITIONFILE 提取 PSD 候选并形成识别及后端输入结果。
%
% channelizedSignals、identifications 和 decoderStreams 按候选功率排名
% 对应。四种4FSK输出鉴频PCM，TMO输出hard bits，DMO只完成识别。

if nargin < 2
    cfg = wbsr.defaultConfig();
end

totalTimer = tic;
[capture, processedSourceSampleCount, frequencySearch, searchReport] = wbsr.pipeline.searchPsdCandidatesFile(sourcePath, cfg);
[channelizedSignals, extractionReport] = wbsr.extraction.extractPsdCandidatesFile(capture, processedSourceSampleCount, frequencySearch.candidates, cfg);

inspectionTimer = tic;
candidateCount = numel(channelizedSignals);
identificationCells = cell(candidateCount, 1);
tetraTmoHardDecisionCells = cell(candidateCount, 1);
channelInspectionElapsedSecByCandidate = zeros(candidateCount, 1);
for candidateIndex = 1:candidateCount
    candidateTimer = tic;
    [identificationCells{candidateIndex}, tetraTmoHardDecisionCells{candidateIndex}] = ...
        wbsr.recognition.identifyChannelizedSignal(channelizedSignals(candidateIndex), cfg.recognition);
    channelInspectionElapsedSecByCandidate(candidateIndex) = toc(candidateTimer);
end
channelInspectionElapsedSec = toc(inspectionTimer);

streamTimer = tic;
decoderStreamCells = cell(candidateCount, 1);
decoderStreamElapsedSecByCandidate = zeros(candidateCount, 1);
for candidateIndex = 1:candidateCount
    candidateTimer = tic;
    decoderStreamCells{candidateIndex} = wbsr.decoder.makeInputStream(channelizedSignals(candidateIndex), ...
        identificationCells{candidateIndex}, tetraTmoHardDecisionCells{candidateIndex});
    decoderStreamElapsedSecByCandidate(candidateIndex) = toc(candidateTimer);
end
decoderStreamElapsedSec = toc(streamTimer);

if candidateCount > 0
    identifications = vertcat(identificationCells{:});
    decoderStreams = vertcat(decoderStreamCells{:});
    frequencySearch.selectedCandidateRank = min(cfg.ddc.selectedCandidateRank, candidateCount);
else
    identifications = repmat(struct(), 0, 1);
    decoderStreams = repmat(struct(), 0, 1);
    frequencySearch.selectedCandidateRank = 0;
end

if cfg.display.showFigure
    if candidateCount > 0
        previewCandidateIndex = frequencySearch.selectedCandidateRank;
        wbsr.viz.plotPsdDdcPreview(capture, frequencySearch, channelizedSignals(previewCandidateIndex), cfg.display);
    else
        wbsr.viz.plotPsdDdcPreview(capture, frequencySearch, emptyChannelizedSignal(), cfg.display);
    end
    wbsr.viz.plotRecognitionPreview(identifications, decoderStreams);
end

if candidateCount > 0
    confirmedMask = strcmp({identifications.status}, 'confirmed');
    confirmedCandidateRanks = [identifications(confirmedMask).candidateRank].';
    identifiedStandards = {identifications.standard}.';
    decoderStreamReadyMask = [decoderStreams.ready].';
    dsdStreamReadyMask = decoderStreamReadyMask & strcmp({decoderStreams.backendHint}.', 'dsd-fme');
    recognitionImplementedMask = [identifications.recognitionImplemented].';
else
    confirmedMask = false(0, 1);
    confirmedCandidateRanks = zeros(0, 1);
    identifiedStandards = cell(0, 1);
    decoderStreamReadyMask = false(0, 1);
    dsdStreamReadyMask = false(0, 1);
    recognitionImplementedMask = false(0, 1);
end

report.capture = capture;
report.processedSourceSampleCount = processedSourceSampleCount;
report.processedDurationSec = searchReport.processedDurationSec;
report.psdFrameCount = searchReport.psdFrameCount;
report.psdNfft = searchReport.psdNfft;
report.psdOverlapSamples = searchReport.psdOverlapSamples;
report.psdHopSamples = searchReport.psdHopSamples;
report.psdDiscardedTailSampleCount = searchReport.psdDiscardedTailSampleCount;
report.candidateCount = candidateCount;
report.processedCandidateCount = candidateCount;
report.previewCandidateRank = frequencySearch.selectedCandidateRank;
report.selectedCandidateRank = frequencySearch.selectedCandidateRank;
report.psdElapsedSec = searchReport.psdElapsedSec;
report.ddc = extractionReport;
report.ddcElapsedSec = extractionReport.elapsedSec;
report.channelInspectionElapsedSecByCandidate = channelInspectionElapsedSecByCandidate;
report.channelInspectionElapsedSec = channelInspectionElapsedSec;
report.decoderStreamElapsedSecByCandidate = decoderStreamElapsedSecByCandidate;
report.decoderStreamElapsedSec = decoderStreamElapsedSec;
% 保留旧字段供已有分析脚本读取；数值现在表示统一后端输入构造耗时。
report.dsdStreamElapsedSecByCandidate = decoderStreamElapsedSecByCandidate;
report.dsdStreamElapsedSec = decoderStreamElapsedSec;
report.confirmedCandidateCount = nnz(confirmedMask);
report.confirmedCandidateRanks = confirmedCandidateRanks;
report.identifiedStandards = identifiedStandards;
report.recognitionImplementedMask = recognitionImplementedMask;
report.decoderStreamReadyMask = decoderStreamReadyMask;
report.dsdStreamReadyMask = dsdStreamReadyMask;
report.elapsedSec = toc(totalTimer);
report.figureWasDisplayed = cfg.display.showFigure;
end

function signal = emptyChannelizedSignal()
signal.candidateRank = 0;
signal.candidatePowerAboveFloorDb = NaN;
signal.candidatePeakPowerDb = NaN;
signal.iq = complex(single(zeros(0, 1)));
signal.sampleRateHz = 0;
signal.centerRfFrequencyHz = NaN;
signal.channelBandwidthHz = 0;
signal.estimatedBandwidthHz = NaN;
signal.sourceSampleStart = uint64(0);
signal.sourceSampleEnd = uint64(0);
signal.outputSampleCount = uint64(0);
signal.durationSec = 0;
signal.decimationFactor = 0;
end
