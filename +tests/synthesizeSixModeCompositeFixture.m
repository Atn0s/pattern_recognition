function manifest = synthesizeSixModeCompositeFixture(baseFixturePath, tmoSourcePath, outputPath)
%SYNTHESIZESIXMODECOMPOSITEFIXTURE 在五路宽带样本中加入 TETRA TMO。
%
% baseFixturePath 是已有五路 CI16 RAWIQ，采样率和 RF 坐标由同名 JSON
% 给出。tmoSourcePath 是双声道 I/Q WAV。outputPath 写出主线可直接读取的
% CI16 RAWIQ；其同名 JSON 记录六路频点和 source sample 范围。

baseManifest = jsondecode(fileread([baseFixturePath, '.json']));
sampleRateHz = double(baseManifest.sampleRateHz);
sampleCount = uint64(baseManifest.sampleCount);

% -200 kHz 位于原 P25(-400 kHz)与 dPMR(+200 kHz)之间，并避开默认
% ±30 kHz 零中频保护区。五秒真实下行包含稳定 SB 和未加密 TCH/S。
tmoFrequencyOffsetHz = -200e3;
tmoSourceStartSec = 0;
tmoSourceDurationSec = 5;
tmoOutputStartSec = 0.90;
tmoTargetRmsLinear = 0.10;
edgeFadeSec = 0.005;
peakFraction = 0.90;

[tmoIq, tmoInputSampleRateHz, tmoSourceSampleCount, tmoSourceRmsLinear] = ...
    readTmoExcerpt(tmoSourcePath, tmoSourceStartSec, tmoSourceDurationSec);
[resampleNumerator, resampleDenominator] = rat(sampleRateHz / tmoInputSampleRateHz, 1e-12);
tmoOutputIq = complex(single(resample(double(tmoIq), resampleNumerator, resampleDenominator)));
tmoOutputSampleCount = round(tmoSourceDurationSec * sampleRateHz);
tmoOutputIq = forceSampleCount(tmoOutputIq, tmoOutputSampleCount);
tmoOutputIq = tmoOutputIq * single(tmoTargetRmsLinear / rms(abs(tmoOutputIq)));
tmoOutputIq = applyEdgeFade(tmoOutputIq, round(edgeFadeSec * sampleRateHz));

% output sample 坐标是零基右开区间。两遍读取避免同时在内存中保留完整
% 五路宽带 IQ 和新增 TMO；第一遍只确定统一防削顶比例，第二遍写文件。
tmoOutputSampleStart = uint64(round(tmoOutputStartSec * sampleRateHz));
tmoOutputSampleEnd = tmoOutputSampleStart + uint64(tmoOutputSampleCount);
assert(tmoOutputSampleEnd <= sampleCount);
processingChunkSamples = 250000;
unscaledPeak = findCompositePeak(baseFixturePath, sampleCount, processingChunkSamples, ...
    tmoOutputIq, tmoOutputSampleStart, tmoFrequencyOffsetHz, sampleRateHz);
outputScaleLinear = peakFraction / unscaledPeak;
writeCompositeRawIq(baseFixturePath, outputPath, sampleCount, processingChunkSamples, ...
    tmoOutputIq, tmoOutputSampleStart, tmoFrequencyOffsetHz, sampleRateHz, outputScaleLinear);

