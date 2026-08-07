function [syncHits, searchReport] = findSyncHits(symbolView, receiverConfig)
%FINDSYNCHITS 搜索P25 Frame Sync并用紧随其后的NID确认候选。
%
% symbolView.softFrequencyDeviationHz每行是一个4.8 ksymbol/s软符号。
% 每次验证读取24个同步symbol和33个空口NID symbol，其中一个是
% Status Dibit；去除后得到64 bit NID。

protocol = sigproc.recognition.p25.protocol();
softSymbolsHz = symbolView.softFrequencyDeviationHz(:);
syncSymbolCount = 24;
headerSymbolCount = 57;

if numel(softSymbolsHz) < syncSymbolCount
    syncHits = repmat(emptySyncHit(), 0, 1);
    searchReport.softSymbolCount = numel(softSymbolsHz);
    searchReport.syncCandidateCount = 0;
    searchReport.verifiedSyncCount = 0;
    searchReport.maximumSyncCorrelation = 0;
    return;
end

centeredTemplateLevels = protocol.frameSyncLevels - mean(protocol.frameSyncLevels);
windowSumHz = conv(softSymbolsHz, ones(syncSymbolCount, 1), 'valid');
windowSquaredSumHz = conv(softSymbolsHz .^ 2, ones(syncSymbolCount, 1), 'valid');
windowEnergyHzSquared = max(windowSquaredSumHz - windowSumHz .^ 2 / syncSymbolCount, eps);
correlationNumerator = conv(softSymbolsHz, flipud(centeredTemplateLevels), 'valid');
normalizedCorrelation = correlationNumerator ./ sqrt(windowEnergyHzSquared * sum(centeredTemplateLevels .^ 2));
maximumSyncCorrelation = max(normalizedCorrelation);

if maximumSyncCorrelation < receiverConfig.softSyncCorrelationThreshold
    syncHits = repmat(emptySyncHit(), 0, 1);
else
    [candidateScores, candidateStarts] = findpeaks(normalizedCorrelation, 'MinPeakHeight', receiverConfig.softSyncCorrelationThreshold, 'MinPeakDistance', headerSymbolCount);
    syncHits = repmat(emptySyncHit(), numel(candidateStarts), 1);
    for candidateIndex = 1:numel(candidateStarts)
        syncHits(candidateIndex) = verifySyncCandidate(softSymbolsHz, symbolView.timingPhaseSec, ...
            candidateStarts(candidateIndex), candidateScores(candidateIndex), protocol, receiverConfig);
    end
end

searchReport.softSymbolCount = numel(softSymbolsHz);
searchReport.syncCandidateCount = numel(syncHits);
searchReport.verifiedSyncCount = nnz([syncHits.validationPassed]);
searchReport.maximumSyncCorrelation = maximumSyncCorrelation;
end

function hit = verifySyncCandidate(softSymbolsHz, timingPhaseSec, firstSymbolIndex, softCorrelation, protocol, receiverConfig)
measuredSyncHz = softSymbolsHz(firstSymbolIndex:firstSymbolIndex + 23);
fitMatrix = [ones(24, 1), protocol.frameSyncLevels];
fitParameters = fitMatrix \ measuredSyncHz;
localOffsetHz = fitParameters(1);
frequencyStepHz = fitParameters(2);
normalizedSyncLevels = (measuredSyncHz - localOffsetHz) / frequencyStepHz;
hardSyncBits = sigproc.recognition.slice4FskBits(normalizedSyncLevels);
syncBitErrors = nnz(hardSyncBits ~= protocol.frameSyncBits);

hit = emptySyncHit();
hit.firstSymbolIndex = firstSymbolIndex;
hit.syncTimeSec = timingPhaseSec + (firstSymbolIndex - 1) / protocol.symbolRateHz;
hit.softCorrelation = softCorrelation;
hit.syncBitErrors = syncBitErrors;
hit.localOffsetHz = localOffsetHz;
hit.estimatedFrequencyStepHz = frequencyStepHz;
hit.estimatedOuterDeviationHz = 3 * abs(frequencyStepHz);

if frequencyStepHz <= 0 || syncBitErrors > receiverConfig.maximumSyncBitErrors
    hit.reason = 'p25_hard_sync_verification_failed';
    return;
end

lastHeaderSymbolIndex = firstSymbolIndex + 56;
if lastHeaderSymbolIndex > numel(softSymbolsHz)
    hit.reason = 'p25_nid_incomplete_at_signal_end';
    return;
end

nidAirSymbolsHz = softSymbolsHz(firstSymbolIndex + 24:lastHeaderSymbolIndex);
normalizedNidAirLevels = (nidAirSymbolsHz - localOffsetHz) / frequencyStepHz;
nidAirBits = sigproc.recognition.slice4FskBits(normalizedNidAirLevels);
statusDibitBits = nidAirBits(23:24);
logicalNidBits = [nidAirBits(1:22); nidAirBits(25:66)];
nid = sigproc.recognition.p25.decodeNid(logicalNidBits, receiverConfig.maximumNidBitErrors);

hit.validationType = 'bch_63_16_23_nid_and_parity';
hit.validationPassed = nid.valid;
hit.validationErrorCount = nid.correctedBitCount;
hit.nac = nid.nac;
hit.duid = nid.duid;
hit.duidName = nid.duidName;
hit.trafficType = nid.trafficType;
hit.statusDibit = 2 * double(statusDibitBits(1)) + double(statusDibitBits(2));
hit.bchCorrectedBitCount = nid.bchCorrectedBitCount;
hit.parityBitErrorCount = nid.parityBitErrorCount;
if nid.valid
    hit.reason = 'p25_frame_sync_and_nid_verified';
else
    hit.reason = 'p25_nid_bch_parity_or_duid_validation_failed';
end
end

function hit = emptySyncHit()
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
hit.nac = NaN;
hit.duid = NaN;
hit.duidName = '';
hit.trafficType = '';
hit.statusDibit = NaN;
hit.bchCorrectedBitCount = NaN;
hit.parityBitErrorCount = NaN;
hit.reason = 'not_verified';
end
