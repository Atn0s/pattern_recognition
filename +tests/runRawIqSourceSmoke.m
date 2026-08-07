function result = runRawIqSourceSmoke()
%RUNRAWIQSOURCESMOKE 验证无头CI16 RAWIQ及同名JSON元数据的增量读取。
%
% 两种Chunk大小必须形成完全相同的complex single IQ；JSON中的
% sampleCount若与真实文件长度不一致，输入边界必须拒绝该文件。

sampleRateHz = 2.5e6;
centerFrequencyHz = 0;
iCodes = int16([-32768; -1; 0; 1; 32767; 600; -700]);
qCodes = int16([32767; 1; -1; -32768; 0; -600; 700]);
expectedIq = complex(single(iCodes) / 32768, single(qCodes) / 32768);

sourcePath = [tempname, '.rawiq'];
manifestPath = [sourcePath, '.json'];
deleteFilesWhenDone = onCleanup(@() deleteFixture(sourcePath, manifestPath));
writeRawIq(sourcePath, iCodes, qCodes);

manifest.schemaVersion = 1;
manifest.format = 'ci16_le_interleaved_iq';
manifest.sampleRateHz = sampleRateHz;
manifest.centerFrequencyHz = centerFrequencyHz;
manifest.sampleCount = numel(expectedIq);
writeManifest(manifestPath, manifest);

cfg = sigproc.defaultConfig();
capture = sigproc.io.captureInfo(sourcePath, cfg.io);

assert(strcmp(capture.sourceFormat, 'rawiq-ci16'));
assert(strcmp(capture.sampleFormat, 'ci16-le'));
assert(strcmp(capture.byteOrder, 'ieee-le'));
assert(capture.headerBytes == 0);
assert(capture.iqScale == 32768);
assert(capture.sampleRateHz == sampleRateHz);
assert(capture.centerFrequencyHz == centerFrequencyHz);
assert(capture.analogBandwidthHz == sampleRateHz);
assert(capture.sampleCount == uint64(numel(expectedIq)));
assert(capture.durationSec == numel(expectedIq) / sampleRateHz);
assert(strcmp(capture.device, 'RAWIQ'));
assert(isnan(capture.gainDb));

referenceIq = readWholeCapture(capture, cfg.io, 1.2e-6);
alternateChunkIq = readWholeCapture(capture, cfg.io, 1.6e-6);
assert(isa(referenceIq, 'single'));
assert(iscolumn(referenceIq));
assert(isequal(referenceIq, expectedIq));
assert(isequal(referenceIq, alternateChunkIq));

assertManifestSampleCountMismatchRejected(sourcePath, manifestPath, manifest, cfg.io);

result.passed = true;
result.sampleCount = capture.sampleCount;
result.referenceChunkSampleCount = 3;
result.alternateChunkSampleCount = 4;
result.iqScale = capture.iqScale;
end

function writeRawIq(sourcePath, iCodes, qCodes)
% 每个复数sample按I、Q两个little-endian int16依次写入。
interleavedCodes = zeros(2 * numel(iCodes), 1, 'int16');
interleavedCodes(1:2:end) = iCodes;
interleavedCodes(2:2:end) = qCodes;

fileId = fopen(sourcePath, 'wb', 'ieee-le');
closeFileWhenDone = onCleanup(@() fclose(fileId));
fwrite(fileId, interleavedCodes, 'int16');
end

function writeManifest(manifestPath, manifest)
fileId = fopen(manifestPath, 'wt');
closeFileWhenDone = onCleanup(@() fclose(fileId));
fprintf(fileId, '%s', jsonencode(manifest));
end

function iq = readWholeCapture(capture, ioConfig, chunkDurationSec)
% chunkDurationSec只改变一次fread的复数sample数，不改变源样点序列。
readConfig = ioConfig;
readConfig.chunkDurationSec = chunkDurationSec;
source = sigproc.io.fileSourceInit(capture, readConfig);
closeSourceWhenDone = onCleanup(@() sigproc.io.fileSourceClose(source));

iq = complex(single(zeros(double(capture.sampleCount), 1)));
sourceEnded = false;
while ~sourceEnded
    [source, iqChunk, sourceEnded] = sigproc.io.fileSourceRead(source);
    if isempty(iqChunk)
        continue;
    end

    outputIndices = double(iqChunk.sourceSampleStart) + 1:double(iqChunk.sourceSampleEnd);
    iq(outputIndices) = iqChunk.iq;
end
end

function assertManifestSampleCountMismatchRejected(sourcePath, manifestPath, manifest, ioConfig)
manifest.sampleCount = manifest.sampleCount + 1;
writeManifest(manifestPath, manifest);

wasRejected = false;
try
    sigproc.io.captureInfo(sourcePath, ioConfig);
catch exception
    wasRejected = strcmp(exception.identifier, 'sigproc:io:captureInfo:RawIqSampleCountMismatch');
end
assert(wasRejected);
end

function deleteFixture(sourcePath, manifestPath)
if exist(sourcePath, 'file') == 2
    delete(sourcePath);
end
if exist(manifestPath, 'file') == 2
    delete(manifestPath);
end
end
