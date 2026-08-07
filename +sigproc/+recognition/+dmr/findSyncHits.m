function [syncHits, searchReport] = findSyncHits(symbolView, receiverConfig)
%FINDSYNCHITS 搜索全部有效DMR同步并执行对应的最短协议验证。
%
% symbolView.softFrequencyDeviationHz每行是一个4.8 ksymbol/s软符号。
% 软相关只产生候选；Voice必须通过48 bit硬同步，Data还必须通过
% Golay(20,8) Slot Type，Reverse Channel第一版只记录而不确认。

protocol = sigproc.recognition.dmr.protocol();
softSymbolsHz = symbolView.softFrequencyDeviationHz(:);
syncSymbolCount = 24;
maximumCorrelationBySync = zeros(numel(protocol.syncDefinitions), 1);

if numel(softSymbolsHz) < syncSymbolCount
    syncHits = repmat(emptySyncHit(), 0, 1);
    searchReport.softSymbolCount = numel(softSymbolsHz);
    searchReport.syncCandidateCount = 0;
    searchReport.verifiedSyncCount = 0;
    searchReport.maximumCorrelationBySync = maximumCorrelationBySync;
    return;
end

% 每个同步窗口单独去均值和归一化，因此剩余载频偏移与实际频偏幅度
% 不会改变候选门限；这些物理量在候选位置由已知同步电平重新拟合。
windowSumHz = conv(softSymbolsHz, ones(syncSymbolCount, 1), 'valid');
windowSquaredSumHz = conv(softSymbolsHz .^ 2, ones(syncSymbolCount, 1), 'valid');
windowEnergyHzSquared = max(windowSquaredSumHz - windowSumHz .^ 2 / syncSymbolCount, eps);

hitCells = cell(0, 1);
for syncIndex = 1:numel(protocol.syncDefinitions)
    definition = protocol.syncDefinitions(syncIndex);
    centeredTemplateLevels = definition.levels - mean(definition.levels);
    templateEnergy = sum(centeredTemplateLevels .^ 2);
    correlationNumerator = conv(softSymbolsHz, flipud(centeredTemplateLevels), 'valid');
    normalizedCorrelation = correlationNumerator ./ sqrt(windowEnergyHzSquared * templateEnergy);
    maximumCorrelationBySync(syncIndex) = max(normalizedCorrelation);

    if maximumCorrelationBySync(syncIndex) < receiverConfig.softSyncCorrelationThreshold
        continue;
    end

    [candidateScores, candidateStarts] = findpeaks(normalizedCorrelation, 'MinPeakHeight', receiverConfig.softSyncCorrelationThreshold, 'MinPeakDistance', syncSymbolCount);
    for candidateIndex = 1:numel(candidateStarts)
        hit = verifySyncCandidate(softSymbolsHz, symbolView.timingPhaseSec, candidateStarts(candidateIndex), ...
            candidateScores(candidateIndex), definition, receiverConfig.maximumSyncBitErrors, ...
            receiverConfig.maximumSlotTypeBitErrors);
        hitCells{end + 1, 1} = hit; %#ok<AGROW>
    end
end

if isempty(hitCells)
    syncHits = repmat(emptySyncHit(), 0, 1);
else
    syncHits = vertcat(hitCells{:});
    sortKeys = [[syncHits.firstSymbolIndex].', -[syncHits.softCorrelation].'];
    [~, timeOrder] = sortrows(sortKeys, [1, 2]);
    syncHits = syncHits(timeOrder);
end

searchReport.softSymbolCount = numel(softSymbolsHz);
searchReport.syncCandidateCount = numel(syncHits);
searchReport.verifiedSyncCount = nnz([syncHits.validationPassed]);
searchReport.maximumCorrelationBySync = maximumCorrelationBySync;
end

function hit = verifySyncCandidate(softSymbolsHz, timingPhaseSec, firstSymbolIndex, softCorrelation, definition, ...
    maximumSyncBitErrors, maximumSlotTypeBitErrors)
