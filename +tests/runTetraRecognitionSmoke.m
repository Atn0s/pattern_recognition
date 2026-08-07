function result = runTetraRecognitionSmoke()
%RUNTETRARECOGNITIONSMOKE 验证TETRA DMO DSB、SCH/S和停止输出行为。

cfg = sigproc.defaultConfig();
expectedSlotNumber = 3;
expectedFrameNumber = 7;
channelizedSignal = synthesizeTetraDmoChannel(expectedSlotNumber, expectedFrameNumber);
[identification, tetraTmoHardDecision] = sigproc.recognition.identify(channelizedSignal, cfg.recognition);

assert(strcmp(identification.status, 'confirmed'));
assert(strcmp(identification.standard, 'TETRA_DMO'));
assert(strcmp(identification.syncType, 'DMO_DSB_SYNC'));
assert(strcmp(identification.validationType, 'SCH_S_RCPC_BLOCK_CODE_AND_DMAC_SYNC'));
assert(identification.protocolParameters.systemCode == 13);
assert(identification.protocolParameters.slotNumber == expectedSlotNumber);
assert(identification.protocolParameters.frameNumber == expectedFrameNumber);

% DMO的SCH/S与TMO BSCH使用相容信道编码；TMO探针必须通过同一
% 突发中的DMO固定字段识别这种结构性重叠，而不是形成ambiguous。
[tetraTmoResult, ~] = sigproc.recognition.tetra_tmo.recognize(channelizedSignal, ...
    identification.residualFrequencyOffsetHz, cfg.recognition.tetraTmo);
assert(~tetraTmoResult.validationPassed);
assert(strcmp(tetraTmoResult.reason, 'tetra_tmo_candidates_rejected_as_tetra_dmo_dsb'));

decoderStream = sigproc.decoder.makeInputStream(channelizedSignal, identification, tetraTmoHardDecision);
assert(~decoderStream.ready);
assert(~decoderStream.directPcmCompatible);
assert(isempty(decoderStream.samples));
assert(isempty(decoderStream.bits));
assert(strcmp(decoderStream.reason, 'tetra_dmo_has_no_dsd_decoder'));

dsdConfig = makeDsdConfig(tempname);
fmeConfig.executablePath = fullfile(tempdir, 'missing_dsd_fme');
[decoderResults, decoderReport] = sigproc.decoder.dsd.decode(decoderStream, dsdConfig, fmeConfig);
assert(strcmp(decoderResults.status, 'skipped'));
assert(strcmp(decoderResults.reason, 'tetra_dmo_has_no_dsd_decoder'));
assert(decoderReport.startedCount == 0);
assert(isempty(decoderReport.runDirectory));
assert(~isfolder(dsdConfig.outputRoot));

result.passed = true;
result.systemCode = identification.protocolParameters.systemCode;
result.slotNumber = identification.protocolParameters.slotNumber;
result.frameNumber = identification.protocolParameters.frameNumber;
result.decoderStreamReady = decoderStream.ready;
result.tetraTmoConflictReason = tetraTmoResult.reason;
end

function dsdConfig = makeDsdConfig(outputRoot)
dsdConfig.outputRoot = outputRoot;
end

function signal = synthesizeTetraDmoChannel(slotNumber, frameNumber)
protocol = sigproc.recognition.tetra_dmo.protocol();
rng(91);

slotBits = logical(randi([0 1], protocol.slotBitCount, 1));
slotBits(protocol.preambleStartBit:protocol.preambleStartBit + numel(protocol.preambleBits) - 1) = protocol.preambleBits;
slotBits(protocol.frequencyStartBit:protocol.frequencyStartBit + numel(protocol.frequencyBits) - 1) = protocol.frequencyBits;
slotBits(protocol.schSStartBit:protocol.schSEndBit) = encodeSchS(slotNumber, frameNumber);
slotBits(protocol.syncTrainingStartBit:protocol.syncTrainingStartBit + numel(protocol.syncTrainingBits) - 1) = protocol.syncTrainingBits;
slotBits(protocol.tailStartBit:protocol.tailStartBit + numel(protocol.tailBits) - 1) = protocol.tailBits;

