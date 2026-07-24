function result = runCoarseStftSmoke()
%RUNCOARSESTFTSMOKE 验证官方 STFT、连续覆盖和 Chunk 切分不变性。

% 使用较小的合成信号，让测试能逐帧核对源坐标和两种官方 PSD 实现。
capture.sampleRateHz = 1e6;
spectrumConfig.nfft = 256;
spectrumConfig.frameOverlapRatio = 0.5;

sourceSampleCount = 1103;
sourceSampleIndex = single((0:sourceSampleCount - 1).');
testIq = complex( ...
    single(cos(single(2 * pi * 125e3 / capture.sampleRateHz) .* sourceSampleIndex)), ...
    single(sin(single(2 * pi * 125e3 / capture.sampleRateHz) .* sourceSampleIndex)));

% 不规则 Chunk 边界故意切在多个 STFT Frame 内部，用来确认 I/O
% 分批只影响调用次数，不会改变官方 spectrogram 的 Frame 网格。
chunkSourceSampleBoundaries = [0, 173, 701, sourceSampleCount];
stftState = wbsr.spectrum.coarseStftInit(capture, spectrumConfig);
expectedFrameCount = 1 + floor((sourceSampleCount - stftState.nfft) / stftState.hopSamples);
actualPowerLinear = single(zeros(stftState.nfft, expectedFrameCount));
actualSourceSampleStart = uint64(zeros(1, expectedFrameCount));
actualSourceSampleEnd = uint64(zeros(1, expectedFrameCount));
writtenFrameCount = 0;

for chunkIndex = 1:numel(chunkSourceSampleBoundaries) - 1
    sourceSampleStart = chunkSourceSampleBoundaries(chunkIndex);
    sourceSampleEnd = chunkSourceSampleBoundaries(chunkIndex + 1);

    iqChunk.iq = testIq(sourceSampleStart + 1:sourceSampleEnd);
    iqChunk.sourceSampleStart = uint64(sourceSampleStart);
    iqChunk.sourceSampleEnd = uint64(sourceSampleEnd);

    [stftState, spectrumFrames] = wbsr.spectrum.coarseStftFeed(stftState, iqChunk);
    newFrameCount = size(spectrumFrames.powerLinear, 2);
    outputFrameIndices = writtenFrameCount + (1:newFrameCount);
    actualPowerLinear(:, outputFrameIndices) = spectrumFrames.powerLinear;
    actualSourceSampleStart(outputFrameIndices) = spectrumFrames.sourceSampleStart;
    actualSourceSampleEnd(outputFrameIndices) = spectrumFrames.sourceSampleEnd;
    writtenFrameCount = writtenFrameCount + newFrameCount;
end

[~, flushReport] = wbsr.spectrum.coarseStftFlush(stftState);
assert(writtenFrameCount == expectedFrameCount);

% 一次性 spectrogram 是离线 Golden Reference，验证跨 Chunk 适配层
% 没有漏帧或改变 PSD。frequency 行经过 fftshift 后与项目坐标一致。
analysisWindow = single(hann(spectrumConfig.nfft, 'periodic'));
overlapSamples = round(spectrumConfig.nfft * spectrumConfig.frameOverlapRatio);
[~, ~, ~, referencePowerTwosidedLinear] = spectrogram( ...
    testIq, analysisWindow, overlapSamples, spectrumConfig.nfft, ...
    capture.sampleRateHz, 'twosided', 'psd');
referencePowerLinear = fftshift(referencePowerTwosidedLinear, 1);

assert(isequal(actualPowerLinear, referencePowerLinear));

% periodogram 对每一列独立计算修改周期图。它与 spectrogram 来自
% 不同调用路径，用于再次核对窗、PSD 标度和频率顺序。
frameCount = size(referencePowerLinear, 2);
hopSamples = spectrumConfig.nfft - overlapSamples;
frameIqMatrix = complex(single(zeros(spectrumConfig.nfft, frameCount)));
for frameIndex = 1:frameCount
    firstSampleIndex = (frameIndex - 1) * hopSamples + 1;
    lastSampleIndex = firstSampleIndex + spectrumConfig.nfft - 1;
    frameIqMatrix(:, frameIndex) = testIq(firstSampleIndex:lastSampleIndex);
end
periodogramPowerTwosidedLinear = periodogram( ...
    frameIqMatrix, analysisWindow, spectrumConfig.nfft, ...
    capture.sampleRateHz, 'twosided', 'psd');
periodogramPowerLinear = fftshift(periodogramPowerTwosidedLinear, 1);
assert(isequal(referencePowerLinear, periodogramPowerLinear));

expectedSourceSampleStart = uint64((0:frameCount - 1) * hopSamples);
expectedSourceSampleEnd = expectedSourceSampleStart + uint64(spectrumConfig.nfft);
expectedDiscardedTailSampleCount = uint64(sourceSampleCount) - expectedSourceSampleEnd(end);

assert(hopSamples <= spectrumConfig.nfft);
assert(isequal(actualSourceSampleStart, expectedSourceSampleStart));
assert(isequal(actualSourceSampleEnd, expectedSourceSampleEnd));
assert(flushReport.discardedTailSampleCount == expectedDiscardedTailSampleCount);

result = struct( ...
    'passed', true, ...
    'frameCount', frameCount, ...
    'overlapSamples', overlapSamples, ...
    'hopSamples', hopSamples, ...
    'discardedTailSampleCount', flushReport.discardedTailSampleCount);
end
