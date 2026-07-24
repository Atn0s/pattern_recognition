function state = coarseStftInit(capture, spectrumConfig)
%COARSESTFTINIT 建立 STFT 分析窗、频率轴和增量处理状态。
%
% 术语和坐标约定：
%   source sample（源样点）：
%       原始采集数据中的复数 IQ 样点。源样点编号从 0 开始，且不随
%       IqChunk 的分块方式改变。
%   chunk（输入块）：
%       Reader 为了限制内存而一次交给算法的一段连续源样点。Chunk
%       边界只是 I/O 边界，不是 STFT 帧边界。
%   frame（频谱帧）：
%       一段长度为 nfft 的分析窗。第 k 帧从源样点
%       k * hopSamples 开始，因此帧位置与 Chunk 边界无关。
%   buffer（缓存）：
%       跨 Chunk 暂存的 IQ。它只保留下一帧或未来重叠帧还可能使用
%       的样点。

% nfft 决定每帧包含多少源样点以及每次 FFT 产生多少个频率 bin。
% hopSamples 决定相邻帧起点之间相隔多少源样点：
%   hopSamples < nfft  -> 帧重叠；
%   hopSamples = nfft  -> 无重叠连续覆盖；
%   hopSamples > nfft  -> 帧之间有未参与 STFT 的样点。
nfft = spectrumConfig.nfft;
hopSamples = round(capture.sampleRateHz * spectrumConfig.framePeriodSec);

% 使用周期 Hann 窗降低有限长度截帧造成的频谱泄漏。
windowSampleIndex = single((0:nfft - 1).');
analysisWindow = single(0.5) - single(0.5) .* cos(single(2 * pi) .* windowSampleIndex ./ single(nfft));

% fftshift 后的 bin 按 [-Fs/2, Fs/2) 排列。这里保存的是相对采集
% 中心频率的频偏，而不是绝对 RF 频率。
frequencyBinSpacingHz = capture.sampleRateHz / nfft;
frequencyOffsetHz = ((-nfft / 2):(nfft / 2 - 1)).' * frequencyBinSpacingHz;

% state 在每次 coarseStftFeed 调用之间持续存在。各字段含义如下：
%
%   nfft
%       每个 STFT 帧的源样点数，也是每帧的 FFT bin 数。
%   hopSamples
%       相邻 STFT 帧起点的源样点间隔；不是 Chunk 长度，也不是每次
%       必须从缓存删除的样点数。
%   sampleRateHz
%       原始采集的复数采样率，用于时间坐标和功率归一化。
%   analysisWindow
%       nfft x 1 的周期 Hann 窗，应用到每一个 STFT 帧。
%   powerDensityScale
%       Fs * sum(analysisWindow.^2)，用于把 FFT 模平方归一化为双边线性功率
%       谱密度。
%   frequencyOffsetHz
%       nfft x 1 的频率 bin 偏移，顺序与 fftshift 后的 FFT 一致。
%   bufferIq
%       尚可能被未来帧使用的复数 IQ 列向量。bufferIq(1) 对应
%       bufferStart 指定的绝对源样点。
%   bufferStart
%       bufferIq(1) 的零基绝对源样点编号。缓存为空时，它是下一次
%       追加数据所延续的源样点位置。
%   nextFrameStart
%       下一帧必须开始于哪个零基绝对源样点。它按 hopSamples 前进，
%       因而不受 Chunk 如何分割的影响。
%   expectedChunkStart
%       下一块输入 Chunk 应当开始于哪个绝对源样点，用来发现 Chunk
%       之间的丢样、重叠或乱序。
%   frameCount
%       从流开始到当前为止已经输出的 STFT 帧总数。
state.nfft = nfft;
state.hopSamples = hopSamples;
state.sampleRateHz = capture.sampleRateHz;
state.analysisWindow = analysisWindow;
state.powerDensityScale = single(capture.sampleRateHz * sum(double(analysisWindow).^2));
state.frequencyOffsetHz = frequencyOffsetHz;
state.bufferIq = complex(single(zeros(0, 1)));
state.bufferStart = uint64(0);
state.nextFrameStart = uint64(0);
state.expectedChunkStart = uint64(0);
state.frameCount = uint64(0);
end
