function [syncHits, searchReport] = findSyncHits(iq, inputSampleRateHz, frequencyOffsetHz, receiverConfig)
%FINDSYNCHITS 从复数IQ搜索TETRA DMO DSB并验证其中的SCH/S。
%
% 输入IQ先变为72 kS/s和4 sample/symbol。多个定时相位及四种频谱/
% bit顺序假设都只用38 bit训练序列建立候选，最终必须通过固定字段和
% SCH/S的RCPC、块码、尾bit及DMAC-SYNC字段约束。

protocol = sigproc.recognition.tetra_dmo.protocol();
[resampleUp, resampleDown] = rationalRate(protocol.frontendSampleRateHz, inputSampleRateHz);
if resampleUp == resampleDown
    resampledIq = double(iq(:));
else
    resampledIq = resample(double(iq(:)), resampleUp, resampleDown);
end

sampleIndex = (0:numel(resampledIq) - 1).';
frequencyCorrectedIq = resampledIq .* exp(-1j * 2 * pi * frequencyOffsetHz * sampleIndex / protocol.frontendSampleRateHz);
matchedFilter = rcosdesign(receiverConfig.rrcRollOff, receiverConfig.rrcSpanSymbols, 4, 'sqrt');
matchedIq = conv(frequencyCorrectedIq, matchedFilter(:), 'same');

timingPhases = 0:receiverConfig.timingPhaseStepSamples:(4 - receiverConfig.timingPhaseStepSamples);
variantNames = {'STANDARD', 'CONJUGATE', 'SWAP_BITS', 'CONJUGATE_SWAP'};
hitCells = cell(0, 1);
bestTrainingBitErrors = numel(protocol.syncTrainingBits);