tmoChannel = baseManifest.channels(1);
tmoChannel.channelId = numel(baseManifest.channels) + 1;
tmoChannel.protocol = 'TETRA_TMO';
tmoChannel.frequencyOffsetHz = tmoFrequencyOffsetHz;
tmoChannel.sourcePath = tmoSourcePath;
tmoChannel.inputSampleRateHz = tmoInputSampleRateHz;
tmoChannel.sourceStartSec = tmoSourceStartSec;
tmoChannel.sourceDurationSec = tmoSourceDurationSec;
tmoChannel.outputStartSec = tmoOutputStartSec;
tmoChannel.outputDurationSec = tmoOutputSampleCount / sampleRateHz;
tmoChannel.outputEndSec = double(tmoOutputSampleEnd) / sampleRateHz;
tmoChannel.inputSampleStart = uint64(round(tmoSourceStartSec * tmoInputSampleRateHz));
tmoChannel.inputSampleCount = uint64(tmoSourceSampleCount);
tmoChannel.outputSampleStart = tmoOutputSampleStart;
tmoChannel.outputSampleCount = uint64(tmoOutputSampleCount);
tmoChannel.resampleNumerator = resampleNumerator;
tmoChannel.resampleDenominator = resampleDenominator;
tmoChannel.sourceExcerptRms = tmoSourceRmsLinear;

manifest.schemaVersion = 1;
manifest.description = 'DMR/P25/dPMR/NXDN/TETRA DMO/TETRA TMO six-carrier acceptance fixture';
manifest.outputPath = outputPath;
manifest.format = 'ci16_le_interleaved_iq';
manifest.sampleRateHz = sampleRateHz;
manifest.centerFrequencyHz = double(baseManifest.centerFrequencyHz);
manifest.sampleCount = sampleCount;
manifest.durationSec = double(sampleCount) / sampleRateHz;
manifest.baseFixturePath = baseFixturePath;
manifest.tmoFrequencyOffsetHz = tmoFrequencyOffsetHz;
manifest.unscaledPeak = unscaledPeak;
manifest.scaleApplied = outputScaleLinear;
manifest.peakFraction = peakFraction;
manifest.channels = [baseManifest.channels(:); tmoChannel];
writeManifest([outputPath, '.json'], manifest);
end

function [iq, sampleRateHz, sourceSampleCount, sourceRmsLinear] = readTmoExcerpt(sourcePath, sourceStartSec, sourceDurationSec)
% 双声道 WAV 的列分别是 I 和 Q；native int16 与 RAWIQ 共用 32768 满量程。
[channels, sampleRateHz] = audioread(sourcePath, 'native');
assert(size(channels, 2) == 2);
sourceSampleStart = round(sourceStartSec * sampleRateHz);
sourceSampleCount = round(sourceDurationSec * sampleRateHz);
sourceIndices = sourceSampleStart + (1:sourceSampleCount);
normalizedChannels = single(channels(sourceIndices, :)) / single(32768);
iq = complex(normalizedChannels(:, 1), normalizedChannels(:, 2));
sourceRmsLinear = rms(abs(iq));
end

function values = forceSampleCount(values, expectedSampleCount)
values = values(:);
if numel(values) > expectedSampleCount
    values = values(1:expectedSampleCount);
elseif numel(values) < expectedSampleCount
    values(end + 1:expectedSampleCount, 1) = 0;
end
end

function values = applyEdgeFade(values, fadeSamples)
fadeSamples = min(floor(numel(values) / 2), fadeSamples);
fadePhase = (1:fadeSamples).' / (fadeSamples + 1);
fadeRamp = single(sin(0.5 * pi * fadePhase) .^ 2);
values(1:fadeSamples) = values(1:fadeSamples) .* fadeRamp;
values(end - fadeSamples + 1:end) = values(end - fadeSamples + 1:end) .* flipud(fadeRamp);
end

function peakLinear = findCompositePeak(baseFixturePath, sampleCount, chunkSamples, tmoOutputIq, ...
        tmoOutputSampleStart, tmoFrequencyOffsetHz, sampleRateHz)
fileId = fopen(baseFixturePath, 'rb', 'ieee-le');
closeFileWhenDone = onCleanup(@() fclose(fileId));
peakLinear = 0;
sourceSampleStart = uint64(0);
while sourceSampleStart < sampleCount
    currentChunkSamples = min(chunkSamples, double(sampleCount - sourceSampleStart));
    baseIq = readCi16Chunk(fileId, currentChunkSamples);
    compositeIq = addTmoCarrier(baseIq, sourceSampleStart, tmoOutputIq, ...
        tmoOutputSampleStart, tmoFrequencyOffsetHz, sampleRateHz);
    peakLinear = max(peakLinear, double(max(abs(compositeIq))));
    sourceSampleStart = sourceSampleStart + uint64(currentChunkSamples);
