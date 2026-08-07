function [source, iqChunk, sourceEnded] = fileSourceRead(source)
%FILESOURCEREAD 读取下一段连续交织I/Q，并转换为complex single IQ。
%
% iqChunk.sourceSampleStart/End 使用零基半开区间 [start, end)，与 MATLAB 中 iqChunk.iq 的一基数组下标不同。

if source.nextSourceSample >= source.sourceSampleCount
    iqChunk = [];
    sourceEnded = true;
    return;
end

chunkSampleCount = min(uint64(source.chunkSampleCount), source.sourceSampleCount - source.nextSourceSample);

% 文件中每个复数 sample 都由 I、Q 两个 16-bit 容器组成。格式差异只在
% I/O 边界处理，下游始终接收相同范围的 complex single IQ。
interleavedComponentCount = double(2 * chunkSampleCount);
interleavedComponents = readInterleavedComponents(source, interleavedComponentCount);
if numel(interleavedComponents) ~= interleavedComponentCount
    error('sigproc:io:fileSourceRead:ShortRead', 'The IQ file ended before the expected sample position.');
end

iqScale = single(source.iqScale);
iValues = interleavedComponents(1:2:end) ./ iqScale;
qValues = interleavedComponents(2:2:end) ./ iqScale;

sourceSampleStart = source.nextSourceSample;
sourceSampleEnd = sourceSampleStart + chunkSampleCount;

% Chunk 只携带下游当前真正使用的数据和源坐标，避免复制 capture 元数据。
iqChunk.iq = complex(iValues, qValues);
iqChunk.sourceSampleStart = sourceSampleStart;
iqChunk.sourceSampleEnd = sourceSampleEnd;

source.nextSourceSample = sourceSampleEnd;
sourceEnded = sourceSampleEnd >= source.sourceSampleCount;
end

function interleavedComponents = readInterleavedComponents(source, componentCount)
if strcmp(source.sampleFormat, 'ci16-le')
    interleavedComponents = single(fread(source.fileId, componentCount, '*int16'));
elseif strcmp(source.sampleFormat, 'ci12-lsb-in-u16-le')
    rawWords = fread(source.fileId, componentCount, '*uint16');

    % 设备输出的高 4 bit 不是可靠符号位。只保留低 12 bit，再按二补码
    % 映射到 [-2048, 2047]，与采集软件的两次 bitshift 语义一致。
    interleavedComponents = single(bitand(rawWords, uint16(4095)));
    negativeComponentMask = interleavedComponents >= 2048;
    interleavedComponents(negativeComponentMask) = interleavedComponents(negativeComponentMask) - 4096;
elseif strcmp(source.sampleFormat, 'ci12-signed-text')
    % capture.m已经把12-bit采样转成有符号十进制文本。fscanf指定数量
    % 后会保留文件位置，使两遍式pipeline仍能按Chunk顺序读取。
    interleavedComponents = single(fscanf(source.fileId, '%d', componentCount));
else
    error('sigproc:io:fileSourceRead:UnsupportedSampleFormat', 'The capture sample format is not supported by FileSource.');
end
end
