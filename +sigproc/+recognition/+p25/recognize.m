function p25Result = recognize(symbolView, receiverConfig, fsk4800Config)
%RECOGNIZE 使用Frame Sync和受BCH保护的NID确认P25 Phase 1。
%
% 本函数只恢复NAC、DUID和接收参数，不继续解析HDU、LDU或业务PDU。

protocol = sigproc.recognition.p25.protocol();
[syncHits, searchReport] = sigproc.recognition.p25.findSyncHits(symbolView, receiverConfig);

p25Result = emptyResult();
p25Result.recognitionImplemented = true;
p25Result.syncCandidateCount = searchReport.syncCandidateCount;
p25Result.verifiedSyncCount = searchReport.verifiedSyncCount;
p25Result.softSymbolCount = searchReport.softSymbolCount;
p25Result.maximumSyncCorrelation = searchReport.maximumSyncCorrelation;

confirmedIndex = find([syncHits.validationPassed], 1);
if isempty(confirmedIndex)
    if isempty(syncHits)
        p25Result.reason = 'no_p25_frame_sync_candidate';
    else
        p25Result.reason = 'p25_sync_candidates_failed_nid_validation';
    end
    return;
end

hit = syncHits(confirmedIndex);
p25Result.status = 'confirmed';
p25Result.standard = protocol.standard;
p25Result.validationPassed = true;
p25Result.trafficType = hit.trafficType;
p25Result.syncType = 'FRAME_SYNC';
p25Result.syncScore = hit.softCorrelation;
p25Result.syncBitErrors = hit.syncBitErrors;
p25Result.syncTimeSec = hit.syncTimeSec;
p25Result.validationType = hit.validationType;
p25Result.validationErrorCount = hit.validationErrorCount;
p25Result.modulation = protocol.modulation;
p25Result.channelAccess = protocol.channelAccess;
p25Result.symbolRateHz = protocol.symbolRateHz;
p25Result.decoderSampleRateHz = protocol.decoderSampleRateHz;
p25Result.decoderLowpassCutoffHz = fsk4800Config.frontendLowpassCutoffHz;
p25Result.nominalChannelBandwidthHz = protocol.nominalChannelBandwidthHz;
p25Result.nominalDeviationHz = protocol.nominalOuterDeviationHz;
p25Result.reason = hit.reason;
p25Result.protocolParameters.nac = hit.nac;
p25Result.protocolParameters.duid = hit.duid;
p25Result.protocolParameters.duidName = hit.duidName;
p25Result.protocolParameters.statusDibit = hit.statusDibit;
p25Result.protocolParameters.bchCorrectedBitCount = hit.bchCorrectedBitCount;
p25Result.protocolParameters.parityBitErrorCount = hit.parityBitErrorCount;
p25Result.protocolParameters.estimatedFrequencyStepHz = hit.estimatedFrequencyStepHz;
p25Result.protocolParameters.estimatedOuterDeviationHz = hit.estimatedOuterDeviationHz;
p25Result.protocolParameters.localSyncOffsetHz = hit.localOffsetHz;
p25Result.protocolParameters.syncCandidateCount = searchReport.syncCandidateCount;
end

function result = emptyResult()
result.status = 'unknown';
result.standard = 'UNKNOWN';
result.recognitionImplemented = false;
result.validationPassed = false;
result.syncCandidateCount = 0;
result.verifiedSyncCount = 0;
result.softSymbolCount = 0;
result.maximumSyncCorrelation = 0;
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
