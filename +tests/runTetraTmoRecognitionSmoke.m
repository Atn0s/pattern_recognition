function result = runTetraTmoRecognitionSmoke()
%RUNTETRATMORECOGNITIONSMOKE 验证 TMO 单-SB确认和 hard-bit stream。

verifyDirectDibitMapping();

cfg = sigproc.defaultConfig();
frequencyOffsetHz = 730;
[channelizedSignal, expectedSyncBurstCount, expectedBsch] = ...
    synthesizeTmoDownlink(cfg.recognition.tetraTmo, frequencyOffsetHz);
[identification, hardDecision] = ...
    sigproc.recognition.identify(channelizedSignal, cfg.recognition);

assert(strcmp(identification.status, 'confirmed'));
assert(strcmp(identification.standard, 'TETRA_TMO'));
assert(strcmp(identification.syncType, 'TMO_SB_SYNC'));
assert(strcmp(identification.validationType, 'BSCH_CRC16_CCITT'));
assert(identification.validationPassed);
assert(strcmp(hardDecision.status, 'verified'));
assert(strcmp(hardDecision.variant, 'STANDARD'));
assert(hardDecision.frequencyOffsetHz == 0);
assert(hardDecision.training.sync.exactMatchCount >= expectedSyncBurstCount - 1);
assert(hardDecision.training.normalExactMatchCount > 0);
assert(islogical(hardDecision.bits));
assert(iscolumn(hardDecision.bits));
assert(identification.protocolParameters.colourCode == expectedBsch.colourCode);
assert(identification.protocolParameters.slotNumber == expectedBsch.slotNumber);
assert(identification.protocolParameters.frameNumber == expectedBsch.frameNumber);
assert(identification.protocolParameters.multiframeNumber == expectedBsch.multiframeNumber);
assert(identification.protocolParameters.mcc == expectedBsch.mcc);
assert(identification.protocolParameters.mnc == expectedBsch.mnc);
assert(identification.protocolParameters.bschCrcResidual == hex2dec('1D0F'));
assert(identification.protocolParameters.mandatoryBschMapping);
assert(~identification.protocolParameters.dmoConflictDetected);

decoderStream = sigproc.decoder.makeInputStream(channelizedSignal, identification, hardDecision);
assert(decoderStream.ready);
assert(strcmp(decoderStream.standard, 'TETRA_TMO'));
assert(strcmp(decoderStream.backendHint, 'tetra-kit'));
assert(strcmp(decoderStream.streamType, 'hard_decision_bits'));
assert(strcmp(decoderStream.bitFormat, 'logical_column_one_bit_per_element'));
assert(strcmp(decoderStream.externalBitFormat, 'uint8_one_bit_per_byte'));
assert(decoderStream.bitRateHz == 36e3);
assert(decoderStream.bitCount == hardDecision.bitCount);
assert(isequal(decoderStream.bits, hardDecision.bits));
assert(decoderStream.frequencyOffsetCorrectionHz == hardDecision.frequencyOffsetHz);
assert(isempty(decoderStream.samples));
assert(~decoderStream.directPcmCompatible);

outputPath = [tempname '.bits'];
outputCleanup = onCleanup(@() deleteIfPresent(outputPath));
writeReport = sigproc.decoder.tetraKit.writeInputFile(outputPath, decoderStream);
fileId = fopen(outputPath, 'rb');
fileCleanup = onCleanup(@() fclose(fileId));
writtenBits = fread(fileId, inf, '*uint8');
assert(writeReport.byteCount == decoderStream.bitCount);
assert(all(writtenBits <= 1));
assert(isequal(writtenBits, uint8(decoderStream.bits)));

% TMO stream 不能误入 DSD 适配器；真实 tetra-kit 进程由独立回归验证。
dsdConfig.outputRoot = tempname;
fmeConfig.executablePath = fullfile(tempdir, 'missing_dsd_fme');
[decoderResult, decoderReport] = sigproc.decoder.dsd.decode(decoderStream, dsdConfig, fmeConfig);
assert(strcmp(decoderResult.status, 'skipped'));
assert(strcmp(decoderResult.reason, 'stream_backend_is_not_dsd_fme'));
assert(decoderReport.startedCount == 0);
assert(isempty(decoderReport.runDirectory));
assert(~isfolder(dsdConfig.outputRoot));

