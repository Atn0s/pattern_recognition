function state = noiseModelInit(capture, stft, cfg)
%NOISEMODELINIT Prepare the incremental wideband noise estimate.

binSpacingHz = capture.sampleRateHz / stft.nfft;
windowBins = round(cfg.frequencyWindowHz / binSpacingHz);
windowBins = max(3, 2 * floor(windowBins / 2) + 1);

halfLearningBandwidthHz = capture.analogBandwidthHz / 2 ...
    - cfg.edgeGuardHz;
frequencyOffsetHz = stft.frequencyOffsetHz;
learningMask = abs(frequencyOffsetHz) <= halfLearningBandwidthHz ...
    & abs(frequencyOffsetHz) >= cfg.dcGuardHz;

framePeriodSec = stft.hopSamples / capture.sampleRateHz;

state.learningMask = learningMask;
state.windowBins = windowBins;
state.riseAlpha = single( ...
    1 - exp(-framePeriodSec / cfg.riseTimeSec));
state.fallAlpha = single( ...
    1 - exp(-framePeriodSec / cfg.fallTimeSec));
state.confidenceStep = single( ...
    framePeriodSec / cfg.confidenceTimeSec);
state.noiseDb = nan(stft.nfft, 1, 'single');
state.confidence = single(0);
state.frameCount = uint64(0);
end
