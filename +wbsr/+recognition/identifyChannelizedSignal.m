function identification = identifyChannelizedSignal(channelizedSignal, recognitionConfig)
%IDENTIFYCHANNELIZEDSIGNAL 识别一个已下变频候选的物理层制式。
%
% 输出只表示调制、同步字和帧周期证据，不执行 PDU、CRC 或 FEC 解码。
% 识别探针彼此独立，但共享重采样和鉴频前端以降低短文件固定开销。

if nargin < 2
    recognitionConfig.maximumAnalysisSec = 1.5;
end

identification = emptyIdentification();
if isempty(channelizedSignal.iq)
    identification.reason = 'empty_channelized_signal';
    return;
end

[analysisIq, analysisSampleStart] = selectAnalysisWindow(channelizedSignal.iq, channelizedSignal.sampleRateHz, recognitionConfig.maximumAnalysisSec);
if numel(analysisIq) < 4096
    identification.reason = 'analysis_window_too_short';
    return;
end

searchHalfWidthHz = min(18e3, 0.45 * channelizedSignal.channelBandwidthHz);
channelEstimate = wbsr.recognition.estimateChannelParameters(analysisIq, channelizedSignal.sampleRateHz, searchHalfWidthHz);
family = wbsr.recognition.modulationFamily(analysisIq, channelizedSignal.sampleRateHz);
definitions = wbsr.recognition.protocolDefinitions();
fskResults = wbsr.recognition.probeFskProtocols(analysisIq, channelizedSignal.sampleRateHz, channelEstimate, family, definitions);
tetraResult = wbsr.recognition.probeTetra(analysisIq, channelizedSignal.sampleRateHz, channelEstimate, family, definitions(5));
probeResults = [fskResults; tetraResult];

identification.status = 'unknown';
identification.standard = 'UNKNOWN';
identification.confidence = 0;
identification.confidenceMeaning = 'heuristic_evidence_score_not_probability';
identification.candidateRank = channelizedSignal.candidateRank;
identification.candidatePowerAboveFloorDb = channelizedSignal.candidatePowerAboveFloorDb;
identification.modulationFamily = family.name;
identification.familyConfidence = family.confidence;
identification.familyFeatures = family;
identification.coarseCenterRfFrequencyHz = channelizedSignal.centerRfFrequencyHz;
identification.coarseEstimatedBandwidthHz = channelizedSignal.estimatedBandwidthHz;
identification.refinedEstimatedBandwidthHz = channelEstimate.estimatedBandwidthHz;
identification.residualFrequencyOffsetHz = channelEstimate.centerFrequencyOffsetHz;
identification.estimatedCarrierRfFrequencyHz = channelizedSignal.centerRfFrequencyHz + channelEstimate.centerFrequencyOffsetHz;
identification.analysisSampleStart = uint64(analysisSampleStart);
identification.analysisSampleEnd = uint64(analysisSampleStart + numel(analysisIq));
identification.analysisStartSec = analysisSampleStart / channelizedSignal.sampleRateHz;
identification.analysisEndSec = (analysisSampleStart + numel(analysisIq)) / channelizedSignal.sampleRateHz;
identification.probeResults = probeResults;

confirmedIndices = find(strcmp({probeResults.status}, 'confirmed'));
candidateIndices = find(strcmp({probeResults.status}, 'candidate'));
if numel(confirmedIndices) == 1
    identification = applyWinner(identification, probeResults(confirmedIndices), 'confirmed');
elseif numel(confirmedIndices) > 1
    identification.status = 'ambiguous';
    identification.candidateStandards = {probeResults(confirmedIndices).standard};
    identification.confidence = max([probeResults(confirmedIndices).confidence]);
    identification.reason = 'multiple_protocols_reached_confirmation_threshold';
elseif ~isempty(candidateIndices)
    [~, bestCandidateOffset] = max([probeResults(candidateIndices).confidence]);
    identification = applyWinner(identification, probeResults(candidateIndices(bestCandidateOffset)), 'candidate');
