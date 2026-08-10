function result = runTetraTmoRealIqSmoke()
%RUNTETRATMOREALIQSMOKE 验证公开真实 TMO IQ 的主线识别和 bitstream。

projectRoot = fileparts(fileparts(mfilename('fullpath')));
inputPath = fullfile(projectRoot, 'audio_signals', 'canonical', 'tetra-tmo', ...
    '12-04-29_423375kHz.wav');
if ~isfile(inputPath)
    result.passed = true;
    result.status = 'skipped';
    result.reason = 'archived_real_tmo_iq_is_not_present';
    return;
end

channelizedSignal = readStereoIqWav(inputPath, 423.375e6, 25e3);
cfg = sigproc.defaultConfig();
[identification, hardDecision] = ...
    sigproc.recognition.identify(channelizedSignal, cfg.recognition);
decoderStream = sigproc.decoder.makeInputStream(channelizedSignal, identification, hardDecision);

assert(strcmp(identification.status, 'confirmed'));
assert(strcmp(identification.standard, 'TETRA_TMO'));
assert(strcmp(identification.validationType, 'BSCH_CRC16_CCITT'));
assert(identification.validationPassed);
assert(identification.protocolParameters.colourCode == 14);
assert(identification.protocolParameters.mcc == 250);
assert(identification.protocolParameters.mnc == 78);
assert(identification.protocolParameters.bschCrcResidual == hex2dec('1D0F'));
assert(identification.protocolParameters.processedSyncCandidateCount == 1);
assert(~identification.protocolParameters.dmoConflictDetected);
assert(strcmp(hardDecision.status, 'verified'));
assert(strcmp(hardDecision.variant, 'STANDARD'));
assert(hardDecision.frequencyOffsetHz == 0);
assert(hardDecision.training.sync.exactMatchCount >= 400);
assert(hardDecision.training.normalExactMatchCount >= 1000);
assert(hardDecision.bitCount == uint64(773060));
assert(decoderStream.ready);
assert(strcmp(decoderStream.backendHint, 'tetra-kit'));
assert(decoderStream.bitCount == hardDecision.bitCount);
assert(decoderStream.frequencyOffsetCorrectionHz == hardDecision.frequencyOffsetHz);
assert(isempty(decoderStream.samples));

outputPath = [tempname '.bits'];
outputCleanup = onCleanup(@() deleteIfPresent(outputPath));
writeReport = sigproc.decoder.tetraKit.writeInputFile(outputPath, decoderStream);
fileId = fopen(outputPath, 'rb');
fileCleanup = onCleanup(@() fclose(fileId));
writtenBits = fread(fileId, inf, '*uint8');
assert(writeReport.byteCount == hardDecision.bitCount);
assert(isequal(writtenBits, uint8(hardDecision.bits)));

referenceBitstreamPath = fullfile(projectRoot, 'tetra_tmo', 'artifacts', '12-04-29_423375kHz.bits');
referenceBitstreamCompared = isfile(referenceBitstreamPath);
referenceBitstreamMatched = false;
if referenceBitstreamCompared
    referenceFileId = fopen(referenceBitstreamPath, 'rb');
    referenceFileCleanup = onCleanup(@() fclose(referenceFileId));
    referenceBits = fread(referenceFileId, inf, '*uint8');
    referenceBitstreamMatched = isequal(writtenBits, referenceBits);
    assert(referenceBitstreamMatched);
    clear referenceFileCleanup;
end

result.passed = true;
result.status = identification.status;
result.standard = identification.standard;
result.bitCount = hardDecision.bitCount;
result.syncExactMatchCount = hardDecision.training.sync.exactMatchCount;
result.normalExactMatchCount = hardDecision.training.normalExactMatchCount;
result.meanDecisionDistanceRad = hardDecision.meanDecisionDistanceRad;
result.colourCode = identification.protocolParameters.colourCode;
result.mcc = identification.protocolParameters.mcc;
result.mnc = identification.protocolParameters.mnc;
result.referenceBitstreamCompared = referenceBitstreamCompared;
result.referenceBitstreamMatched = referenceBitstreamMatched;
clear fileCleanup outputCleanup;
end

function channelizedSignal = readStereoIqWav(inputPath, centerRfFrequencyHz, channelBandwidthHz)
% WAV 第一通道是 I、第二通道是 Q；输出字段与 Direct DDC 保持一致。
[interleavedChannels, sampleRateHz] = audioread(inputPath, 'native');
assert(size(interleavedChannels, 2) == 2);

if isa(interleavedChannels, 'int16')
    normalizedChannels = single(interleavedChannels) / single(32768);
elseif isa(interleavedChannels, 'uint8')
    normalizedChannels = (single(interleavedChannels) - single(128)) / single(128);
elseif isa(interleavedChannels, 'int32')
    normalizedChannels = single(double(interleavedChannels) / 2147483648);
else
    normalizedChannels = single(interleavedChannels);
end

iq = complex(normalizedChannels(:, 1), normalizedChannels(:, 2));
sampleCount = uint64(size(normalizedChannels, 1));
channelizedSignal.candidateRank = 1;
channelizedSignal.candidatePowerAboveFloorDb = NaN;
channelizedSignal.candidatePeakPowerDb = NaN;
channelizedSignal.iq = complex(single(iq(:)));
channelizedSignal.sampleRateHz = double(sampleRateHz);
channelizedSignal.centerRfFrequencyHz = centerRfFrequencyHz;
channelizedSignal.channelBandwidthHz = channelBandwidthHz;
channelizedSignal.estimatedBandwidthHz = NaN;
channelizedSignal.sourceSampleStart = uint64(0);
channelizedSignal.sourceSampleEnd = sampleCount;
channelizedSignal.outputSampleCount = sampleCount;
channelizedSignal.durationSec = double(sampleCount) / double(sampleRateHz);
channelizedSignal.decimationFactor = 1;
end

function deleteIfPresent(path)
if isfile(path)
    delete(path);
end
end
