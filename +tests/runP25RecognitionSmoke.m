function result = runP25RecognitionSmoke()
%RUNP25RECOGNITIONSMOKE 验证P25 Frame Sync、NID和DSD输入边界。
%
% 合成信号使用96 kS/s连续相位C4FM，并在NID空口序列中插入一个
% Status Dibit。识别必须恢复NAC、合法DUID并通过BCH与附加parity。

cfg = sigproc.defaultConfig();
expectedNac = hex2dec('293');
expectedDuid = 5;
channelizedSignal = synthesizeP25Channel(expectedNac, expectedDuid);
identification = sigproc.recognition.identify(channelizedSignal, cfg.recognition);

assert(strcmp(identification.status, 'confirmed'));
assert(strcmp(identification.standard, 'P25_PHASE1'));
assert(strcmp(identification.trafficType, 'VOICE'));
assert(strcmp(identification.syncType, 'FRAME_SYNC'));
assert(strcmp(identification.validationType, 'bch_63_16_23_nid_and_parity'));
assert(identification.protocolParameters.nac == expectedNac);
assert(identification.protocolParameters.duid == expectedDuid);
assert(strcmp(identification.protocolParameters.duidName, 'LDU1'));
assert(identification.validationErrorCount == 0);
assert(strcmp(identification.protocolParameters.timingRecoveryMethod, 'fixed_integer_phase_bank'));
assert(identification.protocolParameters.timingPhaseCount == 10);

dsdStream = sigproc.decoder.dsd.makeInputStream(channelizedSignal, identification);
assert(dsdStream.ready);
assert(dsdStream.directPcmCompatible);
assert(dsdStream.sampleRateHz == 48e3);
assert(isa(dsdStream.samples, 'int16'));

% 该已知向量同时固定NAC/DUID的bit顺序、系统码parity位置和附加位。
knownNidBits = makeNidBits(hex2dec('293'), 7);
knownNidText = char(double(knownNidBits.') + '0');
assert(strcmp(knownNidText, '0010100100110111111110001000010100010100101010111010111011001100'));

fiveErrorNidBits = knownNidBits;
fiveErrorNidBits([2, 11, 27, 44, 63]) = ~fiveErrorNidBits([2, 11, 27, 44, 63]);
correctedNid = sigproc.recognition.p25.decodeNid(fiveErrorNidBits, cfg.recognition.p25.maximumNidBitErrors);
assert(correctedNid.valid);
assert(correctedNid.correctedBitCount == 5);
assert(correctedNid.nac == hex2dec('293'));
assert(correctedNid.duid == 7);

sixErrorNidBits = fiveErrorNidBits;
sixErrorNidBits(64) = ~sixErrorNidBits(64);
rejectedNid = sigproc.recognition.p25.decodeNid(sixErrorNidBits, cfg.recognition.p25.maximumNidBitErrors);
assert(~rejectedNid.valid);
assert(rejectedNid.correctedBitCount == 6);

reservedDuidNid = sigproc.recognition.p25.decodeNid(makeNidBits(hex2dec('293'), 2), cfg.recognition.p25.maximumNidBitErrors);
assert(~reservedDuidNid.valid);
assert(strcmp(reservedDuidNid.duidName, 'RESERVED'));

result.passed = true;
result.nac = identification.protocolParameters.nac;
result.duidName = identification.protocolParameters.duidName;
result.syncBitErrors = identification.syncBitErrors;
result.nidCorrectedBitCount = identification.validationErrorCount;
result.dsdSampleRateHz = dsdStream.sampleRateHz;
end

function signal = synthesizeP25Channel(nac, duid)
protocol = sigproc.recognition.p25.protocol();
sampleRateHz = 96e3;
samplesPerSymbol = sampleRateHz / protocol.symbolRateHz;
symbolCount = 1440;
frameFirstSymbolIndex = 500;
rng(57);

allowedLevels = [-3; -1; 1; 3];
levels = allowedLevels(randi(4, symbolCount, 1));
levels(frameFirstSymbolIndex:frameFirstSymbolIndex + 23) = protocol.frameSyncLevels;

nidBits = makeNidBits(nac, duid);
statusDibitBits = [false; true];
nidAirBits = [nidBits(1:22); statusDibitBits; nidBits(23:64)];
nidAirLevels = bitsToLevels(nidAirBits);
levels(frameFirstSymbolIndex + 24:frameFirstSymbolIndex + 56) = nidAirLevels;

frequencyOffsetHz = 430;
frequencyDeviationHz = repelem(levels * protocol.nominalFrequencyStepHz, samplesPerSymbol);
instantaneousFrequencyHz = frequencyOffsetHz + frequencyDeviationHz;
phaseRad = 2 * pi * cumsum(instantaneousFrequencyHz) / sampleRateHz;
iq = exp(1j * phaseRad);
iq = iq + 0.01 * (randn(size(iq)) + 1j * randn(size(iq)));

signal.candidateRank = 1;
signal.candidatePowerAboveFloorDb = 30;
signal.candidatePeakPowerDb = -100;
signal.iq = complex(single(iq));
signal.sampleRateHz = sampleRateHz;
signal.centerRfFrequencyHz = 851e6;
signal.channelBandwidthHz = 40e3;
signal.estimatedBandwidthHz = 12.5e3;
signal.sourceSampleStart = uint64(0);
signal.sourceSampleEnd = uint64(numel(iq));
signal.outputSampleCount = uint64(numel(iq));
signal.durationSec = numel(iq) / sampleRateHz;
signal.decimationFactor = 1;
end

function nidBits = makeNidBits(nac, duid)
informationValue = bitshift(uint16(nac), 4) + uint16(duid);
informationBits = bitget(informationValue, 16:-1:1) ~= 0;
encodedBch = bchenc(gf(double(informationBits)), 63, 16);
parityBit = duid == 5 || duid == 10;
nidBits = [encodedBch.x(:) ~= 0; parityBit];
end

function levels = bitsToLevels(bits)
dibits = reshape(bits, 2, []).';
levels = zeros(size(dibits, 1), 1);
levels(dibits(:, 1) == 0 & dibits(:, 2) == 1) = 3;
levels(dibits(:, 1) == 0 & dibits(:, 2) == 0) = 1;
levels(dibits(:, 1) == 1 & dibits(:, 2) == 0) = -1;
levels(dibits(:, 1) == 1 & dibits(:, 2) == 1) = -3;
end
