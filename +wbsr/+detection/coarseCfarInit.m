function state = coarseCfarInit(stftState, searchFrequencyMask, cfarConfig)
%COARSECFARINIT 建立官方一维 CFAR 和可以安全检测的 CUT 索引。
%
% searchFrequencyMask 是 nfft x 1 logical，true 表示该 frequency bin
% 可以参与宽带搜索。CFAR 只检测训练窗口完全位于该区域内的 CUT。

frequencyBinSpacingHz = stftState.sampleRateHz / stftState.nfft;
guardCellCountEachSide = ceil(cfarConfig.guardBandHalfWidthHz / frequencyBinSpacingHz);
trainingCellCountEachSide = ceil(cfarConfig.trainingBandWidthEachSideHz / frequencyBinSpacingHz);

% 官方对象要求 Guard 和 Training 数量为两侧总和，因此两个值都是偶数。
guardCellCount = 2 * guardCellCountEachSide;
trainingCellCount = 2 * trainingCellCountEachSide;
cfarWindowHalfWidthBinCount = guardCellCountEachSide + trainingCellCountEachSide;
cfarWindowBinCount = 2 * cfarWindowHalfWidthBinCount + 1;

% CUT 的完整窗口不能越过模拟带宽边缘或穿过 DC 保护区。卷积只用于
% 统计窗口中的有效 bin 数，避免把 NaN 送入官方 CFAR 训练单元。
validBinCountInCfarWindow = conv(single(searchFrequencyMask), ones(cfarWindowBinCount, 1, 'single'), 'same');
cutFrequencyMask = validBinCountInCfarWindow == cfarWindowBinCount;
cutFrequencyBinIndices = find(cutFrequencyMask);

% phased.CFARDetector 直接处理 frequency bin x Frame 功率矩阵。
detector = phased.CFARDetector( ...
    'Method', cfarConfig.method, ...
    'NumGuardCells', guardCellCount, ...
    'NumTrainingCells', trainingCellCount, ...
    'ThresholdFactor', 'Auto', ...
    'ProbabilityFalseAlarm', cfarConfig.falseAlarmProbabilityPerCut, ...
    'OutputFormat', 'CUT result', ...
    'ThresholdOutputPort', true);

% 以下派生参数用于报告、测试以及以后与自研实现逐项对照。
state.detector = detector;
state.method = cfarConfig.method;
state.frequencyBinSpacingHz = frequencyBinSpacingHz;
state.guardCellCountEachSide = guardCellCountEachSide;
state.trainingCellCountEachSide = trainingCellCountEachSide;
state.cutFrequencyMask = cutFrequencyMask;
state.cutFrequencyBinIndices = cutFrequencyBinIndices;
state.falseAlarmProbabilityPerCut = cfarConfig.falseAlarmProbabilityPerCut;
state.processedCutCount = uint64(0);
state.detectionCellCount = uint64(0);
end
