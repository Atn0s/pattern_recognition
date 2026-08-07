function tetraResult = recognize(iq, inputSampleRateHz, frequencyOffsetHz, receiverConfig)
%RECOGNIZE 确认TETRA DMO并输出同步参数，不生成外部解码器数据流。

protocol = sigproc.recognition.tetra_dmo.protocol();
[syncHits, searchReport] = sigproc.recognition.tetra_dmo.findSyncHits(iq, inputSampleRateHz, frequencyOffsetHz, receiverConfig);

tetraResult = emptyResult();
tetraResult.recognitionImplemented = true;
tetraResult.syncCandidateCount = searchReport.syncCandidateCount;
tetraResult.verifiedSyncCount = searchReport.verifiedSyncCount;
tetraResult.bestTrainingBitErrors = searchReport.bestTrainingBitErrors;

confirmedIndex = find([syncHits.validationPassed], 1);
if isempty(confirmedIndex)
    if isempty(syncHits)
        tetraResult.reason = 'no_tetra_dmo_sync_training_candidate';
    else
        tetraResult.reason = 'tetra_dmo_candidates_failed_sch_s_validation';
    end
    return;
end

hit = syncHits(confirmedIndex);
tetraResult.status = 'confirmed';
tetraResult.standard = protocol.standard;
tetraResult.validationPassed = true;
tetraResult.trafficType = 'CONTROL';
tetraResult.syncType = 'DMO_DSB_SYNC';
tetraResult.syncScore = hit.syncScore;
tetraResult.syncBitErrors = hit.syncBitErrors;
tetraResult.syncTimeSec = hit.syncTimeSec;
tetraResult.validationType = hit.validationType;
tetraResult.validationErrorCount = hit.validationErrorCount;
tetraResult.modulation = protocol.modulation;
tetraResult.channelAccess = protocol.channelAccess;
tetraResult.symbolRateHz = protocol.symbolRateHz;
tetraResult.decoderSampleRateHz = protocol.frontendSampleRateHz;
tetraResult.decoderLowpassCutoffHz = NaN;
tetraResult.nominalChannelBandwidthHz = protocol.nominalChannelBandwidthHz;
tetraResult.nominalDeviationHz = NaN;
tetraResult.reason = hit.reason;
tetraResult.protocolParameters.systemCode = hit.systemCode;
tetraResult.protocolParameters.communicationType = hit.communicationType;
tetraResult.protocolParameters.abChannelUsage = hit.abChannelUsage;
tetraResult.protocolParameters.slotNumber = hit.slotNumber;
tetraResult.protocolParameters.frameNumber = hit.frameNumber;
tetraResult.protocolParameters.airInterfaceEncryptionState = hit.airInterfaceEncryptionState;
tetraResult.protocolParameters.decisionVariant = hit.decisionVariant;
tetraResult.protocolParameters.timingPhaseSamples = hit.timingPhaseSamples;
tetraResult.protocolParameters.differentialPhaseOffsetRad = hit.phaseOffsetRad;
tetraResult.protocolParameters.fixedFieldBitErrors = hit.totalFixedBitErrors;
tetraResult.protocolParameters.syncCandidateCount = searchReport.syncCandidateCount;
end

function result = emptyResult()
result.status = 'unknown';
result.standard = 'UNKNOWN';
result.recognitionImplemented = false;
result.validationPassed = false;
result.syncCandidateCount = 0;
result.verifiedSyncCount = 0;
result.bestTrainingBitErrors = NaN;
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
