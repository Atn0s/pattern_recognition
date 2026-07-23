function cfg = defaultConfig()
%DEFAULTCONFIG Settings used by the current spectrum preview.

cfg.io.sampleRateHz = [];
cfg.io.centerFrequencyHz = [];
cfg.io.analogBandwidthHz = [];
cfg.io.iqScale = 32768;
cfg.io.chunkDurationSec = 0.010;

cfg.spectrum.nfft = 8192;
cfg.spectrum.framePeriodSec = 0.001;
cfg.spectrum.maxFrequencyBins = 4096;
cfg.spectrum.maxTimeBins = 2000;

cfg.noise.frequencyWindowHz = 400e3;
cfg.noise.riseTimeSec = 1.0;
cfg.noise.fallTimeSec = 0.1;
cfg.noise.confidenceTimeSec = 0.1;
cfg.noise.dcGuardHz = 30e3;
cfg.noise.edgeGuardHz = 100e3;

cfg.display.showFigure = true;
cfg.display.resolutionDpi = 160;
cfg.display.dynamicRangeDb = 80;
cfg.display.excessRangeDb = [-6, 30];

cfg.runtime.maxDurationSec = inf;
cfg.runtime.printProgress = true;
end
