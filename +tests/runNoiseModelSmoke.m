function result = runNoiseModelSmoke()
%RUNNOISEMODELSMOKE 验证窄峰保护、频率保护区和增量一致性。

% 构造 1 MS/s、256 点 FFT 的简单频率轴，便于精确控制测试信号。
capture.sampleRateHz = 1e6;
capture.analogBandwidthHz = 800e3;

stftState.nfft = 256;
stftState.hopSamples = 1000;
binSpacingHz = capture.sampleRateHz / stftState.nfft;
stftState.frequencyOffsetHz = ((-stftState.nfft / 2):(stftState.nfft / 2 - 1)).' * binSpacingHz;

cfg = wbsr.defaultConfig();
noiseConfig = cfg.noise;
noiseConfig.medianWindowHz = 100e3;
searchConfig = cfg.search;
searchConfig.dcGuardHalfWidthHz = 10e3;
searchConfig.edgeGuardWidthHz = 20e3;
noiseEstimationFrequencyMask = wbsr.detection.coarseSearchMask(capture, stftState, searchConfig);

% 行是 frequency bin，列是 Frame；背景为 -90 dB。
syntheticFrameCount = 150;
syntheticFrames.powerLinear = 1e-9 * ones(stftState.nfft, syntheticFrameCount, 'single');

% 在 +200 kHz 注入 3 个 bin 宽、比背景高 40 dB 的持续窄带峰。
[~, signalCenterBinIndex] = min(abs(stftState.frequencyOffsetHz - 200e3));
signalBinIndices = signalCenterBinIndex + (-1:1);
syntheticFrames.powerLinear(signalBinIndices, :) = 1e-5;

singleCallState = wbsr.noise.noiseModelInit(capture, stftState, noiseConfig, noiseEstimationFrequencyMask);
[singleCallState, singleCallOutput] = wbsr.noise.noiseModelFeed(singleCallState, syntheticFrames);

% 将同一组 Frame 拆成两次 feed，结果应与单次 feed 逐元素相同。
splitCallState = wbsr.noise.noiseModelInit(capture, stftState, noiseConfig, noiseEstimationFrequencyMask);
firstFrameGroup.powerLinear = syntheticFrames.powerLinear(:, 1:37);
secondFrameGroup.powerLinear = syntheticFrames.powerLinear(:, 38:end);
[splitCallState, firstGroupOutput] = wbsr.noise.noiseModelFeed(splitCallState, firstFrameGroup);
[splitCallState, secondGroupOutput] = wbsr.noise.noiseModelFeed(splitCallState, secondFrameGroup);

splitNoiseFloorDb = [firstGroupOutput.noiseFloorDb, secondGroupOutput.noiseFloorDb];
splitPowerAboveNoiseDb = [firstGroupOutput.powerAboveNoiseDb, secondGroupOutput.powerAboveNoiseDb];
splitReadinessRatio = [firstGroupOutput.readinessRatio, secondGroupOutput.readinessRatio];

assert(isequaln(singleCallOutput.noiseFloorDb, splitNoiseFloorDb));
assert(isequaln(singleCallOutput.powerAboveNoiseDb, splitPowerAboveNoiseDb));
assert(isequal(singleCallOutput.readinessRatio, splitReadinessRatio));
assert(isequaln(singleCallState.noiseFloorDb, splitCallState.noiseFloorDb));

assert(all(isnan(singleCallOutput.noiseFloorDb(~singleCallState.noiseEstimationFrequencyMask, :)), 'all'));
assert(all(isfinite(singleCallOutput.noiseFloorDb(singleCallState.noiseEstimationFrequencyMask, :)), 'all'));
assert(abs(double(singleCallOutput.noiseFloorDb(signalCenterBinIndex, end)) + 90) < 0.01);
assert(double(singleCallOutput.powerAboveNoiseDb(signalCenterBinIndex, end)) > 39);
assert(singleCallOutput.readinessRatio(end) == 1);

% 第一帧还没有时间历史，输出应等于官方 movmedian 的直接频域估计。
firstFramePowerLinear = syntheticFrames.powerLinear(:, 1);
firstFramePowerLinear(~singleCallState.noiseEstimationFrequencyMask) = NaN;
expectedFirstNoiseFloorLinear = movmedian( ...
    firstFramePowerLinear, singleCallState.medianWindowBinCount, ...
    'omitnan', 'Endpoints', 'shrink');
expectedFirstNoiseFloorDb = pow2db(max(expectedFirstNoiseFloorLinear, realmin('single')));
expectedFirstNoiseFloorDb(~singleCallState.noiseEstimationFrequencyMask) = NaN;
assert(isequaln(singleCallOutput.noiseFloorDb(:, 1), expectedFirstNoiseFloorDb));

% 从同一初始噪声底分别制造上升和下降，确认下降跟踪明显更快。
baselineFrames.powerLinear = 1e-9 * ones(stftState.nfft, 1, 'single');
baselineState = wbsr.noise.noiseModelInit(capture, stftState, noiseConfig, noiseEstimationFrequencyMask);
[baselineState, ~] = wbsr.noise.noiseModelFeed(baselineState, baselineFrames);

highFrames.powerLinear = 1e-8 * ones(stftState.nfft, 100, 'single');
lowFrames.powerLinear = 1e-10 * ones(stftState.nfft, 100, 'single');

riseState = baselineState;
fallState = baselineState;
[riseState, ~] = wbsr.noise.noiseModelFeed(riseState, highFrames);
[fallState, ~] = wbsr.noise.noiseModelFeed(fallState, lowFrames);

riseDb = double(riseState.noiseFloorDb(signalCenterBinIndex) - baselineState.noiseFloorDb(signalCenterBinIndex));
fallDb = double(baselineState.noiseFloorDb(signalCenterBinIndex) - fallState.noiseFloorDb(signalCenterBinIndex));
assert(fallDb > riseDb);

result = struct( ...
    'passed', true, ...
    'medianWindowBinCount', singleCallState.medianWindowBinCount, ...
    'peakPowerAboveNoiseDb', singleCallOutput.powerAboveNoiseDb(signalCenterBinIndex, end), ...
    'riseAfter100FramesDb', riseDb, ...
    'fallAfter100FramesDb', fallDb);
end
