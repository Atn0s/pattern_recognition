function state = overviewInit(capture, stftState, spectrumConfig, sourceSampleCount)
%OVERVIEWINIT 为完整录制分配有界的时频显示矩阵。
%
% Overview 只用于显示。它会合并 frequency bin 和 STFT Frame，以便
% 输入文件变长时内存仍由 maxDisplay... 参数限制。

if nargin < 4
    sourceSampleCount = capture.sampleCount;
end

% 采样带宽可能大于 SDR 的有效模拟带宽，显示时排除无效的两侧频率。
frequencyOffsetHz = stftState.frequencyOffsetHz;
validFrequencyMask = abs(frequencyOffsetHz) <= capture.analogBandwidthHz / 2;
validFrequencyBinIndices = find(validFrequencyMask);

% 多个 FFT bin 可以合并成一个显示行；检测算法不使用这个降采样结果。
frequencyBinsPerDisplayRow = ceil(numel(validFrequencyBinIndices) / spectrumConfig.maxDisplayFrequencyBins);
displayFrequencyBinCount = ceil(numel(validFrequencyBinIndices) / frequencyBinsPerDisplayRow);
displayFrequencyHz = zeros(displayFrequencyBinCount, 1);

for displayRowIndex = 1:displayFrequencyBinCount
    firstListIndex = (displayRowIndex - 1) * frequencyBinsPerDisplayRow + 1;
    lastListIndex = min(displayRowIndex * frequencyBinsPerDisplayRow, numel(validFrequencyBinIndices));
    sourceFrequencyBinIndices = validFrequencyBinIndices(firstListIndex:lastListIndex);
    displayFrequencyHz(displayRowIndex) = capture.centerFrequencyHz + mean(frequencyOffsetHz(sourceFrequencyBinIndices));
end

% 预先计算最大显示列数，避免随文件长度不断扩展矩阵。
expectedFrameCount = 0;
if sourceSampleCount >= uint64(stftState.nfft)
    expectedFrameCount = 1 + floor((double(sourceSampleCount) - stftState.nfft) / stftState.hopSamples);
end
framesPerDisplayColumn = max(1, ceil(expectedFrameCount / spectrumConfig.maxDisplayTimeBins));
displayTimeBinCapacity = max(1, ceil(expectedFrameCount / framesPerDisplayColumn));

% 频率合并规则在每次 append 时复用。
state.validFrequencyBinIndices = validFrequencyBinIndices;
state.frequencyBinsPerDisplayRow = frequencyBinsPerDisplayRow;
state.displayFrequencyHz = displayFrequencyHz;
state.framesPerDisplayColumn = framesPerDisplayColumn;

% 所有显示矩阵的行是 RF frequency bin，列是聚合后的 time bin。
state.powerDb = nan(displayFrequencyBinCount, displayTimeBinCapacity, 'single');
state.noiseFloorDb = nan(displayFrequencyBinCount, displayTimeBinCapacity, 'single');
state.powerAboveNoiseDb = nan(displayFrequencyBinCount, displayTimeBinCapacity, 'single');
state.powerAboveCfarThresholdDb = nan(displayFrequencyBinCount, displayTimeBinCapacity, 'single');
state.noiseModelReadinessRatio = nan(1, displayTimeBinCapacity, 'single');
state.timeSec = nan(1, displayTimeBinCapacity);
state.sourceSampleStart = zeros(1, displayTimeBinCapacity, 'uint64');
state.sourceSampleEnd = zeros(1, displayTimeBinCapacity, 'uint64');

% pending... 字段只累计尚未凑满一个显示 time bin 的 Frame。
state.pendingPowerMaximumLinear = zeros(displayFrequencyBinCount, 1, 'single');
state.pendingNoiseFloorSumDb = zeros(displayFrequencyBinCount, 1, 'single');
state.pendingNoiseValueCount = zeros(displayFrequencyBinCount, 1, 'single');
state.pendingPowerAboveNoiseMaximumDb = -inf(displayFrequencyBinCount, 1, 'single');
state.pendingPowerAboveCfarThresholdMaximumDb = -inf(displayFrequencyBinCount, 1, 'single');
state.pendingReadinessRatioSum = single(0);
state.pendingFrameCount = 0;
state.pendingCenterTimeSumSec = 0;
state.pendingSourceSampleStart = uint64(0);
state.pendingSourceSampleEnd = uint64(0);

state.writtenTimeBinCount = 0;
state.inputFrameCount = uint64(0);

% 这些元数据随最终 Overview 返回，用于绘图和结果追溯。
state.captureId = capture.captureId;
state.sourcePath = capture.sourcePath;
state.sampleRateHz = capture.sampleRateHz;
state.centerFrequencyHz = capture.centerFrequencyHz;
state.analogBandwidthHz = capture.analogBandwidthHz;
state.nfft = stftState.nfft;
state.overlapSamples = stftState.overlapSamples;
state.hopSamples = stftState.hopSamples;
end
