function estimate = estimateChannelParameters(iq, sampleRateHz, searchHalfWidthHz)
%ESTIMATECHANNELPARAMETERS 在已提取窄带内细化载频和占用带宽。
%
% Direct DDC 的中心来自宽带粗 PSD。这里利用窄带较细的 Welch PSD
% 对高于局部底噪的净功率求质心，得到后续鉴频使用的残余频偏。

nfft = min(4096, 2 ^ floor(log2(numel(iq))));
analysisWindow = hann(nfft, 'periodic');
overlapSamples = round(0.5 * nfft);
[~, frequencyOffsetHz, ~, powerLinearByFrame] = spectrogram(double(iq), analysisWindow, overlapSamples, nfft, sampleRateHz, 'centered', 'psd');
averagePowerLinear = mean(powerLinearByFrame, 2);
searchMask = abs(frequencyOffsetHz) <= searchHalfWidthHz;

% TETRA 的连续调制谱会覆盖搜索区的大部分 bin，中值会把信号本身当成
% 底噪。20% 分位数配合 3 dB 门限仍能覆盖宽调制谱，也能排除边缘底噪。
floorPowerLinear = localQuantile(averagePowerLinear(searchMask), 0.20);
occupiedMask = searchMask & averagePowerLinear >= 2 * floorPowerLinear;

if nnz(occupiedMask) >= 2
    excessPowerLinear = max(averagePowerLinear(occupiedMask) - floorPowerLinear, 0);
    occupiedFrequencyHz = frequencyOffsetHz(occupiedMask);
    centerFrequencyOffsetHz = sum(occupiedFrequencyHz .* excessPowerLinear) / sum(excessPowerLinear);
    estimatedBandwidthHz = occupiedFrequencyHz(end) - occupiedFrequencyHz(1) + sampleRateHz / nfft;
    method = 'welch_excess_power_centroid';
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
estimate.method = method;
end

function value = localQuantile(values, fraction)
values = sort(values(isfinite(values)));
index = max(1, min(numel(values), ceil(fraction * numel(values))));
value = values(index);
end
