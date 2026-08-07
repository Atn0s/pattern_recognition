function result = runDirectDdcSmoke()
%RUNDIRECTDDCSMOKE 验证 Direct DDC 频移、降采样和 Chunk 不变性。

% 目标载波位于候选中心上方 3 kHz。DDC 应把候选中心搬到 0 Hz，
% 因而输出中的目标峰值应保留在 +3 kHz。
capture.sampleRateHz = 1.024e6;
capture.centerFrequencyHz = 100e6;
candidate.centerFrequencyOffsetHz = 173e3;
candidate.centerRfFrequencyHz = capture.centerFrequencyHz + candidate.centerFrequencyOffsetHz;
ddcConfig.targetOutputSampleRateHz = 64e3;
ddcConfig.channelBandwidthHz = 24e3;

sourceSampleCount = 200007;
sourceSampleIndex = single((0:sourceSampleCount - 1).');
targetFrequencyOffsetHz = candidate.centerFrequencyOffsetHz + 3e3;
targetIq = exp(1j * single(2 * pi * targetFrequencyOffsetHz / capture.sampleRateHz) .* sourceSampleIndex);
outOfBandIq = single(0.2) * exp(1j * single(2 * pi * (-220e3) / capture.sampleRateHz) .* sourceSampleIndex);
testIq = single(targetIq) + single(outOfBandIq);

referenceBoundaries = [0, sourceSampleCount];
irregularBoundaries = [0, 123, 12345, 99999, 150001, sourceSampleCount];
[referenceIq, referenceReport] = runDdcChunks(capture, candidate, ddcConfig, testIq, referenceBoundaries);
[irregularIq, irregularReport] = runDdcChunks(capture, candidate, ddcConfig, testIq, irregularBoundaries);

assert(isequal(referenceIq, irregularIq));
assert(referenceReport.outputSampleCount == floor(sourceSampleCount / referenceReport.decimationFactor));
assert(referenceReport.discardedInputTailSampleCount == mod(sourceSampleCount, referenceReport.decimationFactor));
assert(isequal(referenceReport, irregularReport));

% 忽略开头 20% 的滤波器建立过程，用 FFT 核对 DDC 后的残余频偏。
steadyIq = referenceIq(floor(0.2 * numel(referenceIq)) + 1:end);
nfft = 16384;
powerSpectrum = abs(fftshift(fft(steadyIq, nfft))).^2;
frequencyOffsetHz = ((-nfft / 2):(nfft / 2 - 1)).' * referenceReport.outputSampleRateHz / nfft;
[~, peakBinIndex] = max(powerSpectrum);
measuredOutputFrequencyHz = frequencyOffsetHz(peakBinIndex);
assert(abs(measuredOutputFrequencyHz - 3e3) <= referenceReport.outputSampleRateHz / nfft);

result.passed = true;
result.decimationFactor = referenceReport.decimationFactor;
result.outputSampleRateHz = referenceReport.outputSampleRateHz;
result.outputSampleCount = referenceReport.outputSampleCount;
result.measuredOutputFrequencyHz = measuredOutputFrequencyHz;
end

function [outputIq, report] = runDdcChunks(capture, candidate, ddcConfig, testIq, chunkBoundaries)
% 每个调用可返回任意数量的窄带样点，测试端只负责按输出坐标拼接。
state = sigproc.extraction.directDdcInit(capture, candidate, ddcConfig);
expectedOutputSampleCount = floor(numel(testIq) / state.decimationFactor);
outputIq = complex(single(zeros(expectedOutputSampleCount, 1)));
writtenOutputSampleCount = 0;

for chunkIndex = 1:numel(chunkBoundaries) - 1
    sourceSampleStart = chunkBoundaries(chunkIndex);
    sourceSampleEnd = chunkBoundaries(chunkIndex + 1);
    iqChunk.iq = testIq(sourceSampleStart + 1:sourceSampleEnd);
    iqChunk.sourceSampleStart = uint64(sourceSampleStart);
    iqChunk.sourceSampleEnd = uint64(sourceSampleEnd);

    [state, channelizedChunk] = sigproc.extraction.directDdcFeed(state, iqChunk);
    newOutputSampleCount = numel(channelizedChunk.iq);
    outputIndices = writtenOutputSampleCount + (1:newOutputSampleCount);
    outputIq(outputIndices) = channelizedChunk.iq;
    writtenOutputSampleCount = writtenOutputSampleCount + newOutputSampleCount;
end

[~, channelizedTail, report] = sigproc.extraction.directDdcFlush(state);
tailOutputSampleCount = numel(channelizedTail.iq);
tailOutputIndices = writtenOutputSampleCount + (1:tailOutputSampleCount);
outputIq(tailOutputIndices) = channelizedTail.iq;
end
