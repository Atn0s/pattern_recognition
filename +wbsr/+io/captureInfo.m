function capture = captureInfo(sourcePath, ioConfig)
%CAPTUREINFO 读取宽带 IQ 文件头并形成一次录制的描述信息。
%
% sourcePath 指向完整的 BVSP 或 CH9364 采集文件。capture 只保存元数据
% 和文件范围，不把 IQ 数据载入内存。

sourcePath = char(sourcePath);

[~, fileName, extension] = fileparts(sourcePath);
if strcmpi(extension, '.bvsp')
    fileHeader = readInterleavedIqHeader(sourcePath);
    sourceFormat = 'bvsp-usrp-ci16';
    sampleFormat = 'ci16-le';

    % BVSP 的 CI16 使用完整有符号 16-bit 码值，缩放属于文件格式契约，
    % 不允许运行配置改变同一文件的幅度和后续 dBFS 参考。
    iqScale = 32768;
elseif strcmpi(extension, '.dat')
    validateCh9364Preamble(sourcePath);
    fileHeader = readInterleavedIqHeader(sourcePath);
    fileHeader.device = 'AD9364';
    fileHeader.gainDb = NaN;
    sourceFormat = 'ch9364-capture-ci12';
    sampleFormat = 'ci12-lsb-in-u16-le';

    % CH9364 文件的每个 16-bit 容器只有低 12 bit 是二补码采样值。
    % 以 2048 为满量程形成与 CI16/32768 相同范围的 complex single IQ。
    iqScale = 2048;
else
    error('wbsr:io:captureInfo:UnsupportedFormat', 'Only BVSP and CH9364 binary DAT files are supported.');
end

% SDR 参数可能由运行环境提供。配置中的非空值优先于文件头。
if ~isempty(ioConfig.sampleRateHz)
    fileHeader.sampleRateHz = ioConfig.sampleRateHz;
end
if ~isempty(ioConfig.centerFrequencyHz)
    fileHeader.centerFrequencyHz = ioConfig.centerFrequencyHz;
end
if ~isempty(ioConfig.analogBandwidthHz)
    fileHeader.analogBandwidthHz = ioConfig.analogBandwidthHz;
end

% 文件定位和格式字段供 FileSource 使用。
capture.captureId = sprintf('%s-%u', fileName, fileHeader.sampleCount);
capture.sourcePath = sourcePath;
capture.sourceFormat = sourceFormat;
capture.sampleFormat = sampleFormat;
capture.byteOrder = 'ieee-le';
capture.headerBytes = 112;
capture.iqScale = iqScale;

% 这些值定义 IQ 的时间轴和绝对 RF 频率轴。
capture.sampleRateHz = double(fileHeader.sampleRateHz);
capture.centerFrequencyHz = double(fileHeader.centerFrequencyHz);
capture.analogBandwidthHz = double(fileHeader.analogBandwidthHz);
capture.sampleCount = fileHeader.sampleCount;
capture.durationSec = double(fileHeader.sampleCount) / fileHeader.sampleRateHz;

% 以下字段只用于追溯录制来源，不参与当前频谱算法。
capture.device = fileHeader.device;
capture.gainDb = double(fileHeader.gainDb);
capture.fileBytes = fileHeader.fileBytes;
capture.declaredFileBytes = fileHeader.declaredFileBytes;
capture.fileIndex = fileHeader.fileIndex;
end

function validateCh9364Preamble(sourcePath)
% CH9364 二进制 DAT 使用已观察到的 UP/版本 10/112 字节头前缀。
% 文本 DAT 也使用相同扩展名，必须在解析长度字段前先明确拒绝。
expectedPreamble = uint8([85; 80; 10; 0; 112; 0]);

fileId = fopen(sourcePath, 'rb', 'ieee-le');
actualPreamble = fread(fileId, numel(expectedPreamble), '*uint8');
fclose(fileId);

if ~isequal(actualPreamble, expectedPreamble)
    error('wbsr:io:captureInfo:UnsupportedDatFormat', 'DAT input is not a supported CH9364 binary capture.');
end
end

function header = readInterleavedIqHeader(sourcePath)
% 两种已支持文件都使用 112 字节头，后续每 4 字节表示一个复数 IQ sample。
headerBytes = 112;

fileId = fopen(sourcePath, 'rb', 'ieee-le');
fseek(fileId, 0, 'eof');
fileBytes = ftell(fileId);

% 短文件的部分头字段仍可能被读出，并最终被误解释为 0 样点录制，
% 所以这里必须阻止一种可能静默完成的格式错误。
if fileBytes < headerBytes
    fclose(fileId);
    error('wbsr:io:captureInfo:CaptureTooShort', 'IQ capture is shorter than its 112-byte header.');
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
    error('wbsr:io:captureInfo:DeclaredFileSizeMismatch', 'The file size does not match the IQ capture header.');
end

payloadBytes = fileBytes - headerBytes;
if mod(payloadBytes, 4) ~= 0
    error('wbsr:io:captureInfo:PayloadAlignment', 'The payload does not contain complete I/Q sample pairs.');
end

header.declaredFileBytes = declaredFileBytes;
header.fileIndex = fileIndex;
header.device = char(deviceBytes);
header.fileBytes = uint64(fileBytes);
header.sampleRateHz = sampleRateHz;
header.analogBandwidthHz = analogBandwidthHz;
header.centerFrequencyHz = centerFrequencyHz;
header.gainDb = gainDb;
header.sampleCount = uint64(payloadBytes / 4);
end

function scalarValue = readScalarAtByteOffset(fileId, byteOffset, valueType)
% byteOffset 从文件第一个字节开始按 0 计数，与两种 112 字节头一致。
fseek(fileId, byteOffset, 'bof');
scalarValue = fread(fileId, 1, valueType);
end
