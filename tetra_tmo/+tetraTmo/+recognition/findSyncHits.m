function [syncHits, searchReport] = findSyncHits(hardDecisionBits, receiverConfig)
%FINDSYNCHITS 搜索 TMO 同步训练序列，并在首个有效 BSCH CRC 后停止。
%
% hardDecisionBits 是 Bx1 logical 空口 bit。候选位置是 MATLAB 一基
% bit 索引；syncTimeSec 相对 hardDecisionBits(1)，单位 Sec。

protocol = tetraTmo.recognition.protocol();
hardDecisionBits = logical(hardDecisionBits(:));
if numel(hardDecisionBits) < numel(protocol.syncTrainingBits)
    syncHits = repmat(emptySyncHit(), 0, 1);
    searchReport = makeSearchReport(0, 0, 0, inf, numel(hardDecisionBits));
    return;
end

trainingErrorsByStart = hammingDistanceByStart(hardDecisionBits, protocol.syncTrainingBits);
candidateStarts = localMinimaAtThreshold(trainingErrorsByStart, receiverConfig.maximumTrainingBitErrors);
candidateCount = numel(candidateStarts);
processedCandidateLimit = min(candidateCount, receiverConfig.maximumBschCandidateCount);
hitCells = cell(0, 1);

for candidateIndex = 1:processedCandidateLimit
    trainingStartBitIndex = candidateStarts(candidateIndex);
    hit = verifyCandidate(hardDecisionBits, trainingStartBitIndex, ...
        trainingErrorsByStart(trainingStartBitIndex), protocol);
    hitCells{end + 1, 1} = hit; %#ok<AGROW>
    if hit.validationPassed
        break;
    end
end

if isempty(hitCells)
    syncHits = repmat(emptySyncHit(), 0, 1);
else
    syncHits = vertcat(hitCells{:});
end
searchReport = makeSearchReport(candidateCount, numel(syncHits), ...
    nnz([syncHits.validationPassed]), min(trainingErrorsByStart), numel(hardDecisionBits));
end

function hit = verifyCandidate(bits, trainingStartBitIndex, trainingBitErrors, protocol)
slotStartBitIndex = trainingStartBitIndex - protocol.syncTrainingStartBitIndex + 1;
slotEndBitIndex = slotStartBitIndex + protocol.slotBitCount - 1;

hit = emptySyncHit();
hit.slotStartBitIndex = slotStartBitIndex;
hit.trainingStartBitIndex = trainingStartBitIndex;
hit.syncTimeSec = max(0, (slotStartBitIndex - 1) / protocol.bitRateHz);
hit.syncBitErrors = trainingBitErrors;
hit.syncScore = 1 - trainingBitErrors / numel(protocol.syncTrainingBits);

if slotStartBitIndex < 1 || slotEndBitIndex > numel(bits)
    hit.reason = 'tetra_tmo_sync_burst_incomplete_at_signal_boundary';
    return;
end

slotBits = bits(slotStartBitIndex:slotEndBitIndex);
bschEndBitIndex = protocol.bschStartBitIndex + protocol.bschAirBitCount - 1;
bsch = tetraTmo.recognition.decodeBsch(slotBits(protocol.bschStartBitIndex:bschEndBitIndex));

hit.validationType = 'BSCH_CRC16_CCITT';
hit.validationPassed = bsch.valid;
hit.validationErrorCount = double(~bsch.crcValid);
hit.crcResidual = bsch.crcResidual;
hit.expectedCrcResidual = bsch.expectedCrcResidual;
hit.tailBitErrorCount = bsch.tailBitErrorCount;
hit.rcpcErrorCount = bsch.rcpcErrorCount;
hit.systemCode = bsch.systemCode;
hit.colourCode = bsch.colourCode;
hit.slotNumber = bsch.slotNumber;
hit.frameNumber = bsch.frameNumber;
hit.multiframeNumber = bsch.multiframeNumber;
hit.sharingMode = bsch.sharingMode;
hit.reservedFrames = bsch.reservedFrames;
hit.uPlaneDtx = bsch.uPlaneDtx;
hit.frame18Extension = bsch.frame18Extension;
hit.mcc = bsch.mcc;
hit.mnc = bsch.mnc;
hit.mandatoryBschMapping = bsch.mandatoryBschMapping;
if hit.validationPassed
    hit.reason = 'tetra_tmo_single_sb_bsch_crc_verified';
else
    hit.reason = 'tetra_tmo_bsch_crc_validation_failed';
end
end

function bitErrors = hammingDistanceByStart(bits, templateBits)
bitValues = double(bits(:));
templateValues = double(templateBits(:));
templateBitCount = numel(templateValues);
windowOneCount = conv(bitValues, ones(templateBitCount, 1), 'valid');
matchedOneCount = conv(bitValues, flipud(templateValues), 'valid');
bitErrors = round(windowOneCount + sum(templateValues) - 2 * matchedOneCount);
end

function candidateStarts = localMinimaAtThreshold(bitErrors, maximumBitErrors)
leftErrors = [inf; bitErrors(1:end - 1)];
rightErrors = [bitErrors(2:end); inf];
candidateStarts = find(bitErrors <= maximumBitErrors & bitErrors <= leftErrors & bitErrors <= rightErrors);
end

function report = makeSearchReport(candidateCount, processedCandidateCount, verifiedSyncCount, bestTrainingBitErrors, hardDecisionBitCount)
report.syncCandidateCount = candidateCount;
report.processedSyncCandidateCount = processedCandidateCount;
report.verifiedSyncCount = verifiedSyncCount;
report.bestTrainingBitErrors = bestTrainingBitErrors;
report.hardDecisionBitCount = hardDecisionBitCount;
end

function hit = emptySyncHit()
hit.slotStartBitIndex = NaN;
hit.trainingStartBitIndex = NaN;
hit.syncTimeSec = NaN;
hit.syncScore = NaN;
hit.syncBitErrors = NaN;
hit.validationType = '';
hit.validationPassed = false;
hit.validationErrorCount = inf;
hit.crcResidual = NaN;
hit.expectedCrcResidual = NaN;
hit.tailBitErrorCount = NaN;
hit.rcpcErrorCount = NaN;
hit.systemCode = NaN;
hit.colourCode = NaN;
hit.slotNumber = NaN;
hit.frameNumber = NaN;
hit.multiframeNumber = NaN;
hit.sharingMode = NaN;
hit.reservedFrames = NaN;
hit.uPlaneDtx = false;
hit.frame18Extension = false;
hit.mcc = NaN;
hit.mnc = NaN;
hit.mandatoryBschMapping = false;
hit.reason = 'not_verified';
end