else
    identification.reason = 'no_sync_and_periodicity_confirmation';
end
end

function [analysisIq, analysisSampleStart] = selectAnalysisWindow(iq, sampleRateHz, maximumAnalysisSec)
maximumAnalysisSampleCount = round(maximumAnalysisSec * sampleRateHz);
if numel(iq) <= maximumAnalysisSampleCount
    analysisIq = iq(:);
    analysisSampleStart = 0;
    return;
end

% 较长录制只用 10 ms 分块功率选择一个连续窗口。它遍历一次窄带 IQ，
% 不生成时频矩阵，也不会遗漏位于文件后部的主要发射时段。
powerBlockSampleCount = max(1, round(10e-3 * sampleRateHz));
completeBlockCount = floor(numel(iq) / powerBlockSampleCount);
completeIq = iq(1:completeBlockCount * powerBlockSampleCount);
blockPowerLinear = mean(reshape(abs(completeIq) .^ 2, powerBlockSampleCount, completeBlockCount), 1);
analysisBlockCount = max(1, floor(maximumAnalysisSampleCount / powerBlockSampleCount));
windowPowerLinear = conv(blockPowerLinear, ones(1, analysisBlockCount), 'valid');
[~, bestWindowIndex] = max(windowPowerLinear);
analysisSampleStart = (bestWindowIndex - 1) * powerBlockSampleCount;
analysisSampleEnd = min(numel(iq), analysisSampleStart + maximumAnalysisSampleCount);
analysisIq = iq(analysisSampleStart + 1:analysisSampleEnd);
end

function identification = applyWinner(identification, winner, status)
identification.status = status;
identification.standard = winner.standard;
identification.confidence = winner.confidence;
identification.confidenceMeaning = winner.confidenceMeaning;
identification.modulation = winner.modulation;
identification.channelAccess = winner.channelAccess;
identification.symbolRateHz = winner.symbolRateHz;
identification.decoderSampleRateHz = winner.decoderSampleRateHz;
identification.samplesPerSymbol = winner.samplesPerSymbol;
identification.nominalChannelBandwidthHz = winner.nominalChannelBandwidthHz;
identification.nominalDeviationHz = winner.nominalDeviationHz;
identification.framePeriodSec = winner.framePeriodSec;
identification.residualFrequencyOffsetHz = winner.residualFrequencyOffsetHz;
identification.estimatedCarrierRfFrequencyHz = identification.coarseCenterRfFrequencyHz + winner.residualFrequencyOffsetHz;
identification.evidenceType = winner.evidenceType;
identification.reason = winner.reason;
identification.candidateStandards = {winner.standard};
end

function identification = emptyIdentification()
identification.status = 'unknown';
identification.standard = 'UNKNOWN';
identification.confidence = 0;
identification.confidenceMeaning = 'heuristic_evidence_score_not_probability';
identification.candidateRank = 0;
identification.candidatePowerAboveFloorDb = NaN;
identification.modulation = '';
identification.channelAccess = '';
identification.symbolRateHz = NaN;
identification.decoderSampleRateHz = NaN;
identification.samplesPerSymbol = NaN;
identification.nominalChannelBandwidthHz = NaN;
identification.nominalDeviationHz = NaN;
identification.framePeriodSec = NaN;
identification.modulationFamily = 'uncertain';
identification.familyConfidence = 0;
identification.familyFeatures = struct();
identification.coarseCenterRfFrequencyHz = NaN;
identification.estimatedCarrierRfFrequencyHz = NaN;
identification.residualFrequencyOffsetHz = NaN;
identification.coarseEstimatedBandwidthHz = NaN;
identification.refinedEstimatedBandwidthHz = NaN;
identification.analysisSampleStart = uint64(0);
identification.analysisSampleEnd = uint64(0);
identification.analysisStartSec = 0;
identification.analysisEndSec = 0;
identification.evidenceType = '';
identification.candidateStandards = {};
identification.probeResults = repmat(struct(), 0, 1);
identification.reason = 'not_processed';
end
