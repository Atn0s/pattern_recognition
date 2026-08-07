function dpmrResult = recognize(symbolView, receiverConfig, fsk2400Config)
%RECOGNIZE 使用Frame Sync和紧邻的受保护块确认dPMR候选。
%
% 本函数只恢复快速分类所需字段，不继续解析完整MI、HI、CCH或业务PDU。

protocol = sigproc.recognition.dpmr.protocol();
[syncHits, searchReport] = sigproc.recognition.dpmr.findSyncHits(symbolView, receiverConfig);

dpmrResult = emptyResult();
dpmrResult.recognitionImplemented = true;
dpmrResult.syncCandidateCount = searchReport.syncCandidateCount;
dpmrResult.verifiedSyncCount = searchReport.verifiedSyncCount;
dpmrResult.softSymbolCount = searchReport.softSymbolCount;
dpmrResult.maximumCorrelationBySync = searchReport.maximumCorrelationBySync;

confirmedIndex = find([syncHits.validationPassed], 1);
if isempty(confirmedIndex)
    if isempty(syncHits)
        dpmrResult.reason = 'no_dpmr_frame_sync_candidate';
    else
        dpmrResult.reason = 'dpmr_sync_candidates_failed_protected_block_validation';
    end
    return;
end

hit = syncHits(confirmedIndex);
dpmrResult.status = 'confirmed';
dpmrResult.standard = protocol.standard;
dpmrResult.validationPassed = true;
dpmrResult.trafficType = hit.trafficType;
dpmrResult.syncType = hit.syncType;
dpmrResult.syncScore = hit.softCorrelation;
dpmrResult.syncBitErrors = hit.syncBitErrors;
dpmrResult.syncTimeSec = hit.syncTimeSec;
dpmrResult.validationType = hit.validationType;
dpmrResult.validationErrorCount = hit.validationErrorCount;
dpmrResult.modulation = protocol.modulation;
dpmrResult.channelAccess = protocol.channelAccess;
dpmrResult.symbolRateHz = protocol.symbolRateHz;
dpmrResult.decoderSampleRateHz = protocol.decoderSampleRateHz;
dpmrResult.decoderLowpassCutoffHz = fsk2400Config.frontendLowpassCutoffHz;
dpmrResult.nominalChannelBandwidthHz = protocol.nominalChannelBandwidthHz;
dpmrResult.nominalDeviationHz = protocol.nominalOuterDeviationHz;
dpmrResult.reason = hit.reason;
dpmrResult.protocolParameters.frameNumber = hit.frameNumber;
dpmrResult.protocolParameters.communicationMode = hit.communicationMode;
dpmrResult.protocolParameters.communicationFormat = hit.communicationFormat;
dpmrResult.protocolParameters.messageType = hit.messageType;
dpmrResult.protocolParameters.endType = hit.endType;

% true表示当前鉴频频率轴与dPMR空口dibit映射相反。识别器已用带符号
% 频偏完成协议验证，后续FME适配器仍需据此选择-xd。
dpmrResult.protocolParameters.polarityInverted = hit.polarityInverted;
dpmrResult.protocolParameters.estimatedFrequencyStepHz = hit.estimatedFrequencyStepHz;
dpmrResult.protocolParameters.estimatedOuterDeviationHz = hit.estimatedOuterDeviationHz;
dpmrResult.protocolParameters.localSyncOffsetHz = hit.localOffsetHz;
dpmrResult.protocolParameters.syncCandidateCount = searchReport.syncCandidateCount;
end

function result = emptyResult()
result.status = 'unknown';
result.standard = 'UNKNOWN';
result.recognitionImplemented = false;
result.validationPassed = false;
result.syncCandidateCount = 0;
result.verifiedSyncCount = 0;
result.softSymbolCount = 0;
result.maximumCorrelationBySync = zeros(4, 1);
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
