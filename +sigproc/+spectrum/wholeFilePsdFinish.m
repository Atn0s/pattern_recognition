function [state, wholeFilePsd, report] = wholeFilePsdFinish(state)
%WHOLEFILEPSDFINISH 结束 Welch 累积并输出整段录制的一维平均 PSD。

if state.frameCount == 0
    error('sigproc:spectrum:wholeFilePsdFinish:NoCompleteFrame', 'The capture is shorter than one Welch frame.');
end

averagePowerLinear = state.powerSumLinear / double(state.frameCount);

% averagePowerDb 是 nfft x 1 的平均功率谱密度，单位 dBFS/Hz；0 dBFS
% 参考输入 IQ 满量程，RF 频率轴由 Capture 中心频率平移得到。
wholeFilePsd.frequencyOffsetHz = state.frequencyOffsetHz;
wholeFilePsd.rfFrequencyHz = state.centerFrequencyHz + state.frequencyOffsetHz;
wholeFilePsd.averagePowerLinear = averagePowerLinear;
wholeFilePsd.averagePowerDb = pow2db(max(averagePowerLinear, realmin));
wholeFilePsd.frequencyBinSpacingHz = state.sampleRateHz / state.nfft;
wholeFilePsd.frameCount = state.frameCount;

% 已输出过 Frame 时，缓存开头的 overlapSamples 已经参与上一帧；
% 只有后面的新样点从未进入完整 Welch Frame。
discardedTailSampleCount = max(0, numel(state.wholeFilePsdInputBufferIq) - state.overlapSamples);
report.frameCount = state.frameCount;
report.discardedTailSampleCount = uint64(discardedTailSampleCount);
report.nfft = state.nfft;
report.overlapSamples = state.overlapSamples;
report.hopSamples = state.hopSamples;

state.wholeFilePsdInputBufferIq = complex(single(zeros(0, 1)));
end
