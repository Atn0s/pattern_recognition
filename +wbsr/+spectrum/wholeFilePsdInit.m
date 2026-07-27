function state = wholeFilePsdInit(capture, frequencySearchConfig)
%WHOLEFILEPSDINIT 建立整段录制 Welch PSD 的增量累积状态。
%
% 这里的 Frame 只是 Welch 平均使用的 FFT 分段。模块只输出一条频率
% 轴上的平均 PSD，不保留逐帧时间检测结果。

% nfft 是每个 Welch Frame 的复数源样点数，也是输出 frequency bin
% 数。相邻 Frame 按 hopSamples 推进，Chunk 边界不改变 Frame 网格。
nfft = frequencySearchConfig.nfft;
overlapSamples = round(nfft * frequencySearchConfig.frameOverlapRatio);
hopSamples = nfft - overlapSamples;
analysisWindow = single(hann(nfft, 'periodic'));

% frequencyOffsetHz 是相对 Capture 中心频率的 nfft x 1 频偏轴，按
% [-Fs/2, Fs/2) 排列，单位 Hz。
frequencyBinSpacingHz = capture.sampleRateHz / nfft;
frequencyOffsetHz = ((-nfft / 2):(nfft / 2 - 1)).' * frequencyBinSpacingHz;

% wholeFilePsdInputBufferIq 只保留跨 Chunk 仍可能参与下一个 Welch
% Frame 的 complex single IQ；平均功率和不随录制时长增长。
state.nfft = nfft;
state.overlapSamples = overlapSamples;
state.hopSamples = hopSamples;
state.sampleRateHz = capture.sampleRateHz;
state.centerFrequencyHz = capture.centerFrequencyHz;
state.analysisWindow = analysisWindow;
state.frequencyOffsetHz = frequencyOffsetHz;
state.wholeFilePsdInputBufferIq = complex(single(zeros(0, 1)));
state.expectedChunkStart = uint64(0);
state.powerSumLinear = zeros(nfft, 1);
state.frameCount = uint64(0);
end
