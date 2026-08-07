function [syncHits, searchReport] = findSyncHits(symbolView, receiverConfig)
%FINDSYNCHITS 搜索NXDN FSW并用LICH和首个受保护功能信道确认候选。

protocol = sigproc.recognition.nxdn.protocol();
softSymbolsHz = symbolView.softFrequencyDeviationHz(:);
syncSymbolCount = numel(protocol.frameSyncLevels);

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
signedCorrelation = correlationNumerator ./ sqrt(windowEnergyHzSquared * sum(centeredTemplateLevels .^ 2));
absoluteCorrelation = abs(signedCorrelation);
maximumSyncCorrelation = max(absoluteCorrelation);

if maximumSyncCorrelation < receiverConfig.softSyncCorrelationThreshold
    syncHits = repmat(emptySyncHit(), 0, 1);
else
    [candidateScores, candidateStarts] = findpeaks(absoluteCorrelation, 'MinPeakHeight', receiverConfig.softSyncCorrelationThreshold, 'MinPeakDistance', syncSymbolCount);
    if absoluteCorrelation(1) >= receiverConfig.softSyncCorrelationThreshold && (numel(absoluteCorrelation) == 1 || absoluteCorrelation(1) >= absoluteCorrelation(2))
        candidateStarts = [1; candidateStarts];
        candidateScores = [absoluteCorrelation(1); candidateScores];
    end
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
measuredSyncHz = softSymbolsHz(firstSymbolIndex:firstSymbolIndex + 9);
fitMatrix = [ones(10, 1), protocol.frameSyncLevels];
fitParameters = fitMatrix \ measuredSyncHz;
localOffsetHz = fitParameters(1);
signedFrequencyStepHz = fitParameters(2);
normalizedSyncLevels = (measuredSyncHz - localOffsetHz) / signedFrequencyStepHz;
hardSyncBits = sigproc.recognition.slice4FskBits(normalizedSyncLevels);
syncBitErrors = nnz(hardSyncBits ~= protocol.frameSyncBits);

hit = emptySyncHit();
hit.firstSymbolIndex = firstSymbolIndex;
hit.syncTimeSec = timingPhaseSec + (firstSymbolIndex - 1) / protocol.symbolRateHz;
hit.softCorrelation = softCorrelation;
hit.syncBitErrors = syncBitErrors;
hit.localOffsetHz = localOffsetHz;
hit.signedFrequencyStepHz = signedFrequencyStepHz;
hit.estimatedOuterDeviationHz = 3 * abs(signedFrequencyStepHz);

if abs(signedFrequencyStepHz) < eps || syncBitErrors > receiverConfig.maximumSyncBitErrors
    hit.reason = 'nxdn_hard_frame_sync_verification_failed';
    return;
end

lastFrameSymbolIndex = firstSymbolIndex + protocol.frameSymbolCount - 1;
if lastFrameSymbolIndex > numel(softSymbolsHz)
    hit.reason = 'nxdn_frame_incomplete_at_signal_end';
    return;
end

postSymbolsHz = softSymbolsHz(firstSymbolIndex + 10:lastFrameSymbolIndex);
normalizedPostLevels = (postSymbolsHz - localOffsetHz) / signedFrequencyStepHz;
receivedPostBits = sigproc.recognition.slice4FskBits(normalizedPostLevels);
receivedPostDibits = uint8(2 * receivedPostBits(1:2:end) + receivedPostBits(2:2:end));
descrambledDibits = sigproc.recognition.nxdn.descrambleDibits(receivedPostDibits);

lich = sigproc.recognition.nxdn.decodeLich(descrambledDibits(1:8));
hit.lichValue = lich.value;
hit.lichLowBitErrorCount = lich.fixedLowBitErrorCount;
if ~lich.valid
    hit.reason = 'nxdn_lich_parity_or_fixed_bits_failed';
    return;
end

frameInfo = sigproc.recognition.nxdn.frameInfoFromLich(lich.value);
hit.rfChannelType = frameInfo.rfChannelType;
hit.functionalChannel = frameInfo.functionalChannel;
hit.direction = frameInfo.direction;
hit.trafficType = frameInfo.trafficType;
if ~frameInfo.supported
    hit.reason = 'nxdn_lich_describes_reserved_channel';
    return;
end

frameBits = false(2 * numel(descrambledDibits), 1);
frameBits(1:2:end) = bitget(descrambledDibits, 2) ~= 0;
frameBits(2:2:end) = bitget(descrambledDibits, 1) ~= 0;
protectedBlock = sigproc.recognition.nxdn.decodeProtectedBlock(frameBits, frameInfo);

hit.validationType = protectedBlock.channel;
hit.validationPassed = protectedBlock.valid;
hit.validationErrorCount = protectedBlock.errorCount;
hit.ran = protectedBlock.ran;
hit.structure = protectedBlock.structure;
hit.reason = protectedBlock.reason;
end

function hit = emptySyncHit()
hit.firstSymbolIndex = 0;
hit.syncTimeSec = NaN;
hit.softCorrelation = NaN;
hit.syncBitErrors = NaN;
hit.localOffsetHz = NaN;
hit.signedFrequencyStepHz = NaN;
hit.estimatedOuterDeviationHz = NaN;
hit.lichValue = NaN;
hit.lichLowBitErrorCount = NaN;
hit.rfChannelType = '';
hit.functionalChannel = '';
hit.direction = '';
hit.trafficType = '';
hit.validationType = '';
hit.validationPassed = false;
hit.validationErrorCount = NaN;
hit.ran = NaN;
hit.structure = NaN;
hit.reason = 'not_verified';
end
