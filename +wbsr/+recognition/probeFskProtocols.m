function results = probeFskProtocols(iq, inputSampleRateHz, channelEstimate, family, definitions)
%PROBEFSKPROTOCOLS 用同步字和帧周期区分四种 4FSK 制式。
%
% DMR 与 P25 的滤波和鉴频参数相同，因此复用同一前端结果。各探针
% 只读共享波形，不执行 PDU、纠错码或协议状态机。

fskDefinitions = definitions(1:4);
results = repmat(wbsr.recognition.emptyProbeResult(fskDefinitions(1)), numel(fskDefinitions), 1);

if strcmp(family.name, 'pi4dqpsk')
    for definitionIndex = 1:numel(fskDefinitions)
        results(definitionIndex) = wbsr.recognition.emptyProbeResult(fskDefinitions(definitionIndex));
        results(definitionIndex).status = 'skipped';
        results(definitionIndex).reason = 'excluded_by_strong_pi4dqpsk_family_evidence';
    end
    return;
end

previousCutoffHz = NaN;
previousDeviationHz = NaN;
sharedFrontend = struct();
for definitionIndex = 1:numel(fskDefinitions)
    definition = fskDefinitions(definitionIndex);
    if definition.frontendCutoffHz ~= previousCutoffHz || definition.nominalDeviationHz ~= previousDeviationHz
        sharedFrontend = wbsr.recognition.fskDiscriminator(iq, inputSampleRateHz, channelEstimate.centerFrequencyOffsetHz, ...
            definition.frontendCutoffHz, definition.nominalDeviationHz);
        previousCutoffHz = definition.frontendCutoffHz;
        previousDeviationHz = definition.nominalDeviationHz;
    end

    evidence = wbsr.recognition.findSyncEvidence(sharedFrontend.normalizedLevels, definition);
    result = wbsr.recognition.emptyProbeResult(definition);
    result.evidenceType = 'normalized_sync_and_frame_periodicity';
    result.syncCount = evidence.syncCount;
    result.maximumSyncScore = evidence.maximumScore;
    result.periodicPairCount = evidence.periodicPairCount;
    result.periodicityRatio = evidence.periodicityRatio;
    result.residualFrequencyOffsetHz = channelEstimate.centerFrequencyOffsetHz;
    result.syncPositionsSec = (evidence.positions - 1) / definition.decoderSampleRateHz;

    countRatio = evidence.syncCount / definition.minimumSyncCount;
    scoreRatio = evidence.maximumScore / definition.minimumMaximumScore;
    pairRatio = evidence.periodicPairCount / definition.minimumPeriodicPairCount;
    periodicityRatio = evidence.periodicityRatio / definition.minimumPeriodicityRatio;
    evidenceRatios = [countRatio, scoreRatio, pairRatio, periodicityRatio];
    thresholdCompletion = mean(min(1, evidenceRatios));
    confirmationMargin = mean(min(2, evidenceRatios)) / 2;
    isConfirmed = countRatio >= 1 && scoreRatio >= 1 && pairRatio >= 1 && periodicityRatio >= 1;
    result.thresholdCompletion = thresholdCompletion;
    result.confirmationMargin = confirmationMargin;

    if isConfirmed
        result.status = 'confirmed';
        result.confidence = min(0.97, 0.80 + 0.15 * confirmationMargin + 0.02 * strcmp(family.name, 'fsk4'));
        result.reason = 'sync_repetition_matches_protocol_frame_period';
    elseif evidence.syncCount > 0
        result.status = 'candidate';
        result.confidence = min(0.74, 0.15 + 0.55 * thresholdCompletion);
        result.reason = 'sync_like_correlation_without_enough_periodic_repetition';
    end
    results(definitionIndex) = result;
end
end
