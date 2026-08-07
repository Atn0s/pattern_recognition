function capture = captureInfo(sourcePath, ioConfig)
%CAPTUREINFO 读取宽带 IQ 文件头并形成一次录制的描述信息。
%
% sourcePath 指向完整的BVSP、CH9364或RAWIQ采集文件。capture只保存
% 元数据和文件范围，不把IQ数据载入内存。无头RAWIQ从同名JSON清单
% 恢复采样率、中心频率和复数sample数。

sourcePath = char(sourcePath);

[~, fileName, extension] = fileparts(sourcePath);
if strcmpi(extension, '.bvsp')
    fileHeader = readInterleavedIqHeader(sourcePath);
    sourceFormat = 'bvsp-usrp-ci16';
    sampleFormat = 'ci16-le';
    headerBytes = 112;

    % BVSP 的 CI16 使用完整有符号 16-bit 码值，缩放属于文件格式契约，
    % 不允许运行配置改变同一文件的幅度和后续 dBFS 参考。
    iqScale = 32768;
elseif strcmpi(extension, '.rawiq')
    fileHeader = readRawIqMetadata(sourcePath);
    sourceFormat = 'rawiq-ci16';
    sampleFormat = 'ci16-le';
    headerBytes = 0;

    % RAWIQ清单明确声明完整有符号16-bit I/Q，使用与BVSP相同的
    % 满量程，避免合成样本与真实CI16输入具有不同dBFS参考。
    iqScale = 32768;
elseif strcmpi(extension, '.dat')
    if hasCh9364BinaryPreamble(sourcePath)
        fileHeader = readInterleavedIqHeader(sourcePath);
        sourceFormat = 'ch9364-capture-ci12';
        sampleFormat = 'ci12-lsb-in-u16-le';
        headerBytes = 112;
    else
        fileHeader = readCh9364TextMetadata(sourcePath, fileName);
        sourceFormat = 'ch9364-capture-ci12-text';
        sampleFormat = 'ci12-signed-text';
        headerBytes = 0;
    end
    fileHeader.device = 'AD9364';
    fileHeader.gainDb = NaN;

    % 二进制文件在读取时对低12 bit符号扩展；文本文件已由capture.m
    % 转成有符号十进制值。两者都以2048为满量程。
    iqScale = 2048;
else
    error('sigproc:io:captureInfo:UnsupportedFormat', 'Only BVSP, RAWIQ with a JSON manifest, and CH9364 DAT files are supported.');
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
capture.headerBytes = headerBytes;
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

function header = readRawIqMetadata(sourcePath)
% 无头RAWIQ的同名JSON清单定义格式和RF坐标，文件长度仍以真实payload为准。
manifest = jsondecode(fileread([sourcePath, '.json']));
if ~strcmp(manifest.format, 'ci16_le_interleaved_iq')
    error('sigproc:io:captureInfo:UnsupportedRawIqFormat', 'RAWIQ manifest format must be ci16_le_interleaved_iq.');
end

fileListing = dir(sourcePath);
fileBytes = uint64(fileListing.bytes);
if mod(fileBytes, uint64(4)) ~= 0
    error('sigproc:io:captureInfo:RawIqPayloadAlignment', 'RAWIQ payload does not contain complete CI16 I/Q sample pairs.');
end

sampleCount = idivide(fileBytes, uint64(4));
if double(sampleCount) ~= double(manifest.sampleCount)
    error('sigproc:io:captureInfo:RawIqSampleCountMismatch', 'RAWIQ file size does not match manifest sampleCount.');
end

% 合成RAWIQ没有模拟前端；清单未提供模拟带宽时，用数字采样带宽定义
% 默认有效RF范围，调用方仍可通过ioConfig显式覆盖。
if isfield(manifest, 'analogBandwidthHz')
    analogBandwidthHz = manifest.analogBandwidthHz;
else
    analogBandwidthHz = manifest.sampleRateHz;
end

header.declaredFileBytes = fileBytes;
header.fileIndex = uint32(0);
header.device = 'RAWIQ';
header.fileBytes = fileBytes;
header.sampleRateHz = manifest.sampleRateHz;
header.analogBandwidthHz = analogBandwidthHz;
header.centerFrequencyHz = manifest.centerFrequencyHz;
header.gainDb = NaN;
header.sampleCount = sampleCount;
end

function isBinary = hasCh9364BinaryPreamble(sourcePath)
% 二进制DAT和capture.m文本DAT扩展名相同，只能通过固定头前缀分流。
expectedPreamble = uint8([85; 80; 10; 0; 112; 0]);

fileId = fopen(sourcePath, 'rb', 'ieee-le');
actualPreamble = fread(fileId, numel(expectedPreamble), '*uint8');
fclose(fileId);
isBinary = isequal(actualPreamble, expectedPreamble);
end

function header = readCh9364TextMetadata(sourcePath, fileName)
% capture.m没有写文件头，RF参数和复数sample数只保存在文件名中。
namePattern = '^Ch9364_\d{8}T\d{6}_F(?<centerMHz>\d+(?:\.\d+)?)Mhz_B(?<analogBandwidthHz>\d+)Hz_R(?<sampleRateHz>\d+)HZ_L(?<sampleCount>\d+)$';
nameFields = regexp(fileName, namePattern, 'names', 'once');
if isempty(nameFields)
    error('sigproc:io:captureInfo:UnsupportedDatFormat', 'A headerless CH9364 text DAT must retain the filename written by capture.m.');
end

fileListing = dir(sourcePath);
header.declaredFileBytes = uint64(0);
header.fileIndex = uint32(0);
header.fileBytes = uint64(fileListing.bytes);
header.sampleRateHz = str2double(nameFields.sampleRateHz);
header.analogBandwidthHz = str2double(nameFields.analogBandwidthHz);
header.centerFrequencyHz = 1e6 * str2double(nameFields.centerMHz);
header.sampleCount = uint64(str2double(nameFields.sampleCount));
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
    error('sigproc:io:captureInfo:CaptureTooShort', 'IQ capture is shorter than its 112-byte header.');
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
    error('sigproc:io:captureInfo:DeclaredFileSizeMismatch', 'The file size does not match the IQ capture header.');
end

payloadBytes = fileBytes - headerBytes;
if mod(payloadBytes, 4) ~= 0
    error('sigproc:io:captureInfo:PayloadAlignment', 'The payload does not contain complete I/Q sample pairs.');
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
