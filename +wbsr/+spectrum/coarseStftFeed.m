function [state, frames] = coarseStftFeed(state, chunk)
%COARSESTFTFEED Consume one contiguous IqChunk.
%
% framePeriodSec may produce a hop larger than NFFT. In that case the
% backend intentionally measures short spectral snapshots at a fixed
% cadence and discards the intervening samples after they pass the state.

if state.flushed
    error('wbsr:spectrum:coarseStftFeed:Flushed', ...
        'Cannot feed a flushed STFT state.');
end
if chunk.discontinuity
    error('wbsr:spectrum:coarseStftFeed:Discontinuity', ...
        'The first preview slice does not accept discontinuous input.');
end
if chunk.sourceSampleStart ~= state.expectedNextInput
    error('wbsr:spectrum:coarseStftFeed:SampleGap', ...
        'Expected source sample %u but received %u.', ...
        state.expectedNextInput, chunk.sourceSampleStart);
end
if chunk.sampleRateHz ~= state.sampleRateHz || ...
        chunk.centerFrequencyHz ~= state.centerFrequencyHz
    error('wbsr:spectrum:coarseStftFeed:MetadataChanged', ...
        'Sample rate or center frequency changed within one capture.');
end
if numel(chunk.iq) ~= ...
        double(chunk.sourceSampleEnd - chunk.sourceSampleStart)
    error('wbsr:spectrum:coarseStftFeed:ChunkLength', ...
        'IqChunk length does not match its source sample span.');
end

state.expectedNextInput = chunk.sourceSampleEnd;
if chunk.sourceSampleEnd <= state.nextFrameStart
    frames = emptyFrames(state);
    return;
end

takeStart = max(chunk.sourceSampleStart, state.nextFrameStart);
firstIndex = double(takeStart - chunk.sourceSampleStart) + 1;
newIq = chunk.iq(firstIndex:end);

if isempty(state.pendingIq)
    state.pendingStart = takeStart;
else
    expectedAppendStart = state.pendingStart + ...
        uint64(numel(state.pendingIq));
    if takeStart ~= expectedAppendStart
        error('wbsr:spectrum:coarseStftFeed:InternalContinuity', ...
            'STFT pending-buffer continuity was violated.');
    end
end
state.pendingIq = [state.pendingIq; newIq];

if state.pendingStart < state.nextFrameStart
    discard = min(numel(state.pendingIq), ...
        double(state.nextFrameStart - state.pendingStart));
    state.pendingIq(1:discard) = [];
    state.pendingStart = state.pendingStart + uint64(discard);
end

available = numel(state.pendingIq);
if available < state.nfft
    frames = emptyFrames(state);
    return;
end

frameCount = 1 + floor((available - state.nfft) / state.hopSamples);
frameIq = complex(single(zeros(state.nfft, frameCount)));
for k = 1:frameCount
    first = 1 + (k - 1) * state.hopSamples;
    frameIq(:, k) = state.pendingIq(first:first + state.nfft - 1);
end

windowed = frameIq .* state.window;
spectrum = fftshift(fft(windowed, state.nfft, 1), 1);
powerLinear = (real(spectrum).^2 + imag(spectrum).^2) ./ ...
    state.powerNormalization;

firstFrameStart = state.nextFrameStart;
frameStartOffsets = uint64((0:frameCount - 1) .* ...
    state.hopSamples);
frameStarts = firstFrameStart + frameStartOffsets;
frameEnds = frameStarts + uint64(state.nfft);
timeCenterSec = (double(frameStarts) + ...
    (state.nfft - 1) / 2) ./ state.sampleRateHz;

frames = struct( ...
    'powerLinear', single(powerLinear), ...
    'frequencyOffsetHz', state.frequencyOffsetHz, ...
    'sourceSampleStart', frameStarts, ...
    'sourceSampleEnd', frameEnds, ...
    'timeCenterSec', timeCenterSec, ...
    'backend', 'coarse-stft');

state.nextFrameStart = firstFrameStart + ...
    uint64(frameCount * state.hopSamples);
discard = min(numel(state.pendingIq), ...
    double(state.nextFrameStart - state.pendingStart));
state.pendingIq(1:discard) = [];
state.pendingStart = state.pendingStart + uint64(discard);
state.frameCount = state.frameCount + uint64(frameCount);
end

function frames = emptyFrames(state)
frames = struct( ...
    'powerLinear', single(zeros(state.nfft, 0)), ...
    'frequencyOffsetHz', state.frequencyOffsetHz, ...
    'sourceSampleStart', uint64(zeros(1, 0)), ...
    'sourceSampleEnd', uint64(zeros(1, 0)), ...
    'timeCenterSec', zeros(1, 0), ...
    'backend', 'coarse-stft');
end
