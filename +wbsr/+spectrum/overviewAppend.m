function state = overviewAppend(state, frames, noiseFrames)
%OVERVIEWAPPEND Add spectrum and noise frames to the display summary.

frameCount = size(frames.powerLinear, 2);
if frameCount == 0
    return;
end

groupedPower = groupPower(state, frames.powerLinear);
groupedNoise = groupNoise(state, noiseFrames.noiseDb);
groupedExcess = groupExcess(state, noiseFrames.excessDb);

for frameIndex = 1:frameCount
    if state.currentCount == 0
        state.currentSourceStart = frames.sourceSampleStart(frameIndex);
    end

    state.currentPower = max( ...
        state.currentPower, groupedPower(:, frameIndex));
    state.currentExcess = max( ...
        state.currentExcess, groupedExcess(:, frameIndex));

    hasNoise = isfinite(groupedNoise(:, frameIndex));
    state.currentNoiseSum(hasNoise) = state.currentNoiseSum(hasNoise) ...
        + groupedNoise(hasNoise, frameIndex);
    state.currentNoiseCount(hasNoise) = ...
        state.currentNoiseCount(hasNoise) + 1;

    state.currentConfidenceSum = state.currentConfidenceSum ...
        + noiseFrames.confidence(frameIndex);
    state.currentTimeSum = state.currentTimeSum ...
        + frames.timeCenterSec(frameIndex);
    state.currentSourceEnd = frames.sourceSampleEnd(frameIndex);
    state.currentCount = state.currentCount + 1;
    state.inputFrames = state.inputFrames + uint64(1);

    if state.currentCount == state.timeGroupSize
        state = storeCurrentTimeBin(state);
    end
end
end

function groupedPower = groupPower(state, powerLinear)
validPower = powerLinear(state.validBins, :);
validBinCount = size(validPower, 1);
frameCount = size(validPower, 2);
groupCount = numel(state.frequencyHz);

paddedCount = state.frequencyGroupSize * groupCount;
paddedPower = zeros(paddedCount, frameCount, 'single');
paddedPower(1:validBinCount, :) = validPower;

threeDimensional = reshape( ...
    paddedPower, state.frequencyGroupSize, groupCount, frameCount);
groupedPower = reshape( ...
    max(threeDimensional, [], 1), groupCount, frameCount);
end

function groupedNoise = groupNoise(state, noiseDb)
validNoise = noiseDb(state.validBins, :);
hasValue = isfinite(validNoise);
validNoise(~hasValue) = 0;

validBinCount = size(validNoise, 1);
frameCount = size(validNoise, 2);
groupCount = numel(state.frequencyHz);
paddedCount = state.frequencyGroupSize * groupCount;

paddedNoise = zeros(paddedCount, frameCount, 'single');
paddedValueCount = zeros(paddedCount, frameCount, 'single');
paddedNoise(1:validBinCount, :) = validNoise;
paddedValueCount(1:validBinCount, :) = single(hasValue);

noiseByGroup = reshape( ...
    paddedNoise, state.frequencyGroupSize, groupCount, frameCount);
countByGroup = reshape( ...
    paddedValueCount, state.frequencyGroupSize, groupCount, frameCount);

noiseSum = reshape(sum(noiseByGroup, 1), groupCount, frameCount);
valueCount = reshape(sum(countByGroup, 1), groupCount, frameCount);

groupedNoise = nan(groupCount, frameCount, 'single');
hasValue = valueCount > 0;
groupedNoise(hasValue) = noiseSum(hasValue) ./ valueCount(hasValue);
end

function groupedExcess = groupExcess(state, excessDb)
validExcess = excessDb(state.validBins, :);
validExcess(~isfinite(validExcess)) = -inf;

validBinCount = size(validExcess, 1);
frameCount = size(validExcess, 2);
groupCount = numel(state.frequencyHz);
paddedCount = state.frequencyGroupSize * groupCount;

paddedExcess = -inf(paddedCount, frameCount, 'single');
paddedExcess(1:validBinCount, :) = validExcess;

excessByGroup = reshape( ...
    paddedExcess, state.frequencyGroupSize, groupCount, frameCount);
groupedExcess = reshape( ...
    max(excessByGroup, [], 1), groupCount, frameCount);
end

function state = storeCurrentTimeBin(state)
column = state.writtenBins + 1;

state.powerDb(:, column) = single( ...
    10 * log10(max(state.currentPower, realmin('single'))));

hasNoise = state.currentNoiseCount > 0;
state.noiseDb(hasNoise, column) = ...
    state.currentNoiseSum(hasNoise) ./ state.currentNoiseCount(hasNoise);

excessDb = state.currentExcess;
excessDb(~isfinite(excessDb)) = NaN;
state.excessDb(:, column) = excessDb;
state.noiseConfidence(column) = ...
    state.currentConfidenceSum / state.currentCount;

state.timeSec(column) = state.currentTimeSum / state.currentCount;
state.sourceSampleStart(column) = state.currentSourceStart;
state.sourceSampleEnd(column) = state.currentSourceEnd;
state.writtenBins = column;

frequencyBinCount = numel(state.frequencyHz);
state.currentPower = zeros(frequencyBinCount, 1, 'single');
state.currentNoiseSum = zeros(frequencyBinCount, 1, 'single');
state.currentNoiseCount = zeros(frequencyBinCount, 1, 'single');
state.currentExcess = -inf(frequencyBinCount, 1, 'single');
state.currentConfidenceSum = single(0);
state.currentCount = 0;
state.currentTimeSum = 0;
state.currentSourceStart = uint64(0);
state.currentSourceEnd = uint64(0);
end