measuredSyncHz = softSymbolsHz(firstSymbolIndex:firstSymbolIndex + 23);
fitMatrix = [ones(24, 1), definition.levels];
fitParameters = fitMatrix \ measuredSyncHz;
localOffsetHz = fitParameters(1);
frequencyStepHz = fitParameters(2);
normalizedSyncLevels = (measuredSyncHz - localOffsetHz) / frequencyStepHz;
hardSyncBits = sigproc.recognition.slice4FskBits(normalizedSyncLevels);
syncBitErrors = nnz(hardSyncBits ~= definition.bits);

hit = emptySyncHit();
hit.syncType = definition.name;
hit.trafficType = definition.trafficType;
hit.sourceType = definition.sourceType;
hit.directTimeslot = definition.directTimeslot;
hit.firstSymbolIndex = firstSymbolIndex;
hit.syncTimeSec = timingPhaseSec + (firstSymbolIndex - 1) / 4800;
hit.softCorrelation = softCorrelation;
hit.syncBitErrors = syncBitErrors;
hit.localOffsetHz = localOffsetHz;
hit.estimatedFrequencyStepHz = frequencyStepHz;
hit.estimatedOuterDeviationHz = 3 * abs(frequencyStepHz);

if frequencyStepHz <= 0 || syncBitErrors > maximumSyncBitErrors
    hit.reason = 'hard_sync_verification_failed';
    return;
end
if ~definition.canConfirm
    hit.reason = 'reverse_channel_quick_decode_not_implemented';
    return;
end
if strcmp(definition.trafficType, 'VOICE')
    hit.validationType = 'strict_48_bit_voice_sync';
    hit.validationPassed = true;
    hit.validationErrorCount = syncBitErrors;
    hit.reason = 'dmr_voice_sync_verified';
    return;
end

slotType = verifyDataSlotType(softSymbolsHz, firstSymbolIndex, localOffsetHz, frequencyStepHz);
hit.validationType = 'golay_20_8_slot_type';
hit.validationPassed = slotType.valid && slotType.correctedBitCount <= maximumSlotTypeBitErrors;
hit.validationErrorCount = slotType.correctedBitCount;
hit.colourCode = slotType.colourCode;
hit.dataType = slotType.dataType;
hit.dataTypeName = slotType.dataTypeName;
if hit.validationPassed
    hit.reason = 'dmr_data_sync_and_slot_type_verified';
elseif slotType.valid
    hit.reason = 'slot_type_correction_limit_exceeded';
else
    hit.reason = 'slot_type_golay_or_data_type_validation_failed';
end
end

function slotType = verifyDataSlotType(softSymbolsHz, firstSyncSymbolIndex, localOffsetHz, frequencyStepHz)
leftSlotTypeIndices = firstSyncSymbolIndex - 5:firstSyncSymbolIndex - 1;
rightSlotTypeIndices = firstSyncSymbolIndex + 24:firstSyncSymbolIndex + 28;
if leftSlotTypeIndices(1) < 1 || rightSlotTypeIndices(end) > numel(softSymbolsHz)
    slotType.valid = false;
    slotType.correctedBitCount = inf;
    slotType.colourCode = NaN;
    slotType.dataType = NaN;
    slotType.dataTypeName = '';
    return;
end

slotTypeSymbolsHz = softSymbolsHz([leftSlotTypeIndices, rightSlotTypeIndices]);
normalizedSlotTypeLevels = (slotTypeSymbolsHz - localOffsetHz) / frequencyStepHz;
receivedSlotTypeBits = sigproc.recognition.slice4FskBits(normalizedSlotTypeLevels);
slotType = sigproc.recognition.dmr.decodeSlotType(receivedSlotTypeBits);
end

function hit = emptySyncHit()
hit.syncType = '';
hit.trafficType = '';
hit.sourceType = '';
hit.directTimeslot = 0;
hit.firstSymbolIndex = 0;
hit.syncTimeSec = NaN;
hit.softCorrelation = NaN;
hit.syncBitErrors = NaN;
hit.localOffsetHz = NaN;
hit.estimatedFrequencyStepHz = NaN;
hit.estimatedOuterDeviationHz = NaN;
hit.validationType = '';
hit.validationPassed = false;
hit.validationErrorCount = NaN;
hit.colourCode = NaN;
hit.dataType = NaN;
hit.dataTypeName = '';
hit.reason = 'not_verified';
end
