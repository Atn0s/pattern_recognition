function result = runMultiCandidateRecognitionSmoke()
%RUNMULTICANDIDATERECOGNITIONSMOKE 验证所有 PSD 候选都进入 DDC 和参数细化。

sampleRateHz = 1.024e6;
centerFrequencyHz = 100e6;
durationSec = 0.25;
sampleCount = round(sampleRateHz * durationSec);
sampleIndex = (0:sampleCount - 1).';
rng(7);

firstToneIq = 0.60 * exp(1j * 2 * pi * 150e3 * sampleIndex / sampleRateHz);
secondToneIq = 0.40 * exp(1j * 2 * pi * -170e3 * sampleIndex / sampleRateHz);
noiseIq = 0.01 * (randn(sampleCount, 1) + 1j * randn(sampleCount, 1));
widebandIq = firstToneIq + secondToneIq + noiseIq;

sourcePath = [tempname, '.bvsp'];
deleteSourceWhenDone = onCleanup(@() delete(sourcePath));
writeBvspFile(sourcePath, widebandIq, sampleRateHz, centerFrequencyHz, 800e3);

cfg = sigproc.defaultConfig();
cfg.runtime.printProgress = false;
cfg.display.showFigure = false;
cfg.frequencySearch.minimumPowerAboveFloorDb = 35;
[frequencySearch, channelizedSignals, identifications, decoderStreams, report] = ...
    workflows.internal.analyzeFile(sourcePath, cfg);

assert(frequencySearch.candidateCount == 2);
assert(numel(channelizedSignals) == frequencySearch.candidateCount);
assert(numel(identifications) == frequencySearch.candidateCount);
assert(numel(decoderStreams) == frequencySearch.candidateCount);
assert(isequal([channelizedSignals.candidateRank].', (1:frequencySearch.candidateCount).'));
assert(isequal([identifications.candidateRank].', (1:frequencySearch.candidateCount).'));
assert(report.processedCandidateCount == frequencySearch.candidateCount);
assert(report.ddc.inputPassCount == 1);
assert(all(strcmp({identifications.status}, 'unknown')));
assert(all(strcmp({identifications.standard}, 'UNKNOWN')));
assert(all([identifications.recognitionImplemented]));
assert(~any([decoderStreams.ready]));
assert(report.confirmedCandidateCount == 0);
assert(all(report.recognitionImplementedMask));

result.passed = true;
result.candidateCount = frequencySearch.candidateCount;
result.processedCandidateCount = report.processedCandidateCount;
result.inputPassCount = report.ddc.inputPassCount;
end

function writeBvspFile(sourcePath, iq, sampleRateHz, centerFrequencyHz, analogBandwidthHz)
% 测试文件仍使用正式 BVSP 头和 CI16 payload，覆盖真实 FileSource 路径。
headerBytes = 112;
fileBytes = headerBytes + 4 * numel(iq);
fileId = fopen(sourcePath, 'w', 'ieee-le');
closeFileWhenDone = onCleanup(@() fclose(fileId));
fwrite(fileId, zeros(headerBytes, 1, 'uint8'), 'uint8');

fseek(fileId, 8, 'bof');
fwrite(fileId, uint64(fileBytes), 'uint64');
fseek(fileId, 48, 'bof');
fwrite(fileId, uint32(sampleRateHz), 'uint32');
fwrite(fileId, uint32(analogBandwidthHz), 'uint32');
fwrite(fileId, uint32(centerFrequencyHz / 1000), 'uint32');
fwrite(fileId, int32(0), 'int32');

scaledIq = max(-0.99, min(0.99, iq / max(abs(iq))));
interleavedInt16 = zeros(2 * numel(iq), 1, 'int16');
interleavedInt16(1:2:end) = int16(round(real(scaledIq) * 32767));
interleavedInt16(2:2:end) = int16(round(imag(scaledIq) * 32767));
fseek(fileId, headerBytes, 'bof');
fwrite(fileId, interleavedInt16, 'int16');
end
