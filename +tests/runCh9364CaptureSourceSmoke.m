function result = runCh9364CaptureSourceSmoke()
%RUNCH9364CAPTURESOURCESMOKE 验证CH9364二进制和文本IQ的增量读取。
%
% 合成文件故意为每个 16-bit 容器加入不同高 4 bit，确保 Reader 不会
% 把这些位误当作int16符号位。capture.m文本文件和不同Chunk大小必须
% 输出完全相同的IQ。

sampleRateHz = 1e6;
centerFrequencyHz = 2459.5e6;
analogBandwidthHz = 800e3;
iCodes = [-2048; -1; 0; 1; 2047; 6; -7];
qCodes = [2047; 1; -1; -2048; 0; -6; 7];
expectedIq = complex(single(iCodes) / 2048, single(qCodes) / 2048);

sourcePath = [tempname, '.dat'];
deleteSourceWhenDone = onCleanup(@() delete(sourcePath));
writeCh9364Capture(sourcePath, iCodes, qCodes, sampleRateHz, centerFrequencyHz, analogBandwidthHz);

canonicalBvspPath = [tempname, '.bvsp'];
deleteCanonicalBvspWhenDone = onCleanup(@() delete(canonicalBvspPath));
writeCanonicalBvsp(canonicalBvspPath, iCodes, qCodes, sampleRateHz, centerFrequencyHz, analogBandwidthHz);

textDirectory = tempname;
mkdir(textDirectory);
deleteTextDirectoryWhenDone = onCleanup(@() rmdir(textDirectory, 's'));
textSourcePath = fullfile(textDirectory, 'Ch9364_20260728T105230_F2459.5Mhz_B800000Hz_R1000000HZ_L7.dat');
writeCh9364TextCapture(textSourcePath, iCodes, qCodes);

cfg = sigproc.defaultConfig();
assert(~isfield(cfg.io, 'iqScale'));
capture = sigproc.io.captureInfo(sourcePath, cfg.io);
canonicalCapture = sigproc.io.captureInfo(canonicalBvspPath, cfg.io);
textCapture = sigproc.io.captureInfo(textSourcePath, cfg.io);

assert(strcmp(capture.sourceFormat, 'ch9364-capture-ci12'));
assert(strcmp(capture.sampleFormat, 'ci12-lsb-in-u16-le'));
assert(strcmp(capture.byteOrder, 'ieee-le'));
assert(capture.headerBytes == 112);
assert(capture.iqScale == 2048);
assert(capture.sampleRateHz == sampleRateHz);
assert(capture.centerFrequencyHz == centerFrequencyHz);
assert(capture.analogBandwidthHz == analogBandwidthHz);
assert(capture.sampleCount == uint64(numel(expectedIq)));
assert(capture.durationSec == numel(expectedIq) / sampleRateHz);
assert(strcmp(capture.device, 'AD9364'));
assert(isnan(capture.gainDb));
assert(strcmp(canonicalCapture.sampleFormat, 'ci16-le'));
assert(canonicalCapture.iqScale == 32768);
assert(strcmp(textCapture.sourceFormat, 'ch9364-capture-ci12-text'));
assert(strcmp(textCapture.sampleFormat, 'ci12-signed-text'));
assert(textCapture.headerBytes == 0);
assert(textCapture.iqScale == 2048);
assert(textCapture.sampleRateHz == sampleRateHz);
assert(textCapture.centerFrequencyHz == centerFrequencyHz);
assert(textCapture.analogBandwidthHz == analogBandwidthHz);
assert(textCapture.sampleCount == uint64(numel(expectedIq)));
assertUnsupportedTextDatRejected(cfg.io);

referenceIq = readWholeCapture(capture, cfg.io, 3e-6);
alternateChunkIq = readWholeCapture(capture, cfg.io, 4e-6);
canonicalIq = readWholeCapture(canonicalCapture, cfg.io, 3e-6);
textIq = readWholeCapture(textCapture, cfg.io, 3e-6);

assert(isa(referenceIq, 'single'));
assert(iscolumn(referenceIq));
assert(isequal(referenceIq, expectedIq));
assert(isequal(referenceIq, alternateChunkIq));
assert(isequal(referenceIq, canonicalIq));
assert(isequal(referenceIq, textIq));

result.passed = true;
result.sampleCount = capture.sampleCount;
result.referenceChunkSampleCount = 3;
result.alternateChunkSampleCount = 4;
result.iqScale = capture.iqScale;
end

