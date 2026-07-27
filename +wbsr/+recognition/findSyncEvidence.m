function evidence = findSyncEvidence(normalizedLevels, definition)
%FINDSYNCEVIDENCE 搜索同步字，并检查命中位置是否符合制式帧周期。
%
% 相关分数对增益和极性归一化；周期只比较同步命中位置，因此能够跨
% DMR 的 TDMA 空隙，不要求信号在时间上连续。

positions = zeros(0, 1);
scores = zeros(0, 1);
templateIndices = zeros(0, 1);
samplesPerSymbol = definition.samplesPerSymbol;

for templateIndex = 1:numel(definition.syncTemplates)
    templateWaveform = repelem(definition.syncTemplates{templateIndex}, samplesPerSymbol);
    numerator = conv(normalizedLevels(:), flipud(templateWaveform), 'same');
    localEnergy = conv(normalizedLevels(:) .^ 2, ones(numel(templateWaveform), 1), 'same');
    normalizedCorrelation = numerator ./ sqrt(max(localEnergy * sum(templateWaveform .^ 2), eps));
    absoluteCorrelation = abs(normalizedCorrelation);
    if max(absoluteCorrelation) < definition.syncThreshold
        continue;
    end

    [newScores, newPositions] = findpeaks(absoluteCorrelation, 'MinPeakHeight', definition.syncThreshold, 'MinPeakDistance', definition.minimumPeakDistanceSamples);
    positions = [positions; newPositions(:)]; %#ok<AGROW>
    scores = [scores; newScores(:)]; %#ok<AGROW>
    templateIndices = [templateIndices; repmat(templateIndex, numel(newPositions), 1)]; %#ok<AGROW>
end

[positions, scores, templateIndices] = deduplicateHits(positions, scores, templateIndices, 2 * samplesPerSymbol);
periodSamples = round(definition.framePeriodSec * definition.decoderSampleRateHz);
periodicPairCount = countPeriodicPairs(positions, periodSamples, definition.periodToleranceSamples);
possiblePairCount = numel(positions) * (numel(positions) - 1) / 2;

evidence.positions = positions;
evidence.scores = scores;
evidence.templateIndices = templateIndices;
evidence.syncCount = numel(positions);
evidence.maximumScore = max([0; scores]);
evidence.periodSamples = periodSamples;
evidence.periodicPairCount = periodicPairCount;
evidence.periodicityRatio = periodicPairCount / max(1, possiblePairCount);
end

function [positions, scores, templateIndices] = deduplicateHits(positions, scores, templateIndices, minimumSpacingSamples)
if isempty(positions)
    return;
end

[~, descendingScoreOrder] = sort(scores, 'descend');
keepMask = false(size(positions));
selectedPositions = zeros(0, 1);
for orderIndex = 1:numel(descendingScoreOrder)
    hitIndex = descendingScoreOrder(orderIndex);
    if isempty(selectedPositions) || all(abs(positions(hitIndex) - selectedPositions) >= minimumSpacingSamples)
        keepMask(hitIndex) = true;
        selectedPositions(end + 1, 1) = positions(hitIndex); %#ok<AGROW>
    end
end

positions = positions(keepMask);
scores = scores(keepMask);
templateIndices = templateIndices(keepMask);
[positions, timeOrder] = sort(positions);
scores = scores(timeOrder);
templateIndices = templateIndices(timeOrder);
end

function pairCount = countPeriodicPairs(positions, periodSamples, toleranceSamples)
positions = sort(positions(:));
pairCount = 0;
for firstHitIndex = 1:numel(positions)
    differences = positions(firstHitIndex + 1:end) - positions(firstHitIndex);
    nearestPeriodCount = round(differences / periodSamples);
    pairCount = pairCount + nnz(nearestPeriodCount >= 1 & abs(differences - nearestPeriodCount * periodSamples) <= toleranceSamples);
end
end
