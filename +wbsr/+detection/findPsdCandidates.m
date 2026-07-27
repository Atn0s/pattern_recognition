function frequencySearch = findPsdCandidates(capture, wholeFilePsd, searchConfig, frequencySearchConfig)
%FINDPSDCANDIDATES 在整段平均 PSD 上划分值得信道化的频带。
%
% 输出按 powerAboveFloorDb 从强到弱排列。这里不判断具体制式，也不
% 把较弱候选永久删除；正式识别入口会处理所有返回的候选。

frequencyOffsetHz = wholeFilePsd.frequencyOffsetHz;
searchHalfBandwidthHz = capture.analogBandwidthHz / 2 - searchConfig.edgeGuardWidthHz;
searchFrequencyMask = abs(frequencyOffsetHz) <= searchHalfBandwidthHz & abs(frequencyOffsetHz) >= searchConfig.dcGuardHalfWidthHz;

% 全带宽有效 bin 的中值是当前快速能量检测的统一参考底。它复现旧
% PSD 扫描的简单判据，暂不引入 NoiseModel、CFAR 或时间跟踪。
searchFloorDb = median(wholeFilePsd.averagePowerDb(searchFrequencyMask));
powerAboveFloorDb = wholeFilePsd.averagePowerDb - searchFloorDb;
peakSearchValuesDb = powerAboveFloorDb;
peakSearchValuesDb(~searchFrequencyMask) = min(powerAboveFloorDb(searchFrequencyMask)) - 100;

minimumPeakDistanceBins = max(1, round(frequencySearchConfig.minimumCandidateSpacingHz / wholeFilePsd.frequencyBinSpacingHz));
if max(peakSearchValuesDb) < frequencySearchConfig.minimumPowerAboveFloorDb
    peakAboveFloorDb = zeros(0, 1);
    peakBinIndices = zeros(0, 1);
else
    [peakAboveFloorDb, peakBinIndices] = findpeaks(peakSearchValuesDb, 'MinPeakHeight', frequencySearchConfig.minimumPowerAboveFloorDb, 'MinPeakDistance', minimumPeakDistanceBins, 'SortStr', 'descend');
end

candidateCount = min(numel(peakBinIndices), frequencySearchConfig.maximumCandidateCount);
peakBinIndices = peakBinIndices(1:candidateCount);
peakAboveFloorDb = peakAboveFloorDb(1:candidateCount);
candidates = repmat(candidateTemplate(), candidateCount, 1);
floorPowerLinear = db2pow(searchFloorDb);

for candidateIndex = 1:candidateCount
    peakBinIndex = peakBinIndices(candidateIndex);
    peakFrequencyOffsetHz = frequencyOffsetHz(peakBinIndex);

    % 同一调制谱可能在中心附近出现多个峰。用最小候选间隔的一半建立
    % 局部频带，并对高于门限的净功率加权，得到比单个 FFT bin 更稳
    % 定的粗中心频率。
    localFrequencyMask = abs(frequencyOffsetHz - peakFrequencyOffsetHz) <= frequencySearchConfig.minimumCandidateSpacingHz / 2;
    occupiedLocalMask = localFrequencyMask & searchFrequencyMask & powerAboveFloorDb >= frequencySearchConfig.minimumPowerAboveFloorDb;
    occupiedBinIndices = find(occupiedLocalMask);
    excessPowerLinear = max(wholeFilePsd.averagePowerLinear(occupiedBinIndices) - floorPowerLinear, 0);
    centerFrequencyOffsetHz = sum(frequencyOffsetHz(occupiedBinIndices) .* excessPowerLinear) / sum(excessPowerLinear);

    lowerFrequencyOffsetHz = frequencyOffsetHz(occupiedBinIndices(1)) - wholeFilePsd.frequencyBinSpacingHz / 2;
    upperFrequencyOffsetHz = frequencyOffsetHz(occupiedBinIndices(end)) + wholeFilePsd.frequencyBinSpacingHz / 2;

    candidate.rank = candidateIndex;
    candidate.centerRfFrequencyHz = capture.centerFrequencyHz + centerFrequencyOffsetHz;
    candidate.centerFrequencyOffsetHz = centerFrequencyOffsetHz;
    candidate.lowerRfFrequencyHz = capture.centerFrequencyHz + lowerFrequencyOffsetHz;
    candidate.upperRfFrequencyHz = capture.centerFrequencyHz + upperFrequencyOffsetHz;
    candidate.estimatedBandwidthHz = upperFrequencyOffsetHz - lowerFrequencyOffsetHz;
    candidate.peakRfFrequencyHz = wholeFilePsd.rfFrequencyHz(peakBinIndex);
    candidate.peakPowerDb = wholeFilePsd.averagePowerDb(peakBinIndex);
    candidate.searchFloorDb = searchFloorDb;
    candidate.powerAboveFloorDb = peakAboveFloorDb(candidateIndex);
    candidates(candidateIndex) = candidate;
end

frequencySearch = wholeFilePsd;
frequencySearch.searchFrequencyMask = searchFrequencyMask;
frequencySearch.searchFloorDb = searchFloorDb;
frequencySearch.detectionThresholdDb = searchFloorDb + frequencySearchConfig.minimumPowerAboveFloorDb;
frequencySearch.powerAboveFloorDb = powerAboveFloorDb;
frequencySearch.candidates = candidates;
frequencySearch.candidateCount = numel(candidates);
end

function candidate = candidateTemplate()
% 固定字段模板让无候选时自然得到 0 x 1 结构，不伪造最大谱峰。
candidate = struct('rank', 0, 'centerRfFrequencyHz', NaN, 'centerFrequencyOffsetHz', NaN, 'lowerRfFrequencyHz', NaN, 'upperRfFrequencyHz', NaN, 'estimatedBandwidthHz', NaN, 'peakRfFrequencyHz', NaN, 'peakPowerDb', NaN, 'searchFloorDb', NaN, 'powerAboveFloorDb', NaN);
end
