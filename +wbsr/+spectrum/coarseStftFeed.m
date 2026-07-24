function [state, spectrumFrames] = coarseStftFeed(state, iqChunk)
%COARSESTFTFEED 接收一个 IQ Chunk，输出其中能够完成的 STFT Frame。
%
% iqChunk 是 Reader 本次提供的一段连续 IQ，不代表一个 STFT 帧：
%   iqChunk.iq
%       复数源样点列向量。
%   iqChunk.sourceSampleStart
%       iqChunk.iq(1) 在原始采集中的零基绝对样点编号。
%   iqChunk.sourceSampleEnd
%       Chunk 末尾之后的绝对样点编号，因此 Chunk 使用半开区间
%       [sourceSampleStart, sourceSampleEnd)。
%
% spectrumFrames 返回本次新产生的所有完整 STFT 帧。帧的起点由
% state.nextFrameStart 和 state.hopSamples 决定，而不是由 Chunk
% 边界决定。未凑满 nfft 个样点的尾部会留在 state.bufferIq 中。

% STFT 的绝对样点坐标只有在输入连续时才可信。先拒绝丢样、重叠或
% 乱序的 Chunk，再把期望位置推进到当前 Chunk 的半开区间末端。
if iqChunk.sourceSampleStart ~= state.expectedChunkStart
    error('wbsr:spectrum:coarseStftFeed:SampleGap', 'IqChunks are not continuous.');
end
state.expectedChunkStart = iqChunk.sourceSampleEnd;

% Chunk 边界可能切在 STFT 帧中间，所以不能逐 Chunk 独立做 FFT。
% 将新样点接在缓存尾部，才能跨 Chunk 拼出同一帧。
state.bufferIq = [state.bufferIq; iqChunk.iq];

% nextFrameStart 和 bufferStart 都是原始采集中的零基绝对样点编号。
% 两者之差把“下一帧的绝对起点”转换成“它在缓存中的零基偏移”：
%
%   bufferIq(nextFrameBufferOffset + 1) <-> 源样点 nextFrameStart
%
% 当 hopSamples > nfft 且 Chunk 边界落在两个帧之间时，缓存开头可能
% 早于下一帧起点，因此不能总是直接从 bufferIq(1) 开始取帧。
nextFrameBufferOffset = double(state.nextFrameStart - state.bufferStart);
requiredBufferSampleCount = nextFrameBufferOffset + state.nfft;

% 缓存必须同时包含帧前可能被跳过的前缀和完整的 nfft 个帧样点。
% 如果还不够，只删除下一帧起点之前永远不会再使用的样点；已经属于
% 下一帧的部分必须保留，等待后续 Chunk 补齐。返回维度正确的空
% spectrumFrames，可让下游模块沿用同一处理路径。
if numel(state.bufferIq) < requiredBufferSampleCount
    state = discardUnusedBufferPrefix(state);
    spectrumFrames = emptySpectrumFrames(state);
    return;
end

% 第一帧已经确定完整。此后每多出 hopSamples 个样点，就又有一个
% 帧起点能够得到完整的 nfft 点分析窗。
samplesAfterFirstFrame = numel(state.bufferIq) - requiredBufferSampleCount;
frameCount = 1 + floor(samplesAfterFirstFrame / state.hopSamples);

% 每一列保存一个时域帧。预分配避免在循环中反复扩展矩阵。
frameIqMatrix = complex(single(zeros(state.nfft, frameCount)));
for frameIndex = 1:frameCount
    % MATLAB 数组从 1 开始，所以零基缓存偏移要加 1。后续帧只移动
    % hopSamples；这样同一代码可统一表示重叠、连续或有间隔的帧。
    firstBufferIndex = nextFrameBufferOffset + 1 + (frameIndex - 1) * state.hopSamples;
    lastBufferIndex = firstBufferIndex + state.nfft - 1;
    frameIqMatrix(:, frameIndex) = state.bufferIq(firstBufferIndex:lastBufferIndex);
end

% Hann 窗降低频谱泄漏；沿第 1 维对每一列独立做 FFT；fftshift 将
% 零频移到中央，使输出顺序与 state.frequencyOffsetHz 对齐。
windowedFrameIq = frameIqMatrix .* state.analysisWindow;
fftValues = fftshift(fft(windowedFrameIq, state.nfft, 1), 1);

% 输出线性功率谱密度而不是 dB，便于 NoiseModel 和其他下游算法在
% 需要时选择自己的功率域。除以 powerDensityScale 可补偿采样率和窗能量。
powerLinear = (real(fftValues).^2 + imag(fftValues).^2) / state.powerDensityScale;

% 为每帧保存原始采集中的绝对样点范围，确保结果可以回溯到源文件。
% frameSourceSampleEnd 是半开区间末端；中心时间使用帧内首末样点的
% 几何中心。
frameSourceOffsets = uint64((0:frameCount - 1) * state.hopSamples);
frameSourceSampleStart = state.nextFrameStart + frameSourceOffsets;
frameSourceSampleEnd = frameSourceSampleStart + uint64(state.nfft);
frameCenterTimeSec = (double(frameSourceSampleStart) + (state.nfft - 1) / 2) / state.sampleRateHz;

% powerLinear 的每一列对应一个帧；frequencyOffsetHz 是所有帧共用的
% 频率轴。sourceSampleStart/End 和 timeCenterSec 描述各列来自哪里。
spectrumFrames.powerLinear = single(powerLinear);
spectrumFrames.frequencyOffsetHz = state.frequencyOffsetHz;
spectrumFrames.sourceSampleStart = frameSourceSampleStart;
spectrumFrames.sourceSampleEnd = frameSourceSampleEnd;
spectrumFrames.timeCenterSec = frameCenterTimeSec;

% 下一帧起点按“已输出帧数 x 帧间隔”推进，而不是按本次 Chunk 长度
% 推进，因此改变 I/O 分块大小不会改变最终 STFT 帧的位置。
state.nextFrameStart = state.nextFrameStart + uint64(frameCount * state.hopSamples);
state.frameCount = state.frameCount + uint64(frameCount);

% 下一帧起点之前的缓存以后不可能再被使用：重叠时保留仍需复用的
% 尾部；有帧间空隙时则连同不会参与 STFT 的间隔样点一起删除。
state = discardUnusedBufferPrefix(state);
end

function state = discardUnusedBufferPrefix(state)
% 只删除绝对位置早于 nextFrameStart 的缓存前缀。min 防止下一帧尚
% 位于未接收的未来位置时，删除数量超过当前实际缓存长度。
samplesToDiscard = min(numel(state.bufferIq), double(state.nextFrameStart - state.bufferStart));

state.bufferIq(1:samplesToDiscard) = [];
state.bufferStart = state.bufferStart + uint64(samplesToDiscard);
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
