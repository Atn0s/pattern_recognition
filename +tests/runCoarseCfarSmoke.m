function result = runCoarseCfarSmoke()
%RUNCOARSECFARSMOKE 验证官方 CFAR 适配、频率保护区和批次一致性。

stftState.sampleRateHz = 1e6;
stftState.nfft = 256;
frequencyBinSpacingHz = stftState.sampleRateHz / stftState.nfft;

searchFrequencyMask = true(stftState.nfft, 1);
searchFrequencyMask(124:133) = false;

cfarConfig.method = 'CA';
cfarConfig.guardBandHalfWidthHz = 2 * frequencyBinSpacingHz;
cfarConfig.trainingBandWidthEachSideHz = 8 * frequencyBinSpacingHz;
cfarConfig.falseAlarmProbabilityPerCut = 1e-4;

frameCount = 5;
spectrumFrames.powerLinear = 1e-9 * ones(stftState.nfft, frameCount, 'single');
signalFrequencyBinIndices = 190:192;
spectrumFrames.powerLinear(signalFrequencyBinIndices, :) = 1e-5;

singleCallState = wbsr.detection.coarseCfarInit(stftState, searchFrequencyMask, cfarConfig);
[singleCallState, singleCallOutput] = wbsr.detection.coarseCfarFeed(singleCallState, spectrumFrames);

% 薄适配层的 CUT 结果和门限必须与直接调用官方对象逐元素一致。
referenceDetector = phased.CFARDetector( ...
    'Method', cfarConfig.method, ...
    'NumGuardCells', 4, ...
    'NumTrainingCells', 16, ...
    'ThresholdFactor', 'Auto', ...
    'ProbabilityFalseAlarm', cfarConfig.falseAlarmProbabilityPerCut, ...
    'OutputFormat', 'CUT result', ...
    'ThresholdOutputPort', true);
[referenceDetectionAtCuts, referenceThresholdAtCutsLinear] = referenceDetector( ...
    spectrumFrames.powerLinear, singleCallState.cutFrequencyBinIndices);

assert(isequal(singleCallOutput.detectionMask(singleCallState.cutFrequencyBinIndices, :), referenceDetectionAtCuts));
assert(isequal(singleCallOutput.thresholdPowerLinear(singleCallState.cutFrequencyBinIndices, :), ...
    referenceThresholdAtCutsLinear));
assert(all(~singleCallOutput.detectionMask(~singleCallState.cutFrequencyMask, :), 'all'));
assert(all(isnan(singleCallOutput.thresholdPowerLinear(~singleCallState.cutFrequencyMask, :)), 'all'));
assert(all(singleCallOutput.detectionMask(signalFrequencyBinIndices, :), 'all'));
assert(all(singleCallOutput.powerAboveThresholdDb(signalFrequencyBinIndices, :) > 0, 'all'));
assert(isequal(singleCallOutput.detectionMask(singleCallState.cutFrequencyBinIndices, :), ...
    singleCallOutput.powerAboveThresholdDb(singleCallState.cutFrequencyBinIndices, :) > 0));

% 同一批 Frame 拆成两次 feed，不应改变任何 CUT 的判断或门限。
splitCallState = wbsr.detection.coarseCfarInit(stftState, searchFrequencyMask, cfarConfig);
firstFrameGroup.powerLinear = spectrumFrames.powerLinear(:, 1:2);
secondFrameGroup.powerLinear = spectrumFrames.powerLinear(:, 3:end);
[splitCallState, firstGroupOutput] = wbsr.detection.coarseCfarFeed(splitCallState, firstFrameGroup);
[splitCallState, secondGroupOutput] = wbsr.detection.coarseCfarFeed(splitCallState, secondFrameGroup);

splitDetectionMask = [firstGroupOutput.detectionMask, secondGroupOutput.detectionMask];
splitThresholdPowerLinear = [firstGroupOutput.thresholdPowerLinear, secondGroupOutput.thresholdPowerLinear];
splitPowerAboveThresholdDb = [firstGroupOutput.powerAboveThresholdDb, secondGroupOutput.powerAboveThresholdDb];

assert(isequal(singleCallOutput.detectionMask, splitDetectionMask));
assert(isequaln(singleCallOutput.thresholdPowerLinear, splitThresholdPowerLinear));
assert(isequaln(singleCallOutput.powerAboveThresholdDb, splitPowerAboveThresholdDb));
assert(singleCallState.processedCutCount == splitCallState.processedCutCount);
assert(singleCallState.detectionCellCount == splitCallState.detectionCellCount);

result = struct( ...
    'passed', true, ...
    'guardCellCountEachSide', singleCallState.guardCellCountEachSide, ...
    'trainingCellCountEachSide', singleCallState.trainingCellCountEachSide, ...
    'cutFrequencyBinCount', numel(singleCallState.cutFrequencyBinIndices), ...
    'detectionCellCount', singleCallState.detectionCellCount);
end
