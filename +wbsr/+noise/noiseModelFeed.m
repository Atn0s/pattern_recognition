function [state, output] = noiseModelFeed(state, frames)
%NOISEMODELFEED Estimate noise for each new coarse-spectrum frame.
%
% A moving median removes narrow spectral peaks. The remaining background
% is then followed slowly upward and more quickly downward.

frameCount = size(frames.powerLinear, 2);
frequencyBinCount = size(frames.powerLinear, 1);

output.noiseDb = nan(frequencyBinCount, frameCount, 'single');
output.excessDb = nan(frequencyBinCount, frameCount, 'single');
output.confidence = zeros(1, frameCount, 'single');

for frameIndex = 1:frameCount
    measuredPower = frames.powerLinear(:, frameIndex);
    measuredPower(~state.learningMask) = NaN;

    localNoisePower = movmedian( ...
        measuredPower, state.windowBins, ...
        'omitnan', 'Endpoints', 'shrink');
    instantNoiseDb = single(10 * log10( ...
        max(localNoisePower, realmin('single'))));
    instantNoiseDb(~state.learningMask) = NaN;

    if state.frameCount == 0
        state.noiseDb = instantNoiseDb;
    else
        differenceDb = instantNoiseDb - state.noiseDb;
        updateRate = state.fallAlpha ...
            * ones(size(differenceDb), 'single');
        updateRate(differenceDb > 0) = state.riseAlpha;
        state.noiseDb = state.noiseDb + updateRate .* differenceDb;
    end

    measuredDb = single(10 * log10(max( ...
        frames.powerLinear(:, frameIndex), realmin('single'))));

    state.frameCount = state.frameCount + uint64(1);
    state.confidence = min( ...
        single(1), state.confidence + state.confidenceStep);

    output.noiseDb(:, frameIndex) = state.noiseDb;
    output.excessDb(:, frameIndex) = measuredDb - state.noiseDb;
    output.confidence(frameIndex) = state.confidence;
end
end
