function result = runDmrRecognitionSmoke()
%RUNDMRRECOGNITIONSMOKE 验证DMR Voice、Data和DSD输入的协议边界。
%
% 合成信号使用96 kS/s连续相位4FSK，并加入载频偏移和噪声。Voice必须
% 通过严格同步；Data必须额外恢复Colour Code和Golay保护的Data Type。

cfg = wbsr.defaultConfig();

voiceSignal = synthesizeDmrChannel('MS_VOICE', 0, 0);
voiceIdentification = wbsr.recognition.identifyChannelizedSignal(voiceSignal, cfg.recognition);
assert(strcmp(voiceIdentification.status, 'confirmed'));
assert(strcmp(voiceIdentification.standard, 'DMR'));
assert(strcmp(voiceIdentification.trafficType, 'VOICE'));
assert(strcmp(voiceIdentification.syncType, 'MS_VOICE'));
assert(voiceIdentification.syncBitErrors <= cfg.recognition.dmr.maximumSyncBitErrors);
assert(strcmp(voiceIdentification.validationType, 'strict_48_bit_voice_sync'));

voiceStream = wbsr.dsd.makeInputStream(voiceSignal, voiceIdentification);
assert(voiceStream.ready);
assert(voiceStream.directPcmCompatible);
assert(voiceStream.sampleRateHz == 48e3);
assert(isa(voiceStream.samples, 'int16'));

expectedColourCode = 4;
expectedDataType = 1;
dataSignal = synthesizeDmrChannel('MS_DATA', expectedColourCode, expectedDataType);
dataIdentification = wbsr.recognition.identifyChannelizedSignal(dataSignal, cfg.recognition);
assert(strcmp(dataIdentification.status, 'confirmed'));
assert(strcmp(dataIdentification.standard, 'DMR'));
assert(strcmp(dataIdentification.trafficType, 'DATA'));
assert(strcmp(dataIdentification.syncType, 'MS_DATA'));
assert(strcmp(dataIdentification.validationType, 'golay_20_8_slot_type'));
assert(dataIdentification.protocolParameters.colourCode == expectedColourCode);
assert(dataIdentification.protocolParameters.dataType == expectedDataType);
assert(strcmp(dataIdentification.protocolParameters.dataTypeName, 'VOICE_LC_HEADER'));

informationBits = [false; true; false; false; false; false; false; true];
codewordBits = wbsr.recognition.dmr.golay20_8Encode(informationBits);
codewordBits([2, 11, 19]) = ~codewordBits([2, 11, 19]);
correctedSlotType = wbsr.recognition.dmr.decodeSlotType(codewordBits);
assert(correctedSlotType.valid);
assert(correctedSlotType.correctedBitCount == 3);
assert(isequal(correctedSlotType.informationBits, informationBits));

codewordBits(20) = ~codewordBits(20);
uncorrectableSlotType = wbsr.recognition.dmr.decodeSlotType(codewordBits);
assert(~uncorrectableSlotType.valid);

result.passed = true;
result.voiceSyncType = voiceIdentification.syncType;
result.voiceSyncBitErrors = voiceIdentification.syncBitErrors;
result.dataSyncType = dataIdentification.syncType;
result.dataColourCode = dataIdentification.protocolParameters.colourCode;
result.dataType = dataIdentification.protocolParameters.dataTypeName;
result.dsdSampleRateHz = voiceStream.sampleRateHz;
end

function signal = synthesizeDmrChannel(syncName, colourCode, dataType)
protocol = wbsr.recognition.dmr.protocol();
sampleRateHz = 96e3;
samplesPerSymbol = sampleRateHz / protocol.symbolRateHz;
symbolCount = 1440;
syncFirstSymbolIndex = 600;
rng(31 + colourCode + dataType);

allowedLevels = [-3; -1; 1; 3];
levels = allowedLevels(randi(4, symbolCount, 1));
syncIndex = find(strcmp({protocol.syncDefinitions.name}, syncName), 1);
syncDefinition = protocol.syncDefinitions(syncIndex);
levels(syncFirstSymbolIndex:syncFirstSymbolIndex + 23) = syncDefinition.levels;

if strcmp(syncDefinition.trafficType, 'DATA')
    informationValue = bitshift(uint16(colourCode), 4) + uint16(dataType);
    informationBits = bitget(informationValue, 8:-1:1) ~= 0;
    slotTypeBits = wbsr.recognition.dmr.golay20_8Encode(informationBits);
    slotTypeLevels = bitsToLevels(slotTypeBits);
    levels(syncFirstSymbolIndex - 5:syncFirstSymbolIndex - 1) = slotTypeLevels(1:5);
    levels(syncFirstSymbolIndex + 24:syncFirstSymbolIndex + 28) = slotTypeLevels(6:10);
end

frequencyOffsetHz = 520;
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
signal.centerRfFrequencyHz = 433e6;
signal.channelBandwidthHz = 40e3;
signal.estimatedBandwidthHz = 12.5e3;
signal.sourceSampleStart = uint64(0);
signal.sourceSampleEnd = uint64(numel(iq));
signal.outputSampleCount = uint64(numel(iq));
signal.durationSec = numel(iq) / sampleRateHz;
signal.decimationFactor = 1;
end

function levels = bitsToLevels(bits)
dibits = reshape(bits, 2, []).';
levels = zeros(size(dibits, 1), 1);
levels(dibits(:, 1) == 0 & dibits(:, 2) == 1) = 3;
levels(dibits(:, 1) == 0 & dibits(:, 2) == 0) = 1;
levels(dibits(:, 1) == 1 & dibits(:, 2) == 0) = -1;
levels(dibits(:, 1) == 1 & dibits(:, 2) == 1) = -3;
end