result.passed = true;
result.standard = identification.standard;
result.bitCount = hardDecision.bitCount;
result.syncExactMatchCount = hardDecision.training.sync.exactMatchCount;
result.colourCode = identification.protocolParameters.colourCode;
result.mcc = identification.protocolParameters.mcc;
result.mnc = identification.protocolParameters.mnc;
result.outputFormat = writeReport.format;
clear fileCleanup outputCleanup;
end

function verifyDirectDibitMapping()
phaseOffsetRad = 0.19;
idealDifferentialPhaseRad = repmat([pi / 4; 3 * pi / 4; -pi / 4; -3 * pi / 4], 12, 1);
transitionAmplitude = ones(size(idealDifferentialPhaseRad));
[bits, estimatedPhaseOffsetRad] = sigproc.recognition.tetra_tmo.mapDifferentialPhaseToBits( ...
    idealDifferentialPhaseRad + phaseOffsetRad, transitionAmplitude, 'STANDARD');
expectedBits = repmat(logical([0; 0; 0; 1; 1; 0; 1; 1]), 12, 1);

assert(isequal(bits, expectedBits));
assert(abs(wrapToPi(estimatedPhaseOffsetRad - phaseOffsetRad)) < 1e-12);
end

function [signal, expectedSyncBurstCount, expectedBsch] = synthesizeTmoDownlink(receiverConfig, frequencyOffsetHz)
protocol = sigproc.recognition.tetra_tmo.protocol();
sequences = sigproc.recognition.tetra_tmo.trainingSequences();
rng(118);
slotCount = 48;
normalTrainingStartBitIndex = 245;

% 只给第17个slot放入一个合法BSCH，前面的同步训练候选保留随机
% BKN1，用于确认识别器不要求第二个CRC通过才能返回。
expectedBsch.systemCode = 0;
expectedBsch.colourCode = 14;
expectedBsch.slotNumber = 1;
expectedBsch.frameNumber = 18;
expectedBsch.multiframeNumber = 2;
expectedBsch.mcc = 250;
expectedBsch.mnc = 78;
validBschSlotIndex = 17;
validBschAirBits = encodeBsch(expectedBsch, protocol);

airBits = logical(randi([0 1], protocol.slotBitCount * slotCount, 1));
expectedSyncBurstCount = 0;
for slotIndex = 1:slotCount
    slotStartBit = (slotIndex - 1) * protocol.slotBitCount;
    if mod(slotIndex - 1, 4) == 0
        sequence = sequences.sync;
        sequenceStartBitIndex = protocol.syncTrainingStartBitIndex;
        expectedSyncBurstCount = expectedSyncBurstCount + 1;
        if slotIndex == validBschSlotIndex
            bschIndices = slotStartBit + protocol.bschStartBitIndex: ...
                slotStartBit + protocol.bschStartBitIndex + protocol.bschAirBitCount - 1;
            airBits(bschIndices) = validBschAirBits;
        end
    else
        normalSequences = {sequences.normal1, sequences.normal2, sequences.normal3};
        sequence = normalSequences{mod(slotIndex - 2, 3) + 1};
        sequenceStartBitIndex = normalTrainingStartBitIndex;
    end
    sequenceIndices = slotStartBit + sequenceStartBitIndex:slotStartBit + sequenceStartBitIndex + numel(sequence) - 1;
    airBits(sequenceIndices) = sequence;
end

% 前后随机symbol让Gardner环路和RRC在有效突发前进入稳定状态。
transmittedBits = [logical(randi([0 1], 400, 1)); airBits; logical(randi([0 1], 400, 1))];
bitPairs = reshape(transmittedBits, 2, []).';
dibitValues = 2 * double(bitPairs(:, 1)) + double(bitPairs(:, 2));
phaseIncrementRad = [pi / 4; 3 * pi / 4; -pi / 4; -3 * pi / 4];
transmittedSymbols = exp(1j * cumsum([0; phaseIncrementRad(dibitValues + 1)]));

