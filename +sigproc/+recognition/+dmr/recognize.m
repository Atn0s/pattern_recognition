function dmrResult = recognize(symbolView, receiverConfig, fsk4800Config)
%RECOGNIZE 使用协议同步和最短保护字段确认一个DMR候选。
%
% symbolView是候选信道共用的4.8 ksymbol/s软符号流。本函数不依赖
% 同步重复周期，也不解完整PDU。Voice由严格48 bit同步确认；Data
% 还需Golay(20,8) Slot Type通过。

protocol = sigproc.recognition.dmr.protocol();
[syncHits, searchReport] = sigproc.recognition.dmr.findSyncHits(symbolView, receiverConfig);

dmrResult = emptyResult();
dmrResult.recognitionImplemented = true;
dmrResult.syncCandidateCount = searchReport.syncCandidateCount;
dmrResult.verifiedSyncCount = searchReport.verifiedSyncCount;
dmrResult.softSymbolCount = searchReport.softSymbolCount;
dmrResult.maximumCorrelationBySync = searchReport.maximumCorrelationBySync;

confirmedIndex = find([syncHits.validationPassed], 1);
if isempty(confirmedIndex)
    if isempty(syncHits)
        dmrResult.reason = 'no_dmr_sync_candidate';
    else
        dmrResult.reason = 'dmr_sync_candidates_failed_protocol_validation';
    end
    return;
end

hit = syncHits(confirmedIndex);
dmrResult.status = 'confirmed';
dmrResult.standard = protocol.standard;
dmrResult.validationPassed = true;
dmrResult.trafficType = hit.trafficType;
dmrResult.syncType = hit.syncType;
dmrResult.syncScore = hit.softCorrelation;
dmrResult.syncBitErrors = hit.syncBitErrors;
dmrResult.syncTimeSec = hit.syncTimeSec;
dmrResult.validationType = hit.validationType;
dmrResult.validationErrorCount = hit.validationErrorCount;
dmrResult.modulation = protocol.modulation;
dmrResult.channelAccess = protocol.channelAccess;
dmrResult.symbolRateHz = protocol.symbolRateHz;
dmrResult.decoderSampleRateHz = protocol.decoderSampleRateHz;
dmrResult.decoderLowpassCutoffHz = fsk4800Config.frontendLowpassCutoffHz;
dmrResult.nominalChannelBandwidthHz = protocol.nominalChannelBandwidthHz;
dmrResult.nominalDeviationHz = protocol.nominalOuterDeviationHz;
dmrResult.reason = hit.reason;
dmrResult.protocolParameters.sourceType = hit.sourceType;
dmrResult.protocolParameters.directTimeslot = hit.directTimeslot;
dmrResult.protocolParameters.colourCode = hit.colourCode;
dmrResult.protocolParameters.dataType = hit.dataType;
dmrResult.protocolParameters.dataTypeName = hit.dataTypeName;
dmrResult.protocolParameters.estimatedFrequencyStepHz = hit.estimatedFrequencyStepHz;
dmrResult.protocolParameters.estimatedOuterDeviationHz = hit.estimatedOuterDeviationHz;
dmrResult.protocolParameters.localSyncOffsetHz = hit.localOffsetHz;
dmrResult.protocolParameters.syncCandidateCount = searchReport.syncCandidateCount;
end

function result = emptyResult()
result.status = 'unknown';
result.standard = 'UNKNOWN';
result.recognitionImplemented = false;
result.validationPassed = false;
result.syncCandidateCount = 0;
result.verifiedSyncCount = 0;
result.softSymbolCount = 0;
result.maximumCorrelationBySync = zeros(9, 1);
result.trafficType = '';
result.syncType = '';
result.syncScore = NaN;
result.syncBitErrors = NaN;
result.syncTimeSec = NaN;
result.validationType = '';
result.validationErrorCount = NaN;
result.protocolParameters = struct();
result.modulation = '';
result.channelAccess = '';
result.symbolRateHz = NaN;
result.decoderSampleRateHz = NaN;
result.decoderLowpassCutoffHz = NaN;
result.nominalChannelBandwidthHz = NaN;
result.nominalDeviationHz = NaN;
result.reason = 'not_processed';
end
