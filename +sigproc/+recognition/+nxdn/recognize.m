function nxdnResult = recognize(symbolView, receiverConfig)
%RECOGNIZE 使用FSW、LICH和CRC保护功能信道确认NXDN96候选。

protocol = sigproc.recognition.nxdn.protocol();
[syncHits, searchReport] = sigproc.recognition.nxdn.findSyncHits(symbolView, receiverConfig);

nxdnResult = emptyResult();
nxdnResult.recognitionImplemented = true;
nxdnResult.syncCandidateCount = searchReport.syncCandidateCount;
nxdnResult.verifiedSyncCount = searchReport.verifiedSyncCount;
nxdnResult.softSymbolCount = searchReport.softSymbolCount;
nxdnResult.maximumSyncCorrelation = searchReport.maximumSyncCorrelation;

confirmedIndex = find([syncHits.validationPassed], 1);
if isempty(confirmedIndex)
    if isempty(syncHits)
        nxdnResult.reason = 'no_nxdn_frame_sync_candidate';
    else
        nxdnResult.reason = 'nxdn_sync_candidates_failed_protocol_validation';
    end
    return;
end

hit = syncHits(confirmedIndex);
nxdnResult.status = 'confirmed';
nxdnResult.standard = protocol.standard;
nxdnResult.validationPassed = true;
nxdnResult.trafficType = hit.trafficType;
nxdnResult.syncType = 'FRAME_SYNC_WORD';
nxdnResult.syncScore = hit.softCorrelation;
nxdnResult.syncBitErrors = hit.syncBitErrors;
nxdnResult.syncTimeSec = hit.syncTimeSec;
nxdnResult.validationType = hit.validationType;
nxdnResult.validationErrorCount = hit.validationErrorCount;
nxdnResult.modulation = protocol.modulation;
nxdnResult.channelAccess = protocol.channelAccess;
nxdnResult.symbolRateHz = protocol.symbolRateHz;
nxdnResult.decoderSampleRateHz = protocol.decoderSampleRateHz;
nxdnResult.decoderLowpassCutoffHz = receiverConfig.frontendLowpassCutoffHz;
nxdnResult.nominalChannelBandwidthHz = protocol.nominalChannelBandwidthHz;
nxdnResult.nominalDeviationHz = protocol.nominalOuterDeviationHz;
nxdnResult.reason = hit.reason;
nxdnResult.protocolParameters.lichValue = hit.lichValue;
nxdnResult.protocolParameters.rfChannelType = hit.rfChannelType;
nxdnResult.protocolParameters.functionalChannel = hit.functionalChannel;
nxdnResult.protocolParameters.direction = hit.direction;
nxdnResult.protocolParameters.ran = hit.ran;
nxdnResult.protocolParameters.structure = hit.structure;
nxdnResult.protocolParameters.estimatedFrequencyStepHz = abs(hit.signedFrequencyStepHz);
nxdnResult.protocolParameters.estimatedOuterDeviationHz = hit.estimatedOuterDeviationHz;
nxdnResult.protocolParameters.localSyncOffsetHz = hit.localOffsetHz;
nxdnResult.protocolParameters.spectrumPolarity = sign(hit.signedFrequencyStepHz);
nxdnResult.protocolParameters.syncCandidateCount = searchReport.syncCandidateCount;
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
