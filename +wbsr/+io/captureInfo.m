function capture = captureInfo(path, ioCfg)
%CAPTUREINFO Read metadata from the BVSP header.

path = char(path);
fileInfo = dir(path);
if isempty(fileInfo)
    error('wbsr:io:captureInfo:NotFound', ...
        'File not found: %s', path);
end

[~, fileName, extension] = fileparts(path);
if ~strcmpi(extension, '.bvsp')
    error('wbsr:io:captureInfo:UnsupportedFormat', ...
        'Only BVSP files are supported for now.');
end

header = readBvspHeader(path, fileInfo.bytes);

% A configured RF value overrides the value stored in the file header.
if ~isempty(ioCfg.sampleRateHz)
    header.sampleRateHz = ioCfg.sampleRateHz;
end
if ~isempty(ioCfg.centerFrequencyHz)
    header.centerFrequencyHz = ioCfg.centerFrequencyHz;
end
if ~isempty(ioCfg.analogBandwidthHz)
    header.analogBandwidthHz = ioCfg.analogBandwidthHz;
end

capture = struct( ...
    'captureId', sprintf('%s-%u', fileName, header.sampleCount), ...
    'sourcePath', path, ...
    'sourceFormat', 'bvsp-usrp-ci16', ...
    'sampleFormat', 'ci16-le', ...
    'byteOrder', 'ieee-le', ...
    'headerBytes', 112, ...
    'iqScale', ioCfg.iqScale, ...
    'sampleRateHz', double(header.sampleRateHz), ...
    'centerFrequencyHz', double(header.centerFrequencyHz), ...
    'analogBandwidthHz', double(header.analogBandwidthHz), ...
    'sampleCount', header.sampleCount, ...
    'durationSec', double(header.sampleCount) / header.sampleRateHz, ...
    'device', header.device, ...
    'gainDb', double(header.gainDb), ...
    'fileBytes', uint64(fileInfo.bytes), ...
    'declaredFileBytes', header.declaredFileBytes, ...
    'fileIndex', header.fileIndex);
end

function header = readBvspHeader(path, fileBytes)
headerBytes = 112;
if fileBytes < headerBytes
    error('wbsr:io:captureInfo:BvspTooShort', ...
        'BVSP file is shorter than its 112-byte header.');
end

fid = fopen(path, 'rb', 'ieee-le');
if fid < 0
    error('wbsr:io:captureInfo:OpenFailed', ...
        'Cannot open file: %s', path);
end

declaredFileBytes = uint64(readAt(fid, 8, 'uint64=>double'));
fileIndex = uint32(readAt(fid, 28, 'uint32=>double'));

fseek(fid, 32, 'bof');
deviceBytes = fread(fid, 16, '*uint8').';
zeroPosition = find(deviceBytes == 0, 1);
if ~isempty(zeroPosition)
    deviceBytes = deviceBytes(1:zeroPosition - 1);
end

sampleRateHz = readAt(fid, 48, 'uint32=>double');
analogBandwidthHz = readAt(fid, 52, 'uint32=>double');
centerFrequencyHz = 1000 * readAt(fid, 56, 'uint32=>double');
gainDb = readAt(fid, 60, 'int32=>double');
fclose(fid);

if declaredFileBytes ~= 0 && declaredFileBytes ~= uint64(fileBytes)
    error('wbsr:io:captureInfo:BvspSizeMismatch', ...
        'The file size does not match the BVSP header.');
end

payloadBytes = fileBytes - headerBytes;
if mod(payloadBytes, 4) ~= 0
    error('wbsr:io:captureInfo:PayloadAlignment', ...
        'BVSP payload does not contain complete CI16 I/Q pairs.');
end

header = struct( ...
    'declaredFileBytes', declaredFileBytes, ...
    'fileIndex', fileIndex, ...
    'device', char(deviceBytes), ...
    'sampleRateHz', sampleRateHz, ...
    'analogBandwidthHz', analogBandwidthHz, ...
    'centerFrequencyHz', centerFrequencyHz, ...
    'gainDb', gainDb, ...
    'sampleCount', uint64(payloadBytes / 4));
end

function value = readAt(fid, byteOffset, precision)
fseek(fid, byteOffset, 'bof');
value = fread(fid, 1, precision);
end
