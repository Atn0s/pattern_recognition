function state = coarseStftInit(capture, spectrumConfig)
%COARSESTFTINIT 建立官方 STFT 所需参数和跨 Chunk 适配状态。
%
% 术语和坐标约定：
%   source sample（源样点）：
%       原始采集数据中的复数 IQ 样点。源样点编号从 0 开始，且不随
%       IqChunk 的分块方式改变。
%   chunk（输入块）：
%       Reader 为了限制内存而一次交给算法的一段连续源样点。Chunk
%       边界只是 I/O 边界，不是 STFT 帧边界。
%   frame（频谱帧）：
%       一段长度为 nfft 的分析窗及其功率谱。相邻帧按 hopSamples
%       推进，默认 50% 重叠，因此所有中间样点都会参与分析。
%   buffer（缓存）：
%       跨 Chunk 保留、尚可能被下一帧使用的连续 IQ 样点。

% nfft 决定每帧的样点数和频率 bin 数。当前重叠配置使
% hopSamples <= nfft，因而不会为了降低计算量跳过中间样点。
nfft = spectrumConfig.nfft;
frameOverlapRatio = spectrumConfig.frameOverlapRatio;
overlapSamples = round(nfft * frameOverlapRatio);
hopSamples = nfft - overlapSamples;

% 使用 Signal Processing Toolbox 的周期 Hann 窗，避免复制官方已有
% 的窗函数公式；single 与输入 IQ 类型一致，减少中间矩阵内存。
analysisWindow = single(hann(nfft, 'periodic'));

% fftshift 后的 bin 按 [-Fs/2, Fs/2) 排列。这里保存的是相对采集
% 中心频率的频偏，而不是绝对 RF 频率。
frequencyBinSpacingHz = capture.sampleRateHz / nfft;
frequencyOffsetHz = ((-nfft / 2):(nfft / 2 - 1)).' * frequencyBinSpacingHz;

% state 在每次 coarseStftFeed 调用之间持续存在。各字段含义如下：
%
%   nfft
%       每个 STFT 帧的源样点数，也是每帧的 FFT bin 数。
%   overlapSamples
%       相邻帧重复使用的源样点数。默认 nfft/2，使周期 Hann 窗覆盖
%       连续且避免帧边界附近的短突发只获得接近零的窗权重。
%   hopSamples
%       相邻帧起点的源样点间隔，等于 nfft - overlapSamples。
%   sampleRateHz
%       原始采集的复数采样率，单位 Hz，用于 PSD 和时间坐标。
%   analysisWindow
%       nfft x 1 single 周期 Hann 窗，由官方 hann 函数生成。
%   frequencyOffsetHz
%       nfft x 1 的频率 bin 偏移，顺序与 fftshift 后的 FFT 一致。
%   stftInputBufferIq
%       STFT 跨 Chunk 缓存，complex single 列向量。开头始终是
%       下一帧起点；处理后只保留重叠区和不足一帧的新样点。
%   stftInputBufferSourceSampleStart
%       stftInputBufferIq(1) 对应的零基绝对源样点编号。
%   expectedChunkStart
%       下一块输入 Chunk 应开始的零基绝对源样点，用于发现丢样、
%       重叠或乱序；它描述 Reader 进度，不是 STFT 帧起点。
%   frameCount
%       从流开始到当前为止已经输出的 STFT 帧总数。
state.nfft = nfft;
state.overlapSamples = overlapSamples;
state.hopSamples = hopSamples;
state.sampleRateHz = capture.sampleRateHz;
state.analysisWindow = analysisWindow;
state.frequencyOffsetHz = frequencyOffsetHz;
state.stftInputBufferIq = complex(single(zeros(0, 1)));
state.stftInputBufferSourceSampleStart = uint64(0);
state.expectedChunkStart = uint64(0);
state.frameCount = uint64(0);
end
