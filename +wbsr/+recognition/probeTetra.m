function result = probeTetra(iq, inputSampleRateHz, channelEstimate, family, definition)
%PROBETETRA 用 pi/4-DQPSK 定时和 DMO 同步训练序列确认 TETRA。
%
% 这里只恢复差分硬判决 bit 并检查 38 bit 同步训练序列是否按
% 510 bit 时隙周期重复，不进入去交织、FEC 或 MAC/PDU 解析。

result = wbsr.recognition.emptyProbeResult(definition);
if strcmp(family.name, 'fsk4')
    result.status = 'skipped';
    result.reason = 'excluded_by_strong_4fsk_family_evidence';
    return;
end

targetSampleRateHz = definition.decoderSampleRateHz;
[resampleUp, resampleDown] = rationalRate(targetSampleRateHz, inputSampleRateHz);
if resampleUp == resampleDown
    resampledIq = double(iq(:));
else
    resampledIq = resample(double(iq(:)), resampleUp, resampleDown);
end

sampleIndex = (0:numel(resampledIq) - 1).';
coarseCorrectedIq = resampledIq .* exp(-1j * 2 * pi * channelEstimate.centerFrequencyOffsetHz * sampleIndex / targetSampleRateHz);

% rcosdesign 的 span 是总符号跨度。20 表示中心两侧各保留 10 个
% 符号，与旧物理层实验的 RRC 支撑范围一致。
rootRaisedCosineTaps = rcosdesign(0.35, 20, definition.samplesPerSymbol, 'sqrt');
matchedIq = filter(rootRaisedCosineTaps, 1, coarseCorrectedIq);
firstTiming = searchTiming(matchedIq, definition.samplesPerSymbol);
additionalFrequencyOffsetHz = firstTiming.phaseOffsetRad * definition.symbolRateHz / (2 * pi);

if abs(additionalFrequencyOffsetHz) >= 3 && abs(additionalFrequencyOffsetHz) <= 2500
    correctedIq = coarseCorrectedIq .* exp(-1j * 2 * pi * additionalFrequencyOffsetHz * sampleIndex / targetSampleRateHz);
    matchedIq = filter(rootRaisedCosineTaps, 1, correctedIq);
    timing = searchTiming(matchedIq, definition.samplesPerSymbol);
else
    additionalFrequencyOffsetHz = 0;
    timing = firstTiming;
end