for timingPhase = timingPhases
    symbolPositions = (1 + timingPhase:4:numel(matchedIq)).';
    if numel(symbolPositions) < protocol.slotSymbolCount + 1
        continue;
    end
    recoveredSymbols = interp1((1:numel(matchedIq)).', matchedIq, symbolPositions, 'linear');
    differentialPhaseRad = angle(recoveredSymbols(2:end) .* conj(recoveredSymbols(1:end - 1)));
    transitionAmplitude = min(abs(recoveredSymbols(2:end)), abs(recoveredSymbols(1:end - 1)));

    for variantIndex = 1:numel(variantNames)
        [decisionBits, phaseOffsetRad] = decideBits(differentialPhaseRad, transitionAmplitude, variantNames{variantIndex});
        trainingErrorsByStart = hammingDistanceByStart(decisionBits, protocol.syncTrainingBits);
        bestTrainingBitErrors = min(bestTrainingBitErrors, min(trainingErrorsByStart));
        candidateStarts = localMinimaAtThreshold(trainingErrorsByStart, receiverConfig.maximumSyncTrainingBitErrors);

        for candidateIndex = 1:numel(candidateStarts)
            hit = verifyCandidate(decisionBits, candidateStarts(candidateIndex), trainingErrorsByStart(candidateStarts(candidateIndex)), ...
                timingPhase, variantNames{variantIndex}, phaseOffsetRad, protocol, receiverConfig);
            hitCells{end + 1, 1} = hit; %#ok<AGROW>
        end
    end
end

if isempty(hitCells)
    syncHits = repmat(emptySyncHit(), 0, 1);
else
    syncHits = vertcat(hitCells{:});
    rank = [[syncHits.validationPassed].' * -1, [syncHits.totalFixedBitErrors].', [syncHits.validationErrorCount].', [syncHits.slotStartBit].'];
    [~, order] = sortrows(rank, [1 2 3 4]);
    syncHits = syncHits(order);
end

searchReport.syncCandidateCount = numel(syncHits);
searchReport.verifiedSyncCount = nnz([syncHits.validationPassed]);
searchReport.bestTrainingBitErrors = bestTrainingBitErrors;
searchReport.resampledSampleCount = numel(resampledIq);
end

function [decisionBits, phaseOffsetRad] = decideBits(differentialPhaseRad, transitionAmplitude, variantName)
if startsWith(variantName, 'CONJUGATE')
    observedPhaseRad = -differentialPhaseRad;
else
    observedPhaseRad = differentialPhaseRad;
end

% pi/4-DQPSK四个理想相位乘4后都落在-pi。按相邻symbol幅度加权的
% 四次方均值可在未知数据内容下直接估计公共相位偏移。
weights = transitionAmplitude .^ 2;
weightedPhasor = sum(weights .* exp(1j * 4 * observedPhaseRad));
phaseOffsetRad = wrapToPi(angle(weightedPhasor) - pi) / 4;
correctedPhaseRad = wrapToPi(observedPhaseRad - phaseOffsetRad);
phaseCentersRad = [-3; -1; 1; 3] * pi / 4;
phaseDistanceRad = abs(wrapToPi(correctedPhaseRad - phaseCentersRad.'));
[~, centerIndex] = min(phaseDistanceRad, [], 2);

bitPairs = logical([1 1; 1 0; 0 0; 0 1]);
bitPairs = bitPairs(centerIndex, :);
if endsWith(variantName, 'SWAP_BITS')
    bitPairs = bitPairs(:, [2 1]);
end
decisionBits = reshape(bitPairs.', [], 1);
end

function errors = hammingDistanceByStart(bits, templateBits)
bits = double(bits(:));
templateBits = double(templateBits(:));
templateLength = numel(templateBits);
windowOneCount = conv(bits, ones(templateLength, 1), 'valid');
matchedOneCount = conv(bits, flipud(templateBits), 'valid');
errors = round(windowOneCount + sum(templateBits) - 2 * matchedOneCount);
end

function candidateStarts = localMinimaAtThreshold(errors, maximumErrors)
leftErrors = [inf; errors(1:end - 1)];
rightErrors = [errors(2:end); inf];
candidateStarts = find(errors <= maximumErrors & errors <= leftErrors & errors <= rightErrors);
if numel(candidateStarts) > 40
    [~, order] = sortrows([errors(candidateStarts), candidateStarts], [1 2]);
    candidateStarts = candidateStarts(order(1:40));
end
end

function hit = verifyCandidate(decisionBits, trainingStartBit, trainingBitErrors, timingPhase, variantName, phaseOffsetRad, protocol, receiverConfig)
slotStartBit = trainingStartBit - protocol.syncTrainingStartBit + 1;
slotEndBit = slotStartBit + protocol.slotBitCount - 1;

hit = emptySyncHit();
hit.slotStartBit = slotStartBit;
hit.trainingStartBit = trainingStartBit;
hit.syncTimeSec = max(0, (ceil(slotStartBit / 2) - 1) / protocol.symbolRateHz);
hit.timingPhaseSamples = timingPhase;
hit.decisionVariant = variantName;
hit.phaseOffsetRad = phaseOffsetRad;
hit.syncBitErrors = trainingBitErrors;
hit.syncScore = 1 - trainingBitErrors / numel(protocol.syncTrainingBits);

if slotStartBit < 1 || slotEndBit > numel(decisionBits)
    hit.reason = 'tetra_dmo_slot_incomplete_at_signal_boundary';
    return;
end

slotBits = decisionBits(slotStartBit:slotEndBit);
preambleEndBit = protocol.preambleStartBit + numel(protocol.preambleBits) - 1;
frequencyEndBit = protocol.frequencyStartBit + numel(protocol.frequencyBits) - 1;
trainingEndBit = protocol.syncTrainingStartBit + numel(protocol.syncTrainingBits) - 1;
tailEndBit = protocol.tailStartBit + numel(protocol.tailBits) - 1;

hit.preambleBitErrors = nnz(slotBits(protocol.preambleStartBit:preambleEndBit) ~= protocol.preambleBits);
hit.frequencyBitErrors = nnz(slotBits(protocol.frequencyStartBit:frequencyEndBit) ~= protocol.frequencyBits);
hit.trainingBitErrors = nnz(slotBits(protocol.syncTrainingStartBit:trainingEndBit) ~= protocol.syncTrainingBits);
hit.tailBitErrors = nnz(slotBits(protocol.tailStartBit:tailEndBit) ~= protocol.tailBits);
hit.totalFixedBitErrors = hit.preambleBitErrors + hit.frequencyBitErrors + hit.trainingBitErrors + hit.tailBitErrors;

fixedFieldsPassed = hit.preambleBitErrors <= receiverConfig.maximumPreambleBitErrors && ...
    hit.frequencyBitErrors <= receiverConfig.maximumFrequencyBitErrors && ...
    hit.trainingBitErrors <= receiverConfig.maximumSyncTrainingBitErrors && ...
    hit.tailBitErrors <= receiverConfig.maximumTailBitErrors;
if ~fixedFieldsPassed
    hit.reason = 'tetra_dmo_fixed_burst_fields_failed';
    return;
end

schS = sigproc.recognition.tetra_dmo.decodeSchS(slotBits(protocol.schSStartBit:protocol.schSEndBit));
hit.validationPassed = schS.valid;
hit.validationType = 'SCH_S_RCPC_BLOCK_CODE_AND_DMAC_SYNC';
hit.validationErrorCount = schS.rcpcErrorCount + schS.blockCodeErrorCount + schS.tailBitErrorCount;
hit.systemCode = schS.systemCode;
hit.communicationType = schS.communicationType;
hit.abChannelUsage = schS.abChannelUsage;
hit.slotNumber = schS.slotNumber;
hit.frameNumber = schS.frameNumber;
hit.airInterfaceEncryptionState = schS.airInterfaceEncryptionState;
if hit.validationPassed
    hit.reason = 'tetra_dmo_dsb_and_sch_s_verified';
else
    hit.reason = 'tetra_dmo_sch_s_protocol_validation_failed';
end
end

function [up, down] = rationalRate(outputSampleRateHz, inputSampleRateHz)
up = round(outputSampleRateHz);
down = round(inputSampleRateHz);
commonFactor = gcd(up, down);
up = up / commonFactor;
down = down / commonFactor;
end

function value = wrapToPi(value)
value = mod(value + pi, 2 * pi) - pi;
end

function hit = emptySyncHit()
hit.slotStartBit = NaN;
hit.trainingStartBit = NaN;
hit.syncTimeSec = NaN;
hit.timingPhaseSamples = NaN;
hit.decisionVariant = '';
hit.phaseOffsetRad = NaN;
hit.syncScore = NaN;
hit.syncBitErrors = NaN;
hit.preambleBitErrors = NaN;
hit.frequencyBitErrors = NaN;
hit.trainingBitErrors = NaN;
hit.tailBitErrors = NaN;
hit.totalFixedBitErrors = inf;
hit.validationType = '';
hit.validationPassed = false;
hit.validationErrorCount = inf;
hit.systemCode = NaN;
hit.communicationType = NaN;
hit.abChannelUsage = NaN;
hit.slotNumber = NaN;
hit.frameNumber = NaN;
hit.airInterfaceEncryptionState = NaN;
hit.reason = 'not_verified';
end