function assertUnsupportedTextDatRejected(ioConfig)
% 无头文本只有保留capture.m文件名时才能恢复RF参数和复数sample数。
textDatPath = [tempname, '.dat'];
deleteTextDatWhenDone = onCleanup(@() delete(textDatPath));
fileId = fopen(textDatPath, 'wt');
fprintf(fileId, '-1 6 2 3 ');
fclose(fileId);

wasRejected = false;
try
    sigproc.io.captureInfo(textDatPath, ioConfig);
catch exception
    wasRejected = strcmp(exception.identifier, 'sigproc:io:captureInfo:UnsupportedDatFormat');
end
assert(wasRejected);
end

function writeCh9364TextCapture(sourcePath, iCodes, qCodes)
% capture.m按I、Q交织顺序写有符号十进制值，文件本身没有头。
interleavedCodes = zeros(2 * numel(iCodes), 1);
interleavedCodes(1:2:end) = iCodes;
interleavedCodes(2:2:end) = qCodes;
fileId = fopen(sourcePath, 'wt');
closeFileWhenDone = onCleanup(@() fclose(fileId));
fprintf(fileId, '%d ', interleavedCodes);
end

function writeCh9364Capture(sourcePath, iCodes, qCodes, sampleRateHz, centerFrequencyHz, analogBandwidthHz)
% 每个复数 sample 按 I、Q 排列；低 12 bit 保存二补码采样值，高 4 bit
% 使用与符号无关的模式，复现设备文件不能直接按 int16 解释的情况。
interleavedCodes = zeros(2 * numel(iCodes), 1);
interleavedCodes(1:2:end) = iCodes;
interleavedCodes(2:2:end) = qCodes;
lowTwelveBitWords = uint16(mod(interleavedCodes, 4096));
upperNibbleValues = uint16(mod((3:7:(3 + 7 * (numel(interleavedCodes) - 1))).', 16));
rawWords = bitor(lowTwelveBitWords, bitshift(upperNibbleValues, 12));

headerBytes = 112;
fileBytes = headerBytes + 2 * numel(rawWords);
fileId = fopen(sourcePath, 'wb', 'ieee-le');
closeFileWhenDone = onCleanup(@() fclose(fileId));
writeCaptureHeader(fileId, 10, fileBytes, sampleRateHz, centerFrequencyHz, analogBandwidthHz);

fseek(fileId, headerBytes, 'bof');
fwrite(fileId, rawWords, 'uint16');
end

function writeCanonicalBvsp(sourcePath, iCodes, qCodes, sampleRateHz, centerFrequencyHz, analogBandwidthHz)
% 左移 4 bit 的标准 CI16 与 CH9364/2048 应形成完全相同的归一化 IQ。
interleavedCi16 = zeros(2 * numel(iCodes), 1, 'int16');
interleavedCi16(1:2:end) = int16(16 * iCodes);
interleavedCi16(2:2:end) = int16(16 * qCodes);

headerBytes = 112;
fileBytes = headerBytes + 2 * numel(interleavedCi16);
fileId = fopen(sourcePath, 'wb', 'ieee-le');
closeFileWhenDone = onCleanup(@() fclose(fileId));
writeCaptureHeader(fileId, 8, fileBytes, sampleRateHz, centerFrequencyHz, analogBandwidthHz);

fseek(fileId, headerBytes, 'bof');
fwrite(fileId, interleavedCi16, 'int16');
end

function writeCaptureHeader(fileId, formatVersion, fileBytes, sampleRateHz, centerFrequencyHz, analogBandwidthHz)
% 两种测试格式共用相同字段坐标；formatVersion 10 表示当前 CH9364 头。
headerBytes = 112;
fwrite(fileId, zeros(headerBytes, 1, 'uint8'), 'uint8');
fseek(fileId, 0, 'bof');
fwrite(fileId, uint8([85; 80]), 'uint8');
fwrite(fileId, uint16(formatVersion), 'uint16');
fwrite(fileId, uint16(headerBytes), 'uint16');
fseek(fileId, 8, 'bof');
fwrite(fileId, uint64(fileBytes), 'uint64');
fseek(fileId, 28, 'bof');
fwrite(fileId, uint32(7), 'uint32');
fseek(fileId, 48, 'bof');
fwrite(fileId, uint32(sampleRateHz), 'uint32');
fwrite(fileId, uint32(analogBandwidthHz), 'uint32');
fwrite(fileId, uint32(centerFrequencyHz / 1000), 'uint32');
end

function iq = readWholeCapture(capture, ioConfig, chunkDurationSec)
% chunkDurationSec 只改变每次 fread 的复数 sample 数，不改变最终结果。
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
