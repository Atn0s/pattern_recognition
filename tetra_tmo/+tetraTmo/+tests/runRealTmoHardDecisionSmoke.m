function result = runRealTmoHardDecisionSmoke()
%RUNREALTMOHARDDECISIONSMOKE 验证真实 TMO IQ 的硬判决、BSCH 和导出文件。

tetraTmoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
inputPath = fullfile(tetraTmoRoot, 'data', '12-04-29_423375kHz.wav');
if ~isfile(inputPath)
    result.passed = true;
    result.status = 'skipped';
    result.reason = 'local_real_tmo_iq_is_not_present';
    return;
end

channelizedSignal = tetraTmo.io.readStereoIqWav(inputPath, 423.375e6, 25e3);
receiverConfig = tetraTmo.defaultConfig();
hardDecision = tetraTmo.phy.recoverHardBits(channelizedSignal, receiverConfig);
recognition = tetraTmo.recognition.recognizeHardBits(hardDecision, receiverConfig);

assert(strcmp(hardDecision.status, 'verified'));
assert(strcmp(hardDecision.variant, 'STANDARD'));
assert(hardDecision.training.sync.exactMatchCount >= 400);
assert(hardDecision.training.normalExactMatchCount >= 1000);
assert(hardDecision.bitCount >= uint64(700000));
assert(strcmp(recognition.status, 'confirmed'));
assert(strcmp(recognition.standard, 'TETRA_TMO'));
assert(strcmp(recognition.validationType, 'BSCH_CRC16_CCITT'));
assert(recognition.validationPassed);
assert(recognition.verifiedSyncCount == 1);
assert(recognition.protocolParameters.colourCode == 14);
assert(recognition.protocolParameters.mcc == 250);
assert(recognition.protocolParameters.mnc == 78);
assert(recognition.protocolParameters.bschCrcResidual == hex2dec('1D0F'));
assert(recognition.protocolParameters.processedSyncCandidateCount == 1);

outputPath = fullfile(tetraTmoRoot, 'artifacts', '12-04-29_423375kHz.bits');
writeReport = tetraTmo.io.writeOsmoBits(outputPath, hardDecision);
fileId = fopen(outputPath, 'rb');
fileCleanup = onCleanup(@() fclose(fileId));
writtenBits = fread(fileId, inf, '*uint8');

assert(writeReport.byteCount == hardDecision.bitCount);
assert(all(writtenBits <= 1));
assert(isequal(writtenBits, uint8(hardDecision.bits)));

result.passed = true;
result.status = hardDecision.status;
result.variant = hardDecision.variant;
result.bitCount = hardDecision.bitCount;
result.syncExactMatchCount = hardDecision.training.sync.exactMatchCount;
result.normalExactMatchCount = hardDecision.training.normalExactMatchCount;
result.meanDecisionDistanceRad = hardDecision.meanDecisionDistanceRad;
result.outputPath = outputPath;
result.recognitionStatus = recognition.status;
result.colourCode = recognition.protocolParameters.colourCode;
result.mcc = recognition.protocolParameters.mcc;
result.mnc = recognition.protocolParameters.mnc;
clear fileCleanup;
end
