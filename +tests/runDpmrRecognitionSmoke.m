function result = runDpmrRecognitionSmoke()
%RUNDPMRRECOGNITIONSMOKE 验证dPMR双极性、CCH保护块和DSD输入边界。

cfg = sigproc.defaultConfig();
expectedFrameNumber = 2;
expectedCommunicationMode = 3;
expectedCommunicationFormat = 2;
channelizedSignal = synthesizeDpmrChannel(expectedFrameNumber, expectedCommunicationMode, expectedCommunicationFormat);
identification = sigproc.recognition.identify(channelizedSignal, cfg.recognition);

assert(strcmp(identification.status, 'confirmed'));
assert(strcmp(identification.standard, 'dPMR'));
assert(strcmp(identification.syncType, 'FS2'));
assert(strcmp(identification.validationType, 'CRC7_CCH'));
assert(identification.protocolParameters.frameNumber == expectedFrameNumber);
assert(identification.protocolParameters.communicationMode == expectedCommunicationMode);
assert(identification.protocolParameters.communicationFormat == expectedCommunicationFormat);
assert(~identification.protocolParameters.polarityInverted);

dsdStream = sigproc.decoder.dsd.makeInputStream(channelizedSignal, identification);
assert(dsdStream.ready);
assert(dsdStream.directPcmCompatible);
assert(dsdStream.sampleRateHz == 48e3);
assert(isa(dsdStream.samples, 'int16'));
assert(~dsdStream.polarityInverted);

% 共轭会反转FM鉴频方向，但不改变协议bit。该输入覆盖实际dPMR参考源
% 的极性约定，并确认极性状态能够到达DSD适配边界。
invertedChannelizedSignal = channelizedSignal;
invertedChannelizedSignal.iq = conj(channelizedSignal.iq);
invertedIdentification = sigproc.recognition.identify(invertedChannelizedSignal, cfg.recognition);

assert(strcmp(invertedIdentification.status, 'confirmed'));
assert(strcmp(invertedIdentification.standard, 'dPMR'));
assert(strcmp(invertedIdentification.syncType, 'FS2'));
assert(invertedIdentification.protocolParameters.frameNumber == expectedFrameNumber);
assert(invertedIdentification.protocolParameters.communicationMode == expectedCommunicationMode);
assert(invertedIdentification.protocolParameters.communicationFormat == expectedCommunicationFormat);
assert(invertedIdentification.protocolParameters.polarityInverted);

invertedDsdStream = sigproc.decoder.dsd.makeInputStream(invertedChannelizedSignal, invertedIdentification);
assert(invertedDsdStream.ready);
assert(invertedDsdStream.polarityInverted);

informationBits = integerToBits(hex2dec('A5'), 8);
codewordBits = sigproc.recognition.dpmr.hamming12_8Encode(informationBits);
codewordBits(7) = ~codewordBits(7);
decodedCodeword = sigproc.recognition.dpmr.decodeHamming12_8(codewordBits);
assert(decodedCodeword.valid);
assert(decodedCodeword.correctedBitCount == 1);
assert(isequal(decodedCodeword.informationBits, informationBits));

result.passed = true;
result.syncType = identification.syncType;
result.frameNumber = identification.protocolParameters.frameNumber;
result.communicationMode = identification.protocolParameters.communicationMode;
result.dsdSampleRateHz = dsdStream.sampleRateHz;
result.invertedPolarityConfirmed = invertedIdentification.protocolParameters.polarityInverted;
end

function signal = synthesizeDpmrChannel(frameNumber, communicationMode, communicationFormat)
protocol = sigproc.recognition.dpmr.protocol();
sampleRateHz = 96e3;
samplesPerSymbol = sampleRateHz / protocol.symbolRateHz;
symbolCount = 720;
syncFirstSymbolIndex = 240;
rng(71);

levels = [-3; -1; 1; 3];
levels = levels(randi(4, symbolCount, 1));
syncDefinition = protocol.syncDefinitions(strcmp({protocol.syncDefinitions.name}, 'FS2'));
levels(syncFirstSymbolIndex:syncFirstSymbolIndex + numel(syncDefinition.levels) - 1) = syncDefinition.levels;

cchInformationBits = [
    integerToBits(frameNumber, 2)
    integerToBits(hex2dec('A35'), 12)
    integerToBits(communicationMode, 3)
    integerToBits(1, 2)
    integerToBits(communicationFormat, 2)
    true
    false
    integerToBits(hex2dec('2A55'), 18)
];
cchBits = encodeCch(cchInformationBits);
cchLevels = bitsToLevels(cchBits);
firstCchSymbol = syncFirstSymbolIndex + numel(syncDefinition.levels);
levels(firstCchSymbol:firstCchSymbol + numel(cchLevels) - 1) = cchLevels;

frequencyOffsetHz = 460;
frequencyDeviationHz = repelem(levels * protocol.nominalFrequencyStepHz, samplesPerSymbol);
instantaneousFrequencyHz = frequencyOffsetHz + frequencyDeviationHz;
phaseRad = 2 * pi * cumsum(instantaneousFrequencyHz) / sampleRateHz;
iq = exp(1j * phaseRad);
iq = iq + 0.01 * (randn(size(iq)) + 1j * randn(size(iq)));
signal = makeChannelizedSignal(iq, sampleRateHz, 446e6, protocol.nominalChannelBandwidthHz);
end

function airBits = encodeCch(informationBits)
crcValue = sigproc.recognition.dpmr.crc7(informationBits);
protectedBits = [informationBits; integerToBits(crcValue, 7)];
encodedBits = false(72, 1);
for blockIndex = 1:6
    firstInformationBit = (blockIndex - 1) * 8 + 1;
    firstCodewordBit = (blockIndex - 1) * 12 + 1;
    encodedBits(firstCodewordBit:firstCodewordBit + 11) = ...
        sigproc.recognition.dpmr.hamming12_8Encode(protectedBits(firstInformationBit:firstInformationBit + 7));
end
airBits = reshape(reshape(encodedBits, 12, 6).', [], 1);
airBits = xor(airBits, sigproc.recognition.dpmr.scramblingSequence(72));
end

function bits = integerToBits(value, width)
bits = bitget(uint32(value), width:-1:1).' ~= 0;
end

function levels = bitsToLevels(bits)
dibits = reshape(bits, 2, []).';
levels = zeros(size(dibits, 1), 1);
levels(dibits(:, 1) == 0 & dibits(:, 2) == 1) = 3;
levels(dibits(:, 1) == 0 & dibits(:, 2) == 0) = 1;
levels(dibits(:, 1) == 1 & dibits(:, 2) == 0) = -1;
levels(dibits(:, 1) == 1 & dibits(:, 2) == 1) = -3;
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
