function capture = captureInfo(sourcePath, ioConfig)
%CAPTUREINFO 读取 BVSP 文件头并形成一次录制的描述信息。
%
% sourcePath 指向完整的 BVSP 文件。capture 只保存元数据和文件范围，不把 IQ 数据载入内存。

sourcePath = char(sourcePath);
sourceFile = dir(sourcePath);
if isempty(sourceFile)
    error('wbsr:io:captureInfo:NotFound', 'File not found: %s', sourcePath);
end

[~, fileName, extension] = fileparts(sourcePath);
if ~strcmpi(extension, '.bvsp')
    error('wbsr:io:captureInfo:UnsupportedFormat', 'Only BVSP files are supported for now.');
end

bvspHeader = readBvspHeader(sourcePath, sourceFile.bytes);

% SDR 参数可能由运行环境提供。配置中的非空值优先于文件头。
if ~isempty(ioConfig.sampleRateHz)
    bvspHeader.sampleRateHz = ioConfig.sampleRateHz;
end
if ~isempty(ioConfig.centerFrequencyHz)
    bvspHeader.centerFrequencyHz = ioConfig.centerFrequencyHz;
end
if ~isempty(ioConfig.analogBandwidthHz)
    bvspHeader.analogBandwidthHz = ioConfig.analogBandwidthHz;
end

% 文件定位和格式字段供 FileSource 使用。
capture.captureId = sprintf('%s-%u', fileName, bvspHeader.sampleCount);
capture.sourcePath = sourcePath;
capture.sourceFormat = 'bvsp-usrp-ci16';
capture.sampleFormat = 'ci16-le';
capture.byteOrder = 'ieee-le';
capture.headerBytes = 112;
capture.iqScale = ioConfig.iqScale;

% 这些值定义 IQ 的时间轴和绝对 RF 频率轴。
capture.sampleRateHz = double(bvspHeader.sampleRateHz);
capture.centerFrequencyHz = double(bvspHeader.centerFrequencyHz);
capture.analogBandwidthHz = double(bvspHeader.analogBandwidthHz);
capture.sampleCount = bvspHeader.sampleCount;
capture.durationSec = double(bvspHeader.sampleCount) / bvspHeader.sampleRateHz;

% 以下字段只用于追溯录制来源，不参与当前频谱算法。
capture.device = bvspHeader.device;
capture.gainDb = double(bvspHeader.gainDb);
capture.fileBytes = uint64(sourceFile.bytes);
capture.declaredFileBytes = bvspHeader.declaredFileBytes;
capture.fileIndex = bvspHeader.fileIndex;
end

function header = readBvspHeader(sourcePath, fileBytes)
% BVSP 文件头固定为 112 字节；后续 payload 每 4 字节表示一个 CI16 IQ。
headerBytes = 112;
if fileBytes < headerBytes
    error('wbsr:io:captureInfo:BvspTooShort', 'BVSP file is shorter than its 112-byte header.');
end

fileId = fopen(sourcePath, 'rb', 'ieee-le');
if fileId < 0
    error('wbsr:io:captureInfo:OpenFailed', 'Cannot open file: %s', sourcePath);
end

declaredFileBytes = uint64(readScalarAtByteOffset(fileId, 8, 'uint64=>double'));
fileIndex = uint32(readScalarAtByteOffset(fileId, 28, 'uint32=>double'));

fseek(fileId, 32, 'bof');
deviceBytes = fread(fileId, 16, '*uint8').';
zeroPosition = find(deviceBytes == 0, 1);
if ~isempty(zeroPosition)
    deviceBytes = deviceBytes(1:zeroPosition - 1);
end

sampleRateHz = readScalarAtByteOffset(fileId, 48, 'uint32=>double');
analogBandwidthHz = readScalarAtByteOffset(fileId, 52, 'uint32=>double');
centerFrequencyHz = 1000 * readScalarAtByteOffset(fileId, 56, 'uint32=>double');
gainDb = readScalarAtByteOffset(fileId, 60, 'int32=>double');
fclose(fileId);

% 文件头与真实长度不一致时，继续读取会让样点范围和时间轴失真。
if declaredFileBytes ~= 0 && declaredFileBytes ~= uint64(fileBytes)
    error('wbsr:io:captureInfo:BvspSizeMismatch', 'The file size does not match the BVSP header.');
end

payloadBytes = fileBytes - headerBytes;
if mod(payloadBytes, 4) ~= 0
    error('wbsr:io:captureInfo:PayloadAlignment', 'BVSP payload does not contain complete CI16 I/Q pairs.');
end

header.declaredFileBytes = declaredFileBytes;
header.fileIndex = fileIndex;
header.device = char(deviceBytes);
header.sampleRateHz = sampleRateHz;
header.analogBandwidthHz = analogBandwidthHz;
header.centerFrequencyHz = centerFrequencyHz;
header.gainDb = gainDb;
header.sampleCount = uint64(payloadBytes / 4);
end

function scalarValue = readScalarAtByteOffset(fileId, byteOffset, valueType)
% byteOffset 从文件第一个字节开始按 0 计数，与 BVSP 格式定义一致。
fseek(fileId, byteOffset, 'bof');
scalarValue = fread(fileId, 1, valueType);
end
