function [state, spectrumFrames] = coarseStftFeed(state, iqChunk)
%COARSESTFTFEED 用官方 spectrogram 处理缓存中所有完整 STFT Frame。
%
% iqChunk 是 Reader 本次提供的一段连续 IQ，不代表一个 STFT 帧：
%   iqChunk.iq
%       complex single 源样点列向量。
%   iqChunk.sourceSampleStart
%       iqChunk.iq(1) 在原始采集中的零基绝对样点编号。
%   iqChunk.sourceSampleEnd
%       Chunk 末尾之后的绝对样点编号，因此 Chunk 使用半开区间
%       [sourceSampleStart, sourceSampleEnd)。
%
% spectrumFrames 的行对应频率 bin，列对应本次新产生的 Frame。
% Chunk 只负责分批输入；相邻 Frame 连续或重叠，不跳过中间样点。

% STFT 的绝对样点坐标只有在输入连续时才可信。先拒绝丢样、重叠或
% 乱序的 Chunk，再把期望位置推进到当前 Chunk 的半开区间末端。
if iqChunk.sourceSampleStart ~= state.expectedChunkStart
    error('wbsr:spectrum:coarseStftFeed:SampleGap', 'IqChunks are not continuous.');
end
state.expectedChunkStart = iqChunk.sourceSampleEnd;

% Chunk 边界可能切在分析窗中间。缓存只负责把这些边界重新拼成连续
% 输入，不再承担稀疏抽帧；因此改变 Chunk 大小不会改变 Frame 网格。
state.stftInputBufferIq = [state.stftInputBufferIq; iqChunk.iq];

% spectrogram 只输出完整分析窗。不足 nfft 的尾部必须跨 Chunk 保留，
% 否则每个 I/O 边界都会人为丢掉一段样点。
if numel(state.stftInputBufferIq) < state.nfft
    spectrumFrames = emptySpectrumFrames(state);
    return;
end

% spectrogram 同时完成分帧、Hann 加窗、FFT 和 PSD 归一化。请求
% [0, Fs) 双边频率后再 fftshift，可保留项目既有的 [-Fs/2, Fs/2)
% 坐标约定；输出仍为 single 线性功率谱密度。
[~, ~, ~, powerTwosidedLinear] = spectrogram( ...
    state.stftInputBufferIq, state.analysisWindow, state.overlapSamples, ...
    state.nfft, state.sampleRateHz, 'twosided', 'psd');
powerLinear = fftshift(powerTwosidedLinear, 1);
frameCount = size(powerLinear, 2);

% 为每帧保存原始采集中的绝对样点范围，确保结果可以回溯到源文件。
% frameSourceSampleEnd 是半开区间末端；中心时间使用帧内首末样点的
% 几何中心。
frameSourceOffsets = uint64((0:frameCount - 1) * state.hopSamples);
frameSourceSampleStart = state.stftInputBufferSourceSampleStart + frameSourceOffsets;
frameSourceSampleEnd = frameSourceSampleStart + uint64(state.nfft);
frameCenterTimeSec = (double(frameSourceSampleStart) + (state.nfft - 1) / 2) / state.sampleRateHz;

% powerLinear 的每一列对应一个帧；frequencyOffsetHz 是所有帧共用的
% 频率轴。sourceSampleStart/End 和 timeCenterSec 描述各列来自哪里。
spectrumFrames.powerLinear = single(powerLinear);
spectrumFrames.frequencyOffsetHz = state.frequencyOffsetHz;
spectrumFrames.sourceSampleStart = frameSourceSampleStart;
spectrumFrames.sourceSampleEnd = frameSourceSampleEnd;
spectrumFrames.timeCenterSec = frameCenterTimeSec;

% 每输出一帧只推进一个 hop，不能删除完整 nfft；保留下来的
% overlapSamples 会成为下一帧的前半部分。末尾不足一帧的新样点也
% 一并等待后续 Chunk，因此每个中间样点都会进入至少一个完整帧。
processedHopSampleCount = frameCount * state.hopSamples;
state.stftInputBufferIq(1:processedHopSampleCount) = [];
state.stftInputBufferSourceSampleStart = state.stftInputBufferSourceSampleStart ...
    + uint64(processedHopSampleCount);
state.frameCount = state.frameCount + uint64(frameCount);
end

function spectrumFrames = emptySpectrumFrames(state)
% 保留与正常输出相同的字段和行数，只把帧数设为 0。下游可直接用
% size(spectrumFrames.powerLinear, 2) 判断本次没有产生完整帧。
spectrumFrames.powerLinear = single(zeros(state.nfft, 0));
spectrumFrames.frequencyOffsetHz = state.frequencyOffsetHz;
spectrumFrames.sourceSampleStart = uint64(zeros(1, 0));
spectrumFrames.sourceSampleEnd = uint64(zeros(1, 0));
spectrumFrames.timeCenterSec = zeros(1, 0);
end
