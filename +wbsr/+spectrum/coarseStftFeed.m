function [state, frames] = coarseStftFeed(state, chunk)
%COARSESTFTFEED Add one IqChunk and return every complete STFT frame.

if chunk.sourceSampleStart ~= state.expectedChunkStart
    error('wbsr:spectrum:coarseStftFeed:SampleGap', ...
        'IqChunks are not continuous.');
end
state.expectedChunkStart = chunk.sourceSampleEnd;

% The buffer only keeps samples that may still be used by a future frame.
state.bufferIq = [state.bufferIq; chunk.iq];

nextOffset = double(state.nextFrameStart - state.bufferStart);
samplesNeeded = nextOffset + state.nfft;
if numel(state.bufferIq) < samplesNeeded
    state = discardSkippedSamples(state);
    frames = emptyFrames(state);
    return;
end

remainingAfterFirst = numel(state.bufferIq) - samplesNeeded;
frameCount = 1 + floor(remainingAfterFirst / state.hopSamples);

frameIq = complex(single(zeros(state.nfft, frameCount)));
for frameIndex = 1:frameCount
    first = nextOffset + 1 + (frameIndex - 1) * state.hopSamples;
    last = first + state.nfft - 1;
    frameIq(:, frameIndex) = state.bufferIq(first:last);
end

windowedIq = frameIq .* state.window;
fftValues = fftshift(fft(windowedIq, state.nfft, 1), 1);
powerLinear = (real(fftValues).^2 + imag(fftValues).^2) ...
    / state.powerScale;

frameOffsets = uint64((0:frameCount - 1) * state.hopSamples);
frameStarts = state.nextFrameStart + frameOffsets;
frameEnds = frameStarts + uint64(state.nfft);
timeCenters = (double(frameStarts) + (state.nfft - 1) / 2) ...
    / state.sampleRateHz;

frames = struct( ...
    'powerLinear', single(powerLinear), ...
    'frequencyOffsetHz', state.frequencyOffsetHz, ...
    'sourceSampleStart', frameStarts, ...
    'sourceSampleEnd', frameEnds, ...
    'timeCenterSec', timeCenters);

state.nextFrameStart = state.nextFrameStart ...
    + uint64(frameCount * state.hopSamples);
state.frameCount = state.frameCount + uint64(frameCount);
state = discardSkippedSamples(state);
end

function state = discardSkippedSamples(state)
samplesToDiscard = min( ...
    numel(state.bufferIq), ...
    double(state.nextFrameStart - state.bufferStart));

state.bufferIq(1:samplesToDiscard) = [];
state.bufferStart = state.bufferStart + uint64(samplesToDiscard);
end

function frames = emptyFrames(state)
frames = struct( ...
    'powerLinear', single(zeros(state.nfft, 0)), ...
    'frequencyOffsetHz', state.frequencyOffsetHz, ...
    'sourceSampleStart', uint64(zeros(1, 0)), ...
    'sourceSampleEnd', uint64(zeros(1, 0)), ...
    'timeCenterSec', zeros(1, 0));
end
