function state = coarseRegionInit(capture, stftState, regionConfig)
%COARSEREGIONINIT 建立逐帧频率区域合并所需的固定坐标和累计状态。
%
% Region 只合并同一个 STFT Frame 中相邻的 CFAR 检测单元，不在时间
% 方向建立关联。跨 Frame 的持续关系由后续 Tracker 单独处理。

% maximumGapBinCount 表示同一区域内部最多允许多少个未通过 CFAR 的
% frequency bin。默认允许一个小凹口，避免把同一窄带信号机械切开。
state.maximumGapBinCount = regionConfig.maximumGapBinCount;

% rfFrequencyHz 是 nfft x 1 的绝对射频 bin 中心；区域上下边界在 feed
% 中由首末 bin 中心各向外扩展半个 bin 得到。
state.frequencyBinSpacingHz = stftState.sampleRateHz / stftState.nfft;
state.rfFrequencyHz = capture.centerFrequencyHz + stftState.frequencyOffsetHz;

% 以下计数跨 Chunk 保留。frameRegionCount 是所有 Frame 产生的区域数，
% 不能解释为录制中存在的信号数量。
state.processedFrameCount = uint64(0);
state.frameRegionCount = uint64(0);
state.maximumRegionCountPerFrame = uint32(0);
end
