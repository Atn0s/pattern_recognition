function state = overviewInit(capture, stft, cfg, sampleCount)
%OVERVIEWINIT Allocate a bounded matrix for the complete time-frequency view.

if nargin < 4
    sampleCount = capture.sampleCount;
end

% Keep only the RF bandwidth that was valid during the capture.
offsetHz = stft.frequencyOffsetHz;
validMask = abs(offsetHz) <= capture.analogBandwidthHz / 2;
validBins = find(validMask);

% Several FFT bins may share one display row.
frequencyGroupSize = ceil(numel(validBins) / cfg.maxFrequencyBins);
frequencyGroupCount = ceil(numel(validBins) / frequencyGroupSize);
frequencyHz = zeros(frequencyGroupCount, 1);

for groupIndex = 1:frequencyGroupCount
    first = (groupIndex - 1) * frequencyGroupSize + 1;
    last = min(groupIndex * frequencyGroupSize, numel(validBins));
    groupBins = validBins(first:last);
    frequencyHz(groupIndex) = capture.centerFrequencyHz ...
        + mean(offsetHz(groupBins));
end

% Several STFT frames may also share one display column.
expectedFrames = 0;
if sampleCount >= uint64(stft.nfft)
    expectedFrames = 1 + floor( ...
        (double(sampleCount) - stft.nfft) / stft.hopSamples);
end
timeGroupSize = max(1, ceil(expectedFrames / cfg.maxTimeBins));
timeBinCount = max(1, ceil(expectedFrames / timeGroupSize));

state.validBins = validBins;
state.frequencyGroupSize = frequencyGroupSize;
state.frequencyHz = frequencyHz;
state.timeGroupSize = timeGroupSize;

state.powerDb = nan(frequencyGroupCount, timeBinCount, 'single');
state.noiseDb = nan(frequencyGroupCount, timeBinCount, 'single');
state.excessDb = nan(frequencyGroupCount, timeBinCount, 'single');
state.noiseConfidence = nan(1, timeBinCount, 'single');
state.timeSec = nan(1, timeBinCount);
state.sourceSampleStart = zeros(1, timeBinCount, 'uint64');
state.sourceSampleEnd = zeros(1, timeBinCount, 'uint64');

state.currentPower = zeros(frequencyGroupCount, 1, 'single');
state.currentNoiseSum = zeros(frequencyGroupCount, 1, 'single');
state.currentNoiseCount = zeros(frequencyGroupCount, 1, 'single');
state.currentExcess = -inf(frequencyGroupCount, 1, 'single');
state.currentConfidenceSum = single(0);
state.currentCount = 0;
state.currentTimeSum = 0;
state.currentSourceStart = uint64(0);
state.currentSourceEnd = uint64(0);

state.writtenBins = 0;
state.inputFrames = uint64(0);
state.captureId = capture.captureId;
state.sourcePath = capture.sourcePath;
state.sampleRateHz = capture.sampleRateHz;
state.centerFrequencyHz = capture.centerFrequencyHz;
state.analogBandwidthHz = capture.analogBandwidthHz;
state.nfft = stft.nfft;
state.hopSamples = stft.hopSamples;
end
