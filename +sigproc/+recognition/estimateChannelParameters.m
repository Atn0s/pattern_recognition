function estimate = estimateChannelParameters(iq, sampleRateHz, searchHalfWidthHz, frameOverlapRatio)
%ESTIMATECHANNELPARAMETERS 在已提取窄带内细化载频和占用带宽。
%
% Direct DDC 的中心来自宽带粗 PSD。这里利用窄带较细的 Welch PSD
% 对高于局部底噪的净功率求质心，并按99%净信号功率计算占用带宽。
% frameOverlapRatio是相邻Welch Frame重复使用的样点比例，只影响
% 参数估计的平均次数，不改变NFFT、频率分辨率或DDC输出。

nfft = min(4096, 2 ^ floor(log2(numel(iq))));
analysisWindow = hann(nfft, 'periodic');
overlapSamples = round(frameOverlapRatio * nfft);
[~, frequencyOffsetHz, ~, powerLinearByFrame] = spectrogram(double(iq), analysisWindow, overlapSamples, nfft, sampleRateHz, 'centered', 'psd');
averagePowerLinear = mean(powerLinearByFrame, 2);
searchMask = abs(frequencyOffsetHz) <= searchHalfWidthHz;

% TETRA 的连续调制谱会覆盖搜索区的大部分 bin，中值会把信号本身当成
% 底噪。20% 分位数配合 3 dB 门限仍能覆盖宽调制谱，也能排除边缘底噪。
floorPowerLinear = localQuantile(averagePowerLinear(searchMask), 0.20);
occupiedMask = searchMask & averagePowerLinear >= 2 * floorPowerLinear;

if nnz(occupiedMask) >= 2
    % 固定搜索窗内总会残留少量噪声尖峰。先扣除噪声底并保留达到检测
    % 门限的频点，再用官方obw积分99%净信号功率，避免由最外侧孤立
    % 频点把带宽错误扩展到整个搜索窗。
    excessPowerDensityLinear = zeros(size(averagePowerLinear));
    excessPowerDensityLinear(occupiedMask) = averagePowerLinear(occupiedMask) - floorPowerLinear;
    centerFrequencyOffsetHz = sum(frequencyOffsetHz .* excessPowerDensityLinear) / sum(excessPowerDensityLinear);

    occupiedPowerPercent = 99;
    estimatedBandwidthHz = obw(excessPowerDensityLinear(searchMask), frequencyOffsetHz(searchMask), [], occupiedPowerPercent);
    method = 'welch_noise_subtracted_99_percent_obw';
else
    peakSearchPower = averagePowerLinear;
    peakSearchPower(~searchMask) = 0;
    [~, peakIndex] = max(peakSearchPower);
    centerFrequencyOffsetHz = frequencyOffsetHz(peakIndex);
    estimatedBandwidthHz = sampleRateHz / nfft;
    method = 'welch_peak';
end

estimate.centerFrequencyOffsetHz = centerFrequencyOffsetHz;
estimate.estimatedBandwidthHz = estimatedBandwidthHz;
estimate.frequencyBinSpacingHz = sampleRateHz / nfft;
estimate.floorPowerDb = pow2db(max(floorPowerLinear, realmin));
estimate.frameOverlapRatio = frameOverlapRatio;
estimate.frameCount = size(powerLinearByFrame, 2);
estimate.method = method;
end

function value = localQuantile(values, fraction)
values = sort(values(isfinite(values)));
index = max(1, min(numel(values), ceil(fraction * numel(values))));
value = values(index);
end