% 前后各保留50个symbol，使接收匹配滤波器的瞬态不覆盖完整DSB。
transmittedBits = [logical(randi([0 1], 100, 1)); slotBits; logical(randi([0 1], 100, 1))];
bitPairs = reshape(transmittedBits, 2, []).';
dibitValues = 2 * double(bitPairs(:, 1)) + double(bitPairs(:, 2));
phaseIncrementRad = [pi / 4; 3 * pi / 4; -pi / 4; -3 * pi / 4];
transmittedSymbols = exp(1j * cumsum([0; phaseIncrementRad(dibitValues + 1)]));

samplesPerSymbol = 4;
upsampledSymbols = complex(zeros(samplesPerSymbol * numel(transmittedSymbols), 1));
upsampledSymbols(1:samplesPerSymbol:end) = transmittedSymbols;
transmitFilter = rcosdesign(0.35, 10, samplesPerSymbol, 'sqrt');
iq72k = conv(upsampledSymbols, transmitFilter(:), 'full');
iq96k = resample(iq72k, 4, 3);

sampleRateHz = 96e3;
frequencyOffsetHz = 510;
sampleIndex = (0:numel(iq96k) - 1).';
iq = iq96k .* exp(1j * 2 * pi * frequencyOffsetHz * sampleIndex / sampleRateHz);
iq = iq + 0.002 * (randn(size(iq)) + 1j * randn(size(iq)));
signal = makeChannelizedSignal(iq, sampleRateHz, 435e6, protocol.nominalChannelBandwidthHz);
end

function airBits = encodeSchS(slotNumber, frameNumber)
informationBits = false(60, 1);
informationBits(1:4) = integerToBits(13, 4);
informationBits(5:6) = integerToBits(0, 2);
informationBits(7:8) = integerToBits(0, 2);
informationBits(11:12) = integerToBits(0, 2);
informationBits(13:14) = integerToBits(slotNumber - 1, 2);
informationBits(15:19) = integerToBits(frameNumber, 5);
informationBits(20:21) = integerToBits(0, 2);

type2Bits = [informationBits; sigproc.recognition.tetra_dmo.blockCodeParity(informationBits); false(4, 1)];
motherBits = logical(convenc(type2Bits.', poly2trellis(5, [31 27 35 33])).');
puncturePattern = repmat(logical([1 1 0 0 1 0 0 0]).', 40, 1);
type3Bits = motherBits(puncturePattern);

airBits = false(120, 1);
for bitIndex = 1:120
    airBitIndex = 1 + mod(11 * bitIndex, 120);
    airBits(airBitIndex) = type3Bits(bitIndex);
end
airBits = xor(airBits, sigproc.recognition.tetra_dmo.scramblingSequence(120));
end

function bits = integerToBits(value, width)
bits = bitget(uint32(value), width:-1:1).' ~= 0;
end

function signal = makeChannelizedSignal(iq, sampleRateHz, centerRfFrequencyHz, estimatedBandwidthHz)
signal.candidateRank = 1;
signal.candidatePowerAboveFloorDb = 30;
signal.candidatePeakPowerDb = -100;
signal.iq = complex(single(iq(:)));
signal.sampleRateHz = sampleRateHz;
signal.centerRfFrequencyHz = centerRfFrequencyHz;
signal.channelBandwidthHz = 40e3;
signal.estimatedBandwidthHz = estimatedBandwidthHz;
signal.sourceSampleStart = uint64(0);
signal.sourceSampleEnd = uint64(numel(iq));
signal.outputSampleCount = uint64(numel(iq));
signal.durationSec = numel(iq) / sampleRateHz;
signal.decimationFactor = 1;
end
