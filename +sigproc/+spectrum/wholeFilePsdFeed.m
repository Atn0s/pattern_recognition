function state = wholeFilePsdFeed(state, iqChunk)
%WHOLEFILEPSDFEED 将一个连续 IQ Chunk 累积到整段录制的平均 PSD。
%
% state 只跨调用保留不足一个分析窗的 IQ、重叠样点和每个频率 bin
% 的功率和，不保存完整宽带 IQ 或逐帧频谱矩阵。

% 源样点必须连续，否则整段平均 PSD 仍能算出数值，却不再对应声明的
% Capture 时间范围，因此这里保留这一项必要检查。
if iqChunk.sourceSampleStart ~= state.expectedChunkStart
    error('sigproc:spectrum:wholeFilePsdFeed:SampleGap', 'IqChunks are not continuous.');
end
state.expectedChunkStart = iqChunk.sourceSampleEnd;
state.wholeFilePsdInputBufferIq = [state.wholeFilePsdInputBufferIq; iqChunk.iq];

if numel(state.wholeFilePsdInputBufferIq) < state.nfft
    return;
end

% spectrogram 使用与 pwelch 相同的 Hann 分窗和 PSD 标度。本模块立即
% 沿时间列求和，因此 Frame 只作为 Welch 统计的内部计算单元。
[~, ~, ~, powerTwosidedLinear] = spectrogram(state.wholeFilePsdInputBufferIq, state.analysisWindow, state.overlapSamples, state.nfft, state.sampleRateHz, 'twosided', 'psd');
powerLinear = fftshift(powerTwosidedLinear, 1);
newFrameCount = size(powerLinear, 2);
state.powerSumLinear = state.powerSumLinear + sum(double(powerLinear), 2);
state.frameCount = state.frameCount + uint64(newFrameCount);

% 每个已完成 Frame 只推进一个 hop，留下的重叠样点继续参与下一个
% Frame，使修改 I/O Chunk 大小时仍得到同一组 Welch 分段。
processedHopSampleCount = newFrameCount * state.hopSamples;
state.wholeFilePsdInputBufferIq(1:processedHopSampleCount) = [];
end