end
end

function writeCompositeRawIq(baseFixturePath, outputPath, sampleCount, chunkSamples, tmoOutputIq, ...
        tmoOutputSampleStart, tmoFrequencyOffsetHz, sampleRateHz, outputScaleLinear)
inputFileId = fopen(baseFixturePath, 'rb', 'ieee-le');
closeInputWhenDone = onCleanup(@() fclose(inputFileId));
outputFileId = fopen(outputPath, 'wb', 'ieee-le');
closeOutputWhenDone = onCleanup(@() fclose(outputFileId));

sourceSampleStart = uint64(0);
while sourceSampleStart < sampleCount
    currentChunkSamples = min(chunkSamples, double(sampleCount - sourceSampleStart));
    baseIq = readCi16Chunk(inputFileId, currentChunkSamples);
    compositeIq = addTmoCarrier(baseIq, sourceSampleStart, tmoOutputIq, ...
        tmoOutputSampleStart, tmoFrequencyOffsetHz, sampleRateHz);
    writeCi16Chunk(outputFileId, compositeIq * single(outputScaleLinear));
    sourceSampleStart = sourceSampleStart + uint64(currentChunkSamples);
end
end

function iq = readCi16Chunk(fileId, sampleCount)
interleavedCodes = fread(fileId, 2 * sampleCount, '*int16');
assert(numel(interleavedCodes) == 2 * sampleCount);
iq = complex(single(interleavedCodes(1:2:end)), single(interleavedCodes(2:2:end))) / single(32768);
end

function compositeIq = addTmoCarrier(baseIq, sourceSampleStart, tmoOutputIq, ...
        tmoOutputSampleStart, tmoFrequencyOffsetHz, sampleRateHz)
compositeIq = baseIq;
sourceSampleEnd = sourceSampleStart + uint64(numel(baseIq));
tmoOutputSampleEnd = tmoOutputSampleStart + uint64(numel(tmoOutputIq));
overlapSampleStart = max(sourceSampleStart, tmoOutputSampleStart);
overlapSampleEnd = min(sourceSampleEnd, tmoOutputSampleEnd);
if overlapSampleStart >= overlapSampleEnd
    return;
end

overlapSampleCount = double(overlapSampleEnd - overlapSampleStart);
chunkIndices = double(overlapSampleStart - sourceSampleStart) + (1:overlapSampleCount);
tmoIndices = double(overlapSampleStart - tmoOutputSampleStart) + (1:overlapSampleCount);
sourceSampleIndices = double(overlapSampleStart) + (0:overlapSampleCount - 1).';
carrier = complex(single(exp(1j * 2 * pi * tmoFrequencyOffsetHz * sourceSampleIndices / sampleRateHz)));
compositeIq(chunkIndices) = compositeIq(chunkIndices) + tmoOutputIq(tmoIndices) .* carrier;
end

function writeCi16Chunk(fileId, iq)
interleavedCodes = zeros(2 * numel(iq), 1, 'int16');
interleavedCodes(1:2:end) = int16(round(32767 * max(-1, min(1, real(iq)))));
interleavedCodes(2:2:end) = int16(round(32767 * max(-1, min(1, imag(iq)))));
writtenValueCount = fwrite(fileId, interleavedCodes, 'int16');
assert(writtenValueCount == numel(interleavedCodes));
end

function writeManifest(manifestPath, manifest)
fileId = fopen(manifestPath, 'wt');
closeFileWhenDone = onCleanup(@() fclose(fileId));
payload = jsonencode(manifest, 'PrettyPrint', true);
fprintf(fileId, '%s\n', payload);
end
