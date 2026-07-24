function [state, report] = coarseStftFlush(state)
%COARSESTFTFLUSH 结束输入流，不为最后一个不完整 Frame 补零。

% 文件结束后，缓存中不足 nfft 的样点无法组成与其他帧等价的完整
% 分析窗。这里选择不补零，以免产生统计特性不同的额外频谱帧；只在
% report 中记录被丢弃的尾部样点数，便于调用方检查数据覆盖范围。
report.frameCount = state.frameCount;
report.discardedTailSampleCount = uint64(numel(state.bufferIq));

state.bufferIq = complex(single(zeros(0, 1)));
end
