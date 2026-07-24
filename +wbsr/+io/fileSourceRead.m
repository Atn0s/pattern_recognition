function [source, iqChunk, sourceEnded] = fileSourceRead(source)
%FILESOURCEREAD 读取下一段连续 CI16，并转换为 complex single IQ。
%
% iqChunk.sourceSampleStart/End 使用零基半开区间 [start, end)，与 MATLAB 中 iqChunk.iq 的一基数组下标不同。

if source.nextSourceSample >= source.sourceSampleCount
    iqChunk = [];
    sourceEnded = true;
    return;
end

chunkSampleCount = min(uint64(source.chunkSampleCount), source.sourceSampleCount - source.nextSourceSample);

% 文件中每个复数样点按 I、Q 两个 int16 交错保存。
interleavedInt16 = fread(source.fileId, double(2 * chunkSampleCount), '*int16');
if numel(interleavedInt16) ~= double(2 * chunkSampleCount)
    error('wbsr:io:fileSourceRead:ShortRead', 'The IQ file ended before the expected sample position.');
end

iqScale = single(source.iqScale);
iValues = single(interleavedInt16(1:2:end)) ./ iqScale;
qValues = single(interleavedInt16(2:2:end)) ./ iqScale;

sourceSampleStart = source.nextSourceSample;
sourceSampleEnd = sourceSampleStart + chunkSampleCount;

% Chunk 只携带下游当前真正使用的数据和源坐标，避免复制 capture 元数据。
iqChunk.iq = complex(iValues, qValues);
iqChunk.sourceSampleStart = sourceSampleStart;
iqChunk.sourceSampleEnd = sourceSampleEnd;

source.nextSourceSample = sourceSampleEnd;
sourceEnded = sourceSampleEnd >= source.sourceSampleCount;
end
