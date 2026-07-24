function [state, report] = coarseStftFlush(state)
%COARSESTFTFLUSH 结束输入流，不为最后一个不完整 Frame 补零。

% 已经输出过 Frame 时，缓存开头 overlapSamples 个样点已属于上一帧，
% 只是为了可能组成下一帧而保留；只有其后的新样点从未进入完整窗。
% 不补零可避免制造统计特性不同的额外频谱帧。
report.frameCount = state.frameCount;
if state.frameCount == 0
    discardedTailSampleCount = numel(state.stftInputBufferIq);
else
    discardedTailSampleCount = max(0, numel(state.stftInputBufferIq) - state.overlapSamples);
end
report.discardedTailSampleCount = uint64(discardedTailSampleCount);

state.stftInputBufferIq = complex(single(zeros(0, 1)));
end
