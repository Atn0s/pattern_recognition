function result = runWholeFilePsdSmoke()
%RUNWHOLEFILEPSDSMOKE 验证整段 Welch PSD、Chunk 不变性和候选频率。

rng(7);

% 合成 Capture 使用 1 MS/s 和 100 MHz RF 中心。testIq 是 140123 x 1
% complex single，包含相对中心 +123 kHz 的稳定窄带信号。
capture.sampleRateHz = 1e6;
capture.centerFrequencyHz = 100e6;
capture.analogBandwidthHz = 800e3;
sourceSampleCount = 140123;
sourceSampleIndex = single((0:sourceSampleCount - 1).');
toneFrequencyOffsetHz = 123e3;
toneIq = exp(1j * single(2 * pi * toneFrequencyOffsetHz / capture.sampleRateHz) .* sourceSampleIndex);
noiseIq = single(0.02 / sqrt(2)) * complex(single(randn(sourceSampleCount, 1)), single(randn(sourceSampleCount, 1)));
testIq = single(toneIq) + noiseIq;

cfg = sigproc.defaultConfig();
cfg.frequencySearch.nfft = 1024;
assert(cfg.frequencySearch.frameOverlapRatio == 0.2);
cfg.frequencySearch.minimumPowerAboveFloorDb = 12;
cfg.frequencySearch.minimumCandidateSpacingHz = 25e3;
cfg.frequencySearch.maximumCandidateCount = 8;
cfg.search.dcGuardHalfWidthHz = 5e3;
cfg.search.edgeGuardWidthHz = 10e3;

referenceBoundaries = [0, sourceSampleCount];
irregularBoundaries = [0, 173, 4097, 29001, 88777, sourceSampleCount];
[referencePsd, referenceReport] = runPsdChunks(capture, cfg.frequencySearch, testIq, referenceBoundaries);
[irregularPsd, irregularReport] = runPsdChunks(capture, cfg.frequencySearch, testIq, irregularBoundaries);

% 改变 I/O Chunk 只会改变求和分组产生的末位浮点误差，频率轴、
% Welch Frame 数和平均 PSD 应保持数值一致。
maximumChunkDifferenceDb = max(abs(referencePsd.averagePowerDb - irregularPsd.averagePowerDb));
assert(isequal(referencePsd.frequencyOffsetHz, irregularPsd.frequencyOffsetHz));
assert(referenceReport.frameCount == irregularReport.frameCount);
assert(referenceReport.discardedTailSampleCount == irregularReport.discardedTailSampleCount);
assert(maximumChunkDifferenceDb < 1e-9);

% pwelch 是整段离线 Golden Reference。项目增量适配层必须使用相同
% 分窗、重叠、PSD 标度和 fftshift 后的频率顺序。
analysisWindow = single(hann(cfg.frequencySearch.nfft, 'periodic'));
overlapSamples = round(cfg.frequencySearch.nfft * cfg.frequencySearch.frameOverlapRatio);
referencePowerTwosidedLinear = pwelch(testIq, analysisWindow, overlapSamples, cfg.frequencySearch.nfft, capture.sampleRateHz, 'twosided', 'psd');
referencePowerLinear = fftshift(referencePowerTwosidedLinear);
maximumPwelchDifferenceDb = max(abs(pow2db(referencePowerLinear) - referencePsd.averagePowerDb));
assert(maximumPwelchDifferenceDb < 5e-5);

frequencySearch = sigproc.spectrum.findCandidates(capture, referencePsd, cfg.search, cfg.frequencySearch);
assert(frequencySearch.candidateCount >= 1);
assert(abs(frequencySearch.candidates(1).centerFrequencyOffsetHz - toneFrequencyOffsetHz) <= referencePsd.frequencyBinSpacingHz);

% 完全平坦的 PSD 没有超过中值门限的峰，必须返回空候选列表。
flatPsd = referencePsd;
flatPsd.averagePowerLinear(:) = 1;
flatPsd.averagePowerDb(:) = 0;
emptySearch = sigproc.spectrum.findCandidates(capture, flatPsd, cfg.search, cfg.frequencySearch);
assert(emptySearch.candidateCount == 0);
assert(isempty(emptySearch.candidates));

result.passed = true;
result.frameCount = referenceReport.frameCount;
result.candidateCount = frequencySearch.candidateCount;
result.strongestCandidateOffsetHz = frequencySearch.candidates(1).centerFrequencyOffsetHz;
result.maximumChunkDifferenceDb = maximumChunkDifferenceDb;
result.maximumPwelchDifferenceDb = maximumPwelchDifferenceDb;
end

function [wholeFilePsd, report] = runPsdChunks(capture, frequencySearchConfig, testIq, chunkBoundaries)
% chunkBoundaries 使用零基半开源坐标，故意与 Welch Frame 边界无关。
state = sigproc.spectrum.wholeFilePsdInit(capture, frequencySearchConfig);

for chunkIndex = 1:numel(chunkBoundaries) - 1
    sourceSampleStart = chunkBoundaries(chunkIndex);
    sourceSampleEnd = chunkBoundaries(chunkIndex + 1);
    iqChunk.iq = testIq(sourceSampleStart + 1:sourceSampleEnd);
    iqChunk.sourceSampleStart = uint64(sourceSampleStart);
    iqChunk.sourceSampleEnd = uint64(sourceSampleEnd);
    state = sigproc.spectrum.wholeFilePsdFeed(state, iqChunk);
end

[~, wholeFilePsd, report] = sigproc.spectrum.wholeFilePsdFinish(state);
end
