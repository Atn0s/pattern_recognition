function [frequencySearch, channelizedSignal, report] = previewPsdDdcFile(sourcePath, cfg)
%PREVIEWPSDDDCFILE 用两遍式快速频率搜索提取一个完整时长的窄带候选。
%
% 第一遍只累积整段录制的平均 PSD 并形成候选频带；第二遍重新读取
% 文件，只对选中候选执行 Direct DDC。现有 CFAR/Region/Tracker 链路
% 不参与本函数。

if nargin < 2
    cfg = wbsr.defaultConfig();
end

totalTimer = tic;
[capture, processedSourceSampleCount, frequencySearch, searchReport] = wbsr.pipeline.searchPsdCandidatesFile(sourcePath, cfg);

if frequencySearch.candidateCount > 0
    selectedCandidate = frequencySearch.candidates(cfg.ddc.selectedCandidateRank);
    frequencySearch.selectedCandidateRank = selectedCandidate.rank;
    [selectedSignals, extractionReport] = wbsr.extraction.extractPsdCandidatesFile(capture, processedSourceSampleCount, selectedCandidate, cfg);
    channelizedSignal = selectedSignals(1);
    ddcReport = extractionReport.candidateReports(1);
    ddcElapsedSec = extractionReport.elapsedSec;
else
    frequencySearch.selectedCandidateRank = 0;
    channelizedSignal = emptyChannelizedSignal();
    ddcReport = emptyDdcReport(capture);
    ddcElapsedSec = 0;
end

if cfg.display.showFigure
    wbsr.viz.plotPsdDdcPreview(capture, frequencySearch, channelizedSignal, cfg.display);
end

processedDurationSec = double(processedSourceSampleCount) / capture.sampleRateHz;
report.capture = capture;
report.processedSourceSampleCount = processedSourceSampleCount;
report.processedDurationSec = processedDurationSec;
report.psdFrameCount = searchReport.psdFrameCount;
report.psdNfft = searchReport.psdNfft;
report.psdOverlapSamples = searchReport.psdOverlapSamples;
report.psdHopSamples = searchReport.psdHopSamples;
report.psdDiscardedTailSampleCount = searchReport.psdDiscardedTailSampleCount;
report.candidateCount = frequencySearch.candidateCount;
report.selectedCandidateRank = frequencySearch.selectedCandidateRank;
report.ddc = ddcReport;
report.psdElapsedSec = searchReport.psdElapsedSec;
report.ddcElapsedSec = ddcElapsedSec;
report.elapsedSec = toc(totalTimer);
report.figureWasDisplayed = cfg.display.showFigure;
end

function channelizedSignal = emptyChannelizedSignal()
% 无候选时返回明确的空窄带结果，不能强制选择最大谱峰。
channelizedSignal.candidateRank = 0;
channelizedSignal.candidatePowerAboveFloorDb = NaN;
channelizedSignal.candidatePeakPowerDb = NaN;
channelizedSignal.iq = complex(single(zeros(0, 1)));
channelizedSignal.sampleRateHz = 0;
channelizedSignal.centerRfFrequencyHz = NaN;
channelizedSignal.channelBandwidthHz = 0;
channelizedSignal.estimatedBandwidthHz = NaN;
channelizedSignal.sourceSampleStart = uint64(0);
channelizedSignal.sourceSampleEnd = uint64(0);
channelizedSignal.outputSampleCount = uint64(0);
channelizedSignal.durationSec = 0;
channelizedSignal.decimationFactor = 0;
end

function report = emptyDdcReport(capture)
% 保持 report 字段稳定，让调用方能够直接判断 outputSampleCount。
report.processedSourceSampleCount = uint64(0);
report.outputSampleCount = uint64(0);
report.discardedInputTailSampleCount = uint64(0);
report.decimationFactor = 0;
report.processingBlockInputSampleCount = 0;
report.processingBlockOutputSampleCount = 0;
report.inputSampleRateHz = capture.sampleRateHz;
report.outputSampleRateHz = 0;
report.centerRfFrequencyHz = NaN;
report.centerFrequencyOffsetHz = NaN;
report.channelBandwidthHz = 0;
report.passbandRippleDb = NaN;
report.stopbandAttenuationDb = NaN;
end
