function [frequencySearch, channelizedSignals, identifications, dsdStreams, report] = previewPsdRecognitionFile(sourcePath, cfg)
%PREVIEWPSDRECOGNITIONFILE 识别所有过 PSD 门限候选并生成各自的 DSD 流。
%
% channelizedSignals、identifications 和 dsdStreams 按候选功率排名逐项
% 对应。功率排名只决定显示顺序，不再限制实际处理范围。

if nargin < 2
    cfg = wbsr.defaultConfig();
end

totalTimer = tic;
[capture, processedSourceSampleCount, frequencySearch, searchReport] = wbsr.pipeline.searchPsdCandidatesFile(sourcePath, cfg);
[channelizedSignals, extractionReport] = wbsr.extraction.extractPsdCandidatesFile(capture, processedSourceSampleCount, frequencySearch.candidates, cfg);

recognitionTimer = tic;
candidateCount = numel(channelizedSignals);
identificationCells = cell(candidateCount, 1);
recognitionElapsedSecByCandidate = zeros(candidateCount, 1);
for candidateIndex = 1:candidateCount
    candidateTimer = tic;
    identificationCells{candidateIndex} = wbsr.recognition.identifyChannelizedSignal(channelizedSignals(candidateIndex), cfg.recognition);
    recognitionElapsedSecByCandidate(candidateIndex) = toc(candidateTimer);
end
recognitionElapsedSec = toc(recognitionTimer);

streamTimer = tic;
dsdStreamCells = cell(candidateCount, 1);
dsdStreamElapsedSecByCandidate = zeros(candidateCount, 1);
for candidateIndex = 1:candidateCount
    candidateTimer = tic;
    dsdStreamCells{candidateIndex} = wbsr.dsd.makeInputStream(channelizedSignals(candidateIndex), identificationCells{candidateIndex});
    dsdStreamElapsedSecByCandidate(candidateIndex) = toc(candidateTimer);
end
dsdStreamElapsedSec = toc(streamTimer);

if candidateCount > 0
    identifications = vertcat(identificationCells{:});
    dsdStreams = vertcat(dsdStreamCells{:});
    frequencySearch.selectedCandidateRank = min(cfg.ddc.selectedCandidateRank, candidateCount);
else
    identifications = repmat(struct(), 0, 1);
    dsdStreams = repmat(struct(), 0, 1);
    frequencySearch.selectedCandidateRank = 0;
end

if cfg.display.showFigure
    if candidateCount > 0
        previewCandidateIndex = frequencySearch.selectedCandidateRank;
        wbsr.viz.plotPsdDdcPreview(capture, frequencySearch, channelizedSignals(previewCandidateIndex), cfg.display);
    else
        wbsr.viz.plotPsdDdcPreview(capture, frequencySearch, emptyChannelizedSignal(), cfg.display);
    end
    wbsr.viz.plotRecognitionPreview(identifications, dsdStreams);
end

if candidateCount > 0
    confirmedMask = strcmp({identifications.status}, 'confirmed');
    confirmedCandidateRanks = [identifications(confirmedMask).candidateRank].';
    identifiedStandards = {identifications.standard}.';
    dsdStreamReadyMask = [dsdStreams.ready].';
else
    confirmedMask = false(0, 1);
    confirmedCandidateRanks = zeros(0, 1);
    identifiedStandards = cell(0, 1);
    dsdStreamReadyMask = false(0, 1);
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
report.recognitionElapsedSecByCandidate = recognitionElapsedSecByCandidate;
report.recognitionElapsedSec = recognitionElapsedSec;
report.dsdStreamElapsedSecByCandidate = dsdStreamElapsedSecByCandidate;
report.dsdStreamElapsedSec = dsdStreamElapsedSec;
report.confirmedCandidateCount = nnz(confirmedMask);
report.confirmedCandidateRanks = confirmedCandidateRanks;
report.identifiedStandards = identifiedStandards;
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
