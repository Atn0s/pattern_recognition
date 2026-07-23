function state = overviewAppend(state, frames)
%OVERVIEWAPPEND Add coarse spectrum frames to a bounded overview.

frameCount = size(frames.powerLinear, 2);
if frameCount == 0
    return;
end
if ~strcmpi(state.frequencyAggregation, 'max') || ...
        ~strcmpi(state.timeAggregation, 'max')
    error('wbsr:spectrum:overviewAppend:Aggregation', ...
        'The first slice implements max/max overview aggregation only.');
end

validPower = frames.powerLinear(state.validIndices, :);
validCount = size(validPower, 1);
groupCount = numel(state.frequencyHz);
paddedCount = state.frequencyGroupSize * groupCount;
padded = zeros(paddedCount, frameCount, 'single');
padded(1:validCount, :) = validPower;
grouped = reshape(max(reshape(padded, ...
    state.frequencyGroupSize, groupCount, frameCount), [], 1), ...
    groupCount, frameCount);

for k = 1:frameCount
    if state.pendingCount == 0
        state.pendingPower = grouped(:, k);
        state.pendingTimeSum = frames.timeCenterSec(k);
        state.pendingSourceStart = frames.sourceSampleStart(k);
    else
        state.pendingPower = max(state.pendingPower, grouped(:, k));
        state.pendingTimeSum = state.pendingTimeSum + ...
            frames.timeCenterSec(k);
    end
    state.pendingSourceEnd = frames.sourceSampleEnd(k);
    state.pendingCount = state.pendingCount + 1;
    state.inputFrames = state.inputFrames + uint64(1);

    if state.pendingCount >= state.timeGroupSize
        state = commitPending(state);
    end
end
end

function state = commitPending(state)
next = state.writtenBins + 1;
if next > size(state.powerDb, 2)
    error('wbsr:spectrum:overviewAppend:Capacity', ...
        'SpectrumOverview exceeded its precomputed bounded capacity.');
end

state.powerDb(:, next) = single(10 .* log10(max( ...
    state.pendingPower, realmin('single'))));
state.timeSec(next) = state.pendingTimeSum / state.pendingCount;
state.sourceSampleStart(next) = state.pendingSourceStart;
state.sourceSampleEnd(next) = state.pendingSourceEnd;
state.writtenBins = next;
state.pendingPower = single(zeros(numel(state.frequencyHz), 0));
state.pendingCount = 0;
state.pendingTimeSum = 0;
state.pendingSourceStart = uint64(0);
state.pendingSourceEnd = uint64(0);
end