samplesPerSymbol = protocol.frontendSamplesPerSymbol;
upsampledSymbols = complex(zeros(samplesPerSymbol * numel(transmittedSymbols), 1));
upsampledSymbols(1:samplesPerSymbol:end) = transmittedSymbols;
transmitFilter = rcosdesign(receiverConfig.rrcRollOff, receiverConfig.rrcSpanSymbols, samplesPerSymbol, 'sqrt');
iq72k = conv(upsampledSymbols, transmitFilter(:), 'full');

inputSampleRateHz = 96e3;
inputIq = resample(iq72k, 4, 3);
inputSampleIndex = (0:numel(inputIq) - 1).';
inputIq = inputIq .* exp(1j * 2 * pi * frequencyOffsetHz * inputSampleIndex / inputSampleRateHz);
inputIq = inputIq + 0.003 * (randn(size(inputIq)) + 1j * randn(size(inputIq)));
signal = makeChannelizedSignal(inputIq, inputSampleRateHz);
end

function airBits = encodeBsch(fields, protocol)
informationBits = false(60, 1);
informationBits(1:4) = integerToBits(fields.systemCode, 4);
informationBits(5:10) = integerToBits(fields.colourCode, 6);
informationBits(11:12) = integerToBits(fields.slotNumber - 1, 2);
informationBits(13:17) = integerToBits(fields.frameNumber, 5);
informationBits(18:23) = integerToBits(fields.multiframeNumber, 6);
informationBits(32:41) = integerToBits(fields.mcc, 10);
informationBits(42:55) = integerToBits(fields.mnc, 14);

type2Bits = [informationBits; blockCodeParity(informationBits); false(4, 1)];
motherBits = logical(convenc(type2Bits.', poly2trellis(5, [31 27 35 33])).');
puncturePattern = repmat(logical([1 1 0 0 1 0 0 0]).', 40, 1);
type3Bits = motherBits(puncturePattern);

type4Bits = false(protocol.bschAirBitCount, 1);
for bitIndex = 1:protocol.bschAirBitCount
    airBitIndex = 1 + mod(11 * bitIndex, protocol.bschAirBitCount);
    type4Bits(airBitIndex) = type3Bits(bitIndex);
end
airBits = xor(type4Bits, protocol.bschScramblingBits);
end

function parityBits = blockCodeParity(informationBits)
informationBitCount = numel(informationBits);
divisionBits = [logical(informationBits(:).'), false(1, 16)];
divisionBits(1:16) = ~divisionBits(1:16);
generatorBits = false(1, 17);
generatorBits([1 5 12 17]) = true;

for bitIndex = 1:informationBitCount
    if divisionBits(bitIndex)
        divisionBits(bitIndex:bitIndex + 16) = xor(divisionBits(bitIndex:bitIndex + 16), generatorBits);
    end
end
parityBits = ~divisionBits(informationBitCount + 1:informationBitCount + 16).';
end

function bits = integerToBits(value, width)
bits = bitget(uint32(value), width:-1:1).' ~= 0;
end

function signal = makeChannelizedSignal(iq, sampleRateHz)
signal.candidateRank = 1;
signal.candidatePowerAboveFloorDb = 30;
signal.candidatePeakPowerDb = -80;
signal.iq = complex(single(iq(:)));
signal.sampleRateHz = sampleRateHz;
signal.centerRfFrequencyHz = 423.375e6;
signal.channelBandwidthHz = 25e3;
signal.estimatedBandwidthHz = 21e3;
signal.sourceSampleStart = uint64(0);
signal.sourceSampleEnd = uint64(numel(iq));
signal.outputSampleCount = uint64(numel(iq));
signal.durationSec = numel(iq) / sampleRateHz;
signal.decimationFactor = 1;
end

function deleteIfPresent(path)
if isfile(path)
    delete(path);
end
end
