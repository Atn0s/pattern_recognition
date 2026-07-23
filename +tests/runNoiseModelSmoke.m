function result = runNoiseModelSmoke()
%RUNNOISEMODELSMOKE Check peak rejection, guards, and incremental behavior.

capture.sampleRateHz = 1e6;
capture.analogBandwidthHz = 800e3;

stft.nfft = 256;
stft.hopSamples = 1000;
binSpacingHz = capture.sampleRateHz / stft.nfft;
stft.frequencyOffsetHz = ((-stft.nfft / 2):(stft.nfft / 2 - 1)).' ...
    * binSpacingHz;

cfg = wbsr.defaultConfig();
noiseCfg = cfg.noise;
noiseCfg.frequencyWindowHz = 100e3;
noiseCfg.dcGuardHz = 10e3;
noiseCfg.edgeGuardHz = 20e3;

frameCount = 150;
frames.powerLinear = 1e-9 ...
    * ones(stft.nfft, frameCount, 'single');

[~, signalBin] = min(abs(stft.frequencyOffsetHz - 200e3));
signalBins = signalBin + (-1:1);
frames.powerLinear(signalBins, :) = 1e-5;

wholeState = wbsr.noise.noiseModelInit(capture, stft, noiseCfg);
[wholeState, wholeOutput] = ...
    wbsr.noise.noiseModelFeed(wholeState, frames);

splitState = wbsr.noise.noiseModelInit(capture, stft, noiseCfg);
firstFrames.powerLinear = frames.powerLinear(:, 1:37);
secondFrames.powerLinear = frames.powerLinear(:, 38:end);
[splitState, firstOutput] = ...
    wbsr.noise.noiseModelFeed(splitState, firstFrames);
[splitState, secondOutput] = ...
    wbsr.noise.noiseModelFeed(splitState, secondFrames);

splitNoiseDb = [firstOutput.noiseDb, secondOutput.noiseDb];
splitExcessDb = [firstOutput.excessDb, secondOutput.excessDb];
splitConfidence = [firstOutput.confidence, secondOutput.confidence];

assert(isequaln(wholeOutput.noiseDb, splitNoiseDb));
assert(isequaln(wholeOutput.excessDb, splitExcessDb));
assert(isequal(wholeOutput.confidence, splitConfidence));
assert(isequaln(wholeState.noiseDb, splitState.noiseDb));

assert(all(isnan(wholeOutput.noiseDb( ...
    ~wholeState.learningMask, :)), 'all'));
assert(all(isfinite(wholeOutput.noiseDb( ...
    wholeState.learningMask, :)), 'all'));
assert(abs(double(wholeOutput.noiseDb(signalBin, end)) + 90) < 0.01);
assert(double(wholeOutput.excessDb(signalBin, end)) > 39);
assert(wholeOutput.confidence(end) == 1);

baselineFrames.powerLinear = 1e-9 ...
    * ones(stft.nfft, 1, 'single');
baselineState = wbsr.noise.noiseModelInit(capture, stft, noiseCfg);
[baselineState, ~] = ...
    wbsr.noise.noiseModelFeed(baselineState, baselineFrames);

highFrames.powerLinear = 1e-8 ...
    * ones(stft.nfft, 100, 'single');
lowFrames.powerLinear = 1e-10 ...
    * ones(stft.nfft, 100, 'single');

riseState = baselineState;
fallState = baselineState;
[riseState, ~] = wbsr.noise.noiseModelFeed(riseState, highFrames);
[fallState, ~] = wbsr.noise.noiseModelFeed(fallState, lowFrames);

riseDb = double(riseState.noiseDb(signalBin) ...
    - baselineState.noiseDb(signalBin));
fallDb = double(baselineState.noiseDb(signalBin) ...
    - fallState.noiseDb(signalBin));
assert(fallDb > riseDb);

result = struct( ...
    'passed', true, ...
    'windowBins', wholeState.windowBins, ...
    'peakExcessDb', wholeOutput.excessDb(signalBin, end), ...
    'riseAfter100FramesDb', riseDb, ...
    'fallAfter100FramesDb', fallDb);
end