syncTrainingBits = logical([1 1 0 0 0 0 0 1 1 0 0 1 1 1 0 0 1 1 1 0 1 0 0 1 1 1 0 0 0 0 0 1 1 0 0 1 1 1].');
variantNames = {'standard', 'conjugate', 'swap_bits', 'conjugate_swap'};
bestVariantScore = -inf;
bestEvidence = emptyTrainingEvidence();
for variantIndex = 1:numel(variantNames)
    decisionBits = decideDifferentialBits(timing.symbols, timing.validTransitionMask, variantNames{variantIndex});
    evidence = findTrainingEvidence(decisionBits, syncTrainingBits);
    variantScore = 10000 * evidence.periodicPairCount + 100 * evidence.exactSyncCount + 10 * evidence.syncCount + evidence.maximumScore;
    if variantScore > bestVariantScore
        bestVariantScore = variantScore;
        bestEvidence = evidence;
    end
end

totalFrequencyOffsetHz = channelEstimate.centerFrequencyOffsetHz + additionalFrequencyOffsetHz;
result.evidenceType = 'tetra_dmo_sync_training_periodicity';
result.syncCount = bestEvidence.syncCount;
result.maximumSyncScore = bestEvidence.maximumScore;
result.periodicPairCount = bestEvidence.periodicPairCount;
result.periodicityRatio = bestEvidence.periodicityRatio;
result.timingErrorRad = timing.errorRad;
result.residualFrequencyOffsetHz = totalFrequencyOffsetHz;
result.minimumSyncErrors = bestEvidence.minimumErrors;
result.syncPositionsSec = (bestEvidence.positions - 1) / (2 * definition.symbolRateHz);

timingRatio = 0.12 / max(timing.errorRad, eps);
syncCountRatio = bestEvidence.syncCount / 3;
periodicPairRatio = bestEvidence.periodicPairCount / 2;
scoreRatio = bestEvidence.maximumScore / 0.92;
evidenceRatios = [timingRatio, syncCountRatio, periodicPairRatio, scoreRatio];
result.thresholdCompletion = mean(min(1, evidenceRatios));
result.confirmationMargin = mean(min(2, evidenceRatios)) / 2;

isConfirmed = all(evidenceRatios >= 1);
if isConfirmed
    result.status = 'confirmed';
    result.confidence = min(0.97, 0.80 + 0.15 * result.confirmationMargin + 0.02 * strcmp(family.name, 'pi4dqpsk'));
    result.reason = 'pi4dqpsk_timing_and_periodic_tetra_sync_training';
elseif strcmp(family.name, 'pi4dqpsk') && timing.errorRad <= 0.18
    result.status = 'candidate';
    result.confidence = min(0.74, 0.15 + 0.55 * result.thresholdCompletion);
    result.reason = 'pi4dqpsk_family_without_enough_periodic_tetra_training';
end
end

function timing = searchTiming(iq, samplesPerSymbol)
phaseGridSamples = 0:0.25:(samplesPerSymbol - 0.25);
phaseCentersRad = [-3; -1; 1; 3] * pi / 4;
bestErrorRad = inf;
timing = struct('symbols', complex(zeros(0, 1)), 'validTransitionMask', false(0, 1), 'phaseOffsetRad', 0, 'phaseSamples', NaN, 'errorRad', inf);

for phaseIndex = 1:numel(phaseGridSamples)
    symbols = sampleAtPhase(iq, samplesPerSymbol, phaseGridSamples(phaseIndex));
    if numel(symbols) < 8
        continue;
    end

    differentialPhaseRad = angle(symbols(2:end) .* conj(symbols(1:end - 1)));
    transitionAmplitude = min(abs(symbols(2:end)), abs(symbols(1:end - 1)));
    validTransitionMask = activeTransitions(transitionAmplitude);
    [phaseOffsetRad, phaseErrorRad] = bestPhaseOffset(differentialPhaseRad(validTransitionMask), phaseCentersRad);
    timingErrorRad = median(abs(phaseErrorRad));
    if timingErrorRad < bestErrorRad
        bestErrorRad = timingErrorRad;
        timing.symbols = symbols;
        timing.validTransitionMask = validTransitionMask;
        timing.phaseOffsetRad = phaseOffsetRad;
        timing.phaseSamples = phaseGridSamples(phaseIndex);
        timing.errorRad = timingErrorRad;
    end
end
end

function symbols = sampleAtPhase(iq, samplesPerSymbol, phaseSamples)
zeroBasedPositions = (phaseSamples:samplesPerSymbol:(numel(iq) - 1)).';
lowerIndices = floor(zeroBasedPositions);
fractions = zeroBasedPositions - lowerIndices;
lowerIndices = max(0, min(lowerIndices, numel(iq) - 2));
matlabIndices = lowerIndices + 1;
symbols = iq(matlabIndices) .* (1 - fractions) + iq(matlabIndices + 1) .* fractions;
end

function validMask = activeTransitions(amplitude)
lowAmplitude = median(amplitude);
highAmplitude = localQuantile(amplitude, 0.90);
threshold = lowAmplitude + 0.20 * max(highAmplitude - lowAmplitude, 0);
validMask = amplitude > threshold;
if nnz(validMask) < max(16, round(0.10 * numel(amplitude)))
    validMask = true(size(amplitude));
end
end

function [bestOffsetRad, allPhaseErrorsRad] = bestPhaseOffset(differentialPhaseRad, phaseCentersRad)
if isempty(differentialPhaseRad)
    bestOffsetRad = 0;
    allPhaseErrorsRad = zeros(0, 1);
    return;
end

representativePhaseRad = differentialPhaseRad;
if numel(representativePhaseRad) > 8192
    representativeIndices = unique(round(linspace(1, numel(representativePhaseRad), 8192)));
    representativePhaseRad = representativePhaseRad(representativeIndices);
end

bestScore = inf;
bestOffsetRad = 0;
for candidateOffsetRad = -pi / 4:pi / 180:pi / 4
    phaseErrorsRad = nearestCenterError(wrapToPi(representativePhaseRad - candidateOffsetRad), phaseCentersRad);
    score = median(abs(phaseErrorsRad));
    if score < bestScore
        bestScore = score;
        bestOffsetRad = candidateOffsetRad;
    end
end
allPhaseErrorsRad = nearestCenterError(wrapToPi(differentialPhaseRad - bestOffsetRad), phaseCentersRad);
end

function bits = decideDifferentialBits(symbols, validTransitionMask, variantName)
differentialPhaseRad = angle(symbols(2:end) .* conj(symbols(1:end - 1)));
if strcmp(variantName, 'conjugate') || strcmp(variantName, 'conjugate_swap')
    differentialPhaseRad = -differentialPhaseRad;
end

phaseCentersRad = [-3; -1; 1; 3] * pi / 4;
centerBits = [1 1; 1 0; 0 0; 0 1];
[phaseOffsetRad, ~] = bestPhaseOffset(differentialPhaseRad(validTransitionMask), phaseCentersRad);
distanceToCenters = abs(wrapToPi(wrapToPi(differentialPhaseRad - phaseOffsetRad) - phaseCentersRad.'));
[~, centerIndices] = min(distanceToCenters, [], 2);
bitPairs = centerBits(centerIndices, :);
if strcmp(variantName, 'swap_bits') || strcmp(variantName, 'conjugate_swap')
    bitPairs = bitPairs(:, [2, 1]);
end
bits = reshape(bitPairs.', [], 1);
end

function evidence = findTrainingEvidence(bits, syncTrainingBits)
sequenceLength = numel(syncTrainingBits);
bitValues = double(bits(:) ~= 0);
sequenceValues = double(syncTrainingBits(:));
windowOnes = conv(bitValues, ones(sequenceLength, 1), 'valid');
matchedOnes = conv(bitValues, flipud(sequenceValues), 'valid');
errorsByPosition = round(windowOnes + sum(sequenceValues) - 2 * matchedOnes);

maximumErrors = 3;
leftErrors = [inf; errorsByPosition(1:end - 1)];
rightErrors = [errorsByPosition(2:end); inf];
candidatePositions = find(errorsByPosition <= maximumErrors & errorsByPosition <= leftErrors & errorsByPosition <= rightErrors);
positions = keepSeparatedLowestErrors(candidatePositions, errorsByPosition, 32);
errors = errorsByPosition(positions);
periodicPairCount = countPeriodicPairs(positions, 510, 4);
possiblePairCount = numel(positions) * (numel(positions) - 1) / 2;

evidence.positions = positions;
evidence.syncCount = numel(positions);
evidence.exactSyncCount = nnz(errors == 0);
evidence.minimumErrors = min([sequenceLength; errors]);
evidence.maximumScore = 1 - evidence.minimumErrors / sequenceLength;
evidence.periodicPairCount = periodicPairCount;
evidence.periodicityRatio = periodicPairCount / max(1, possiblePairCount);
end

function keptPositions = keepSeparatedLowestErrors(candidatePositions, errorsByPosition, minimumSpacingBits)
if isempty(candidatePositions)
    keptPositions = zeros(0, 1);
    return;
end

[~, errorOrder] = sortrows([errorsByPosition(candidatePositions), candidatePositions]);
orderedPositions = candidatePositions(errorOrder);
keptPositions = zeros(0, 1);
for positionIndex = 1:numel(orderedPositions)
    position = orderedPositions(positionIndex);
    if isempty(keptPositions) || all(abs(position - keptPositions) >= minimumSpacingBits)
        keptPositions(end + 1, 1) = position; %#ok<AGROW>
    end
end
keptPositions = sort(keptPositions);
end

function pairCount = countPeriodicPairs(positions, periodBits, toleranceBits)
pairCount = 0;
for firstHitIndex = 1:numel(positions)
    differences = positions(firstHitIndex + 1:end) - positions(firstHitIndex);
    nearestPeriodCount = round(differences / periodBits);
    pairCount = pairCount + nnz(nearestPeriodCount >= 1 & abs(differences - nearestPeriodCount * periodBits) <= toleranceBits);
end
end

function errorRad = nearestCenterError(phaseRad, phaseCentersRad)
if numel(phaseCentersRad) == 4 && max(abs(diff(phaseCentersRad) - pi / 2)) < 10 * eps
    errorRad = mod(phaseRad(:), pi / 2) - pi / 4;
    return;
end
distanceToCenters = abs(wrapToPi(phaseRad(:) - phaseCentersRad(:).'));
[~, nearestIndices] = min(distanceToCenters, [], 2);
errorRad = wrapToPi(phaseRad(:) - phaseCentersRad(nearestIndices));
end

function wrappedRad = wrapToPi(phaseRad)
wrappedRad = mod(phaseRad + pi, 2 * pi) - pi;
end

function value = localQuantile(values, fraction)
values = sort(values(isfinite(values)));
index = max(1, min(numel(values), ceil(fraction * numel(values))));
value = values(index);
end

function evidence = emptyTrainingEvidence()
evidence.positions = zeros(0, 1);
evidence.syncCount = 0;
evidence.exactSyncCount = 0;
evidence.minimumErrors = inf;
evidence.maximumScore = 0;
evidence.periodicPairCount = 0;
evidence.periodicityRatio = 0;
end

function [up, down] = rationalRate(outputSampleRateHz, inputSampleRateHz)
up = round(outputSampleRateHz);
down = round(inputSampleRateHz);
commonFactor = gcd(up, down);
up = up / commonFactor;
down = down / commonFactor;
end
