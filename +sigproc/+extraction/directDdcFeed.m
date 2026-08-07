function [state, channelizedChunk] = directDdcFeed(state, iqChunk)
%DIRECTDDCFEED 对一个连续宽带 IQ Chunk 执行有状态 DDC 和降采样。
%
% channelizedChunk.iq 是 complex single 窄带样点。sourceSampleStart/End
% 描述本次送入 DDC 的零基半开源样点范围，不是窄带数组下标。

if iqChunk.sourceSampleStart ~= state.expectedChunkStart
    error('sigproc:extraction:directDdcFeed:SampleGap', 'IqChunks are not continuous.');
end
state.expectedChunkStart = iqChunk.sourceSampleEnd;
state.ddcInputBufferIq = [state.ddcInputBufferIq; iqChunk.iq];

% DigitalDownConverter 锁定后要求每次输入长度一致。这里只调用固定
% 大小处理块，不足部分跨 Chunk 保留到 directDdcFlush。
processingBlockCount = floor(numel(state.ddcInputBufferIq) / state.processingBlockInputSampleCount);
if processingBlockCount == 0
    channelizedChunk = emptyChannelizedChunk(state);
    return;
end

processableInputSampleCount = processingBlockCount * state.processingBlockInputSampleCount;
outputIq = complex(single(zeros(processingBlockCount * state.processingBlockOutputSampleCount, 1)));
for processingBlockIndex = 1:processingBlockCount
    inputStartIndex = (processingBlockIndex - 1) * state.processingBlockInputSampleCount + 1;
    inputEndIndex = inputStartIndex + state.processingBlockInputSampleCount - 1;
    outputStartIndex = (processingBlockIndex - 1) * state.processingBlockOutputSampleCount + 1;
    outputEndIndex = outputStartIndex + state.processingBlockOutputSampleCount - 1;
    outputIq(outputStartIndex:outputEndIndex) = state.converter(state.ddcInputBufferIq(inputStartIndex:inputEndIndex));
end

sourceSampleStart = state.ddcInputBufferSourceSampleStart;
sourceSampleEnd = sourceSampleStart + uint64(processableInputSampleCount);
outputSampleStart = state.outputSampleCount;
outputSampleEnd = outputSampleStart + uint64(numel(outputIq));

channelizedChunk.iq = outputIq;
channelizedChunk.outputSampleStart = outputSampleStart;
channelizedChunk.outputSampleEnd = outputSampleEnd;
channelizedChunk.sourceSampleStart = sourceSampleStart;
channelizedChunk.sourceSampleEnd = sourceSampleEnd;

state.ddcInputBufferIq(1:processableInputSampleCount) = [];
state.ddcInputBufferSourceSampleStart = sourceSampleEnd;
state.processedSourceSampleCount = state.processedSourceSampleCount + uint64(processableInputSampleCount);
state.outputSampleCount = outputSampleEnd;
end

function channelizedChunk = emptyChannelizedChunk(state)
% 没有凑满一个降采样倍数时不补零，等待下一个真实输入 Chunk。
channelizedChunk.iq = complex(single(zeros(0, 1)));
channelizedChunk.outputSampleStart = state.outputSampleCount;
channelizedChunk.outputSampleEnd = state.outputSampleCount;
channelizedChunk.sourceSampleStart = state.ddcInputBufferSourceSampleStart;
channelizedChunk.sourceSampleEnd = state.ddcInputBufferSourceSampleStart;
end
