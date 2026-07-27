function result = emptyProbeResult(definition)
%EMPTYPROBERESULT 建立所有制式探针共用的固定输出字段。

result.standard = definition.standard;
result.status = 'no_evidence';
result.confidence = 0;
result.confidenceMeaning = 'heuristic_evidence_score_not_probability';
result.thresholdCompletion = 0;
result.confirmationMargin = 0;
result.modulation = definition.modulation;
result.channelAccess = definition.channelAccess;
result.symbolRateHz = definition.symbolRateHz;
result.decoderSampleRateHz = definition.decoderSampleRateHz;
result.samplesPerSymbol = definition.samplesPerSymbol;
result.nominalChannelBandwidthHz = definition.nominalChannelBandwidthHz;
result.nominalDeviationHz = definition.nominalDeviationHz;
result.framePeriodSec = definition.framePeriodSec;
result.evidenceType = '';
result.syncCount = 0;
result.maximumSyncScore = 0;
result.periodicPairCount = 0;
result.periodicityRatio = 0;
result.timingErrorRad = NaN;
result.residualFrequencyOffsetHz = NaN;
result.minimumSyncErrors = NaN;
result.syncPositionsSec = zeros(0, 1);
result.reason = 'no_protocol_evidence';
end
