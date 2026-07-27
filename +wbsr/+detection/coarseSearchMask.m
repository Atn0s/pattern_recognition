function searchFrequencyMask = coarseSearchMask(capture, stftState, searchConfig)
%COARSESEARCHMASK 标出允许宽带检测的 frequency bin。
%
% 输出是 nfft x 1 logical。true 表示该 bin 位于 SDR 有效模拟带宽内，
% 同时避开零中频 DC 附近；NoiseModel 和 CFAR 可以共用这一定义。

searchHalfBandwidthHz = capture.analogBandwidthHz / 2 - searchConfig.edgeGuardWidthHz;
frequencyOffsetHz = stftState.frequencyOffsetHz;
searchFrequencyMask = abs(frequencyOffsetHz) <= searchHalfBandwidthHz ...
    & abs(frequencyOffsetHz) >= searchConfig.dcGuardHalfWidthHz;
end
