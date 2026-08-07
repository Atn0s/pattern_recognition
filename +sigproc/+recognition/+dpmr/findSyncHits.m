function [syncHits, searchReport] = findSyncHits(symbolView, receiverConfig)
%FINDSYNCHITS 搜索四种dPMR Frame Sync并验证其后的最短保护块。
%
% symbolView.softFrequencyDeviationHz每行是一个2.4 ksymbol/s软符号。
% 同步相关的正负号只表示鉴频极性，因此用相关幅度同时搜索两种极性；
% FS1/FS4需CRC8，FS2需CRC7，FS3需重复END块的CRC7通过后才确认制式。

protocol = sigproc.recognition.dpmr.protocol();
softSymbolsHz = symbolView.softFrequencyDeviationHz(:);
maximumCorrelationBySync = zeros(numel(protocol.syncDefinitions), 1);
hitCells = cell(0, 1);

for syncIndex = 1:numel(protocol.syncDefinitions)
    definition = protocol.syncDefinitions(syncIndex);
    syncSymbolCount = numel(definition.levels);
    if numel(softSymbolsHz) < syncSymbolCount
        continue;
    end

    centeredTemplateLevels = definition.levels - mean(definition.levels);
    windowSumHz = conv(softSymbolsHz, ones(syncSymbolCount, 1), 'valid');
    windowSquaredSumHz = conv(softSymbolsHz .^ 2, ones(syncSymbolCount, 1), 'valid');
    windowEnergyHzSquared = max(windowSquaredSumHz - windowSumHz .^ 2 / syncSymbolCount, eps);
    correlationNumerator = conv(softSymbolsHz, flipud(centeredTemplateLevels), 'valid');
    normalizedCorrelation = correlationNumerator ./ sqrt(windowEnergyHzSquared * sum(centeredTemplateLevels .^ 2));
    correlationMagnitude = abs(normalizedCorrelation);
    maximumCorrelationBySync(syncIndex) = max(correlationMagnitude);

    if maximumCorrelationBySync(syncIndex) < receiverConfig.softSyncCorrelationThreshold
        continue;
    end

    [candidateScores, candidateStarts] = findpeaks(correlationMagnitude, 'MinPeakHeight', receiverConfig.softSyncCorrelationThreshold, 'MinPeakDistance', syncSymbolCount);
    for candidateIndex = 1:numel(candidateStarts)
        hit = verifySyncCandidate(softSymbolsHz, candidateStarts(candidateIndex), candidateScores(candidateIndex), definition, protocol, receiverConfig);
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

function hit = verifySyncCandidate(softSymbolsHz, firstSymbolIndex, softCorrelation, definition, protocol, receiverConfig)
syncSymbolCount = numel(definition.levels);
measuredSyncHz = softSymbolsHz(firstSymbolIndex:firstSymbolIndex + syncSymbolCount - 1);
fitMatrix = [ones(syncSymbolCount, 1), definition.levels];
fitParameters = fitMatrix \ measuredSyncHz;
localOffsetHz = fitParameters(1);
signedFrequencyStepHz = fitParameters(2);
normalizedSyncLevels = (measuredSyncHz - localOffsetHz) / signedFrequencyStepHz;
hardSyncBits = sigproc.recognition.slice4FskBits(normalizedSyncLevels);
syncBitErrors = nnz(hardSyncBits ~= definition.bits);

hit = emptySyncHit();
hit.syncType = definition.name;
hit.trafficType = definition.trafficType;
hit.firstSymbolIndex = firstSymbolIndex;
hit.syncTimeSec = (firstSymbolIndex - 1) / protocol.symbolRateHz;
hit.softCorrelation = softCorrelation;
hit.syncBitErrors = syncBitErrors;
hit.localOffsetHz = localOffsetHz;
hit.polarityInverted = signedFrequencyStepHz < 0;
hit.estimatedFrequencyStepHz = abs(signedFrequencyStepHz);
hit.estimatedOuterDeviationHz = 3 * hit.estimatedFrequencyStepHz;
hit.validationType = definition.validationType;

if syncBitErrors > receiverConfig.maximumSyncBitErrors
    hit.reason = 'dpmr_hard_sync_verification_failed';
    return;
end

firstValidationSymbol = firstSymbolIndex + syncSymbolCount;
lastValidationSymbol = firstValidationSymbol + definition.validationSymbolCount - 1;
if lastValidationSymbol > numel(softSymbolsHz)
    hit.reason = 'dpmr_protected_block_incomplete_at_signal_end';
    return;
end

validationSymbolsHz = softSymbolsHz(firstValidationSymbol:lastValidationSymbol);
normalizedValidationLevels = (validationSymbolsHz - localOffsetHz) / signedFrequencyStepHz;
validationBits = sigproc.recognition.slice4FskBits(normalizedValidationLevels);
validation = decodeValidationBlock(validationBits, definition.name);

hit.validationPassed = validation.valid && validation.correctedBitCount <= receiverConfig.maximumCorrectedHammingBits;
hit.validationErrorCount = validation.correctedBitCount;
hit.frameNumber = validation.frameNumber;
hit.communicationMode = validation.communicationMode;
hit.communicationFormat = validation.communicationFormat;
hit.messageType = validation.messageType;
hit.endType = validation.endType;
if hit.validationPassed
    hit.reason = 'dpmr_sync_and_protected_block_verified';
else
    hit.reason = 'dpmr_hamming_or_crc_validation_failed';
end
end

function validation = decodeValidationBlock(validationBits, syncType)
validation.valid = false;
validation.correctedBitCount = inf;
validation.frameNumber = NaN;
validation.communicationMode = NaN;
validation.communicationFormat = NaN;
validation.messageType = NaN;
validation.endType = NaN;

if strcmp(syncType, 'FS2')
    cch = sigproc.recognition.dpmr.decodeCch(validationBits);
    validation.valid = cch.valid;
    validation.correctedBitCount = cch.correctedBitCount;
    validation.frameNumber = cch.frameNumber;
    validation.communicationMode = cch.communicationMode;
    validation.communicationFormat = cch.communicationFormat;
elseif strcmp(syncType, 'FS3')
    ending = sigproc.recognition.dpmr.decodeEndBlock(validationBits);
    validation.valid = ending.valid;
    validation.correctedBitCount = ending.correctedBitCount;
    validation.endType = ending.endType;
else
    message = sigproc.recognition.dpmr.decodeMessageBlock(validationBits);
    validation.valid = message.valid;
    validation.correctedBitCount = message.correctedBitCount;
    validation.messageType = message.messageType;
end
end

function hit = emptySyncHit()
hit.syncType = '';
hit.trafficType = '';
hit.firstSymbolIndex = 0;
hit.syncTimeSec = NaN;
hit.softCorrelation = NaN;
hit.syncBitErrors = NaN;
hit.localOffsetHz = NaN;
hit.polarityInverted = false;
hit.estimatedFrequencyStepHz = NaN;
hit.estimatedOuterDeviationHz = NaN;
hit.validationType = '';
hit.validationPassed = false;
hit.validationErrorCount = NaN;
hit.frameNumber = NaN;
hit.communicationMode = NaN;
hit.communicationFormat = NaN;
hit.messageType = NaN;
hit.endType = NaN;
hit.reason = 'not_verified';
end
