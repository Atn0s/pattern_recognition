function [state, channelizedTail, report] = directDdcFlush(state)
%DIRECTDDCFLUSH 处理最后的完整降采样组并结束 Direct DDC。

% System object 的最后一次调用仍需保持固定处理块长度。零只填在真实
% 输入之后；因滤波器是因果系统，保留的前部输出不会受到这些未来零
% 样点影响。补零对应的后部输出不会返回。
bufferedInputSampleCount = numel(state.ddcInputBufferIq);
processableInputSampleCount = floor(bufferedInputSampleCount / state.decimationFactor) * state.decimationFactor;
discardedInputTailSampleCount = bufferedInputSampleCount - processableInputSampleCount;

if processableInputSampleCount > 0
    paddedInputIq = complex(single(zeros(state.processingBlockInputSampleCount, 1)));
    paddedInputIq(1:processableInputSampleCount) = state.ddcInputBufferIq(1:processableInputSampleCount);
    paddedOutputIq = state.converter(paddedInputIq);
    realOutputSampleCount = processableInputSampleCount / state.decimationFactor;

    channelizedTail.iq = paddedOutputIq(1:realOutputSampleCount);
    channelizedTail.outputSampleStart = state.outputSampleCount;
    channelizedTail.outputSampleEnd = state.outputSampleCount + uint64(realOutputSampleCount);
    channelizedTail.sourceSampleStart = state.ddcInputBufferSourceSampleStart;
    channelizedTail.sourceSampleEnd = state.ddcInputBufferSourceSampleStart + uint64(processableInputSampleCount);

    state.processedSourceSampleCount = state.processedSourceSampleCount + uint64(processableInputSampleCount);
    state.outputSampleCount = channelizedTail.outputSampleEnd;
else
    channelizedTail.iq = complex(single(zeros(0, 1)));
    channelizedTail.outputSampleStart = state.outputSampleCount;
    channelizedTail.outputSampleEnd = state.outputSampleCount;
    channelizedTail.sourceSampleStart = state.ddcInputBufferSourceSampleStart;
    channelizedTail.sourceSampleEnd = state.ddcInputBufferSourceSampleStart;
end

report.processedSourceSampleCount = state.processedSourceSampleCount;
report.outputSampleCount = state.outputSampleCount;
report.discardedInputTailSampleCount = uint64(discardedInputTailSampleCount);
report.decimationFactor = state.decimationFactor;
report.processingBlockInputSampleCount = state.processingBlockInputSampleCount;
report.processingBlockOutputSampleCount = state.processingBlockOutputSampleCount;
report.inputSampleRateHz = state.inputSampleRateHz;
report.outputSampleRateHz = state.outputSampleRateHz;
report.centerRfFrequencyHz = state.centerRfFrequencyHz;
report.centerFrequencyOffsetHz = state.centerFrequencyOffsetHz;
report.channelBandwidthHz = state.channelBandwidthHz;
report.passbandRippleDb = state.passbandRippleDb;
report.stopbandAttenuationDb = state.stopbandAttenuationDb;

release(state.converter);
state.ddcInputBufferIq = complex(single(zeros(0, 1)));
end
