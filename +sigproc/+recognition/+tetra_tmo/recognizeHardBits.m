function tetraResult = recognizeHardBits(hardDecision, receiverConfig)
%RECOGNIZEHARDBITS 以首个通过 CRC 的 BSCH 快速确认 TETRA TMO。
%
% hardDecision.bits 是 B×1 logical，bitStart/End 使用零基半开范围。
% 输出顶层字段与其它 sigproc 协议识别结果保持一致。

protocol = sigproc.recognition.tetra_tmo.protocol();
[syncHits, searchReport] = sigproc.recognition.tetra_tmo.findSyncHits(hardDecision.bits, receiverConfig);

tetraResult = emptyResult();
tetraResult.recognitionImplemented = true;
tetraResult.syncCandidateCount = searchReport.syncCandidateCount;
tetraResult.verifiedSyncCount = searchReport.verifiedSyncCount;
tetraResult.bestTrainingBitErrors = searchReport.bestTrainingBitErrors;

confirmedIndex = find([syncHits.validationPassed], 1);
if isempty(confirmedIndex)
    if isempty(syncHits)
        tetraResult.reason = 'no_tetra_tmo_sync_training_candidate';
    elseif any([syncHits.dmoConflictDetected])
        tetraResult.reason = 'tetra_tmo_candidates_rejected_as_tetra_dmo_dsb';
    else
        tetraResult.reason = 'tetra_tmo_sync_candidates_failed_bsch_crc';
    end
    return;
end

hit = syncHits(confirmedIndex);
tetraResult.status = 'confirmed';
tetraResult.standard = protocol.standard;
tetraResult.validationPassed = true;
tetraResult.trafficType = 'CONTROL';
tetraResult.syncType = 'TMO_SB_SYNC';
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
tetraResult.protocolParameters.colourCode = hit.colourCode;
tetraResult.protocolParameters.slotNumber = hit.slotNumber;
tetraResult.protocolParameters.frameNumber = hit.frameNumber;
tetraResult.protocolParameters.multiframeNumber = hit.multiframeNumber;
tetraResult.protocolParameters.sharingMode = hit.sharingMode;
tetraResult.protocolParameters.reservedFrames = hit.reservedFrames;
tetraResult.protocolParameters.uPlaneDtx = hit.uPlaneDtx;
tetraResult.protocolParameters.frame18Extension = hit.frame18Extension;
tetraResult.protocolParameters.mcc = hit.mcc;
tetraResult.protocolParameters.mnc = hit.mnc;
tetraResult.protocolParameters.mandatoryBschMapping = hit.mandatoryBschMapping;
tetraResult.protocolParameters.bschCrcResidual = hit.crcResidual;
tetraResult.protocolParameters.bschExpectedCrcResidual = hit.expectedCrcResidual;
tetraResult.protocolParameters.bschTailBitErrorCount = hit.tailBitErrorCount;
tetraResult.protocolParameters.rcpcReencodeBitErrors = hit.rcpcErrorCount;
tetraResult.protocolParameters.hardDecisionBitStart = uint64(hit.slotStartBitIndex - 1);
tetraResult.protocolParameters.decisionVariant = hardDecision.variant;
tetraResult.protocolParameters.differentialPhaseOffsetRad = hardDecision.phaseOffsetRad;
tetraResult.protocolParameters.meanDecisionDistanceRad = hardDecision.meanDecisionDistanceRad;
tetraResult.protocolParameters.frequencyOffsetHz = hardDecision.frequencyOffsetHz;
tetraResult.protocolParameters.syncCandidateCount = searchReport.syncCandidateCount;
tetraResult.protocolParameters.processedSyncCandidateCount = searchReport.processedSyncCandidateCount;
tetraResult.protocolParameters.dmoConflictDetected = hit.dmoConflictDetected;
tetraResult.protocolParameters.dmoPreambleBitErrors = hit.dmoPreambleBitErrors;
tetraResult.protocolParameters.dmoFrequencyBitErrors = hit.dmoFrequencyBitErrors;
tetraResult.protocolParameters.dmoTailBitErrors = hit.dmoTailBitErrors;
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
