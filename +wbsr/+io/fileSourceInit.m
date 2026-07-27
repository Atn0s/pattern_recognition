function source = fileSourceInit(capture, ioConfig, sourceSampleCount)
%FILESOURCEINIT 打开录制文件，建立顺序读取 IQ Chunk 所需的状态。
%
% sourceSampleCount 是本次实际要处理的复数 IQ 样点总数，可以小于 capture.sampleCount；它不是单个 Chunk 的大小。

if nargin < 3
    sourceSampleCount = capture.sampleCount;
end

% Chunk 大小只决定每次 fread 的批量，不改变后续 STFT Frame 的位置。
chunkSampleCount = round(capture.sampleRateHz * ioConfig.chunkDurationSec);

fileId = fopen(capture.sourcePath, 'rb', capture.byteOrder);
if fseek(fileId, capture.headerBytes, 'bof') ~= 0
    fclose(fileId);
    error('wbsr:io:fileSourceInit:HeaderSeek', 'Cannot seek past the IQ capture header.');
end

% sampleFormat 决定 16-bit 容器是标准 CI16，还是需要对低 12 bit 做
% 符号扩展的 CH9364 数据；iqScale 则把两者映射到相同满量程。
source.fileId = fileId;
source.sampleFormat = capture.sampleFormat;
source.iqScale = capture.iqScale;
source.chunkSampleCount = double(chunkSampleCount);
source.sourceSampleCount = min(capture.sampleCount, sourceSampleCount);
source.nextSourceSample = uint64(0);
end
