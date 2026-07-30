function result = runDmrRecognitionSmoke()
%RUNDMRRECOGNITIONSMOKE 验证DMR Voice、Data和DSD输入的协议边界。
%
% 合成信号使用96 kS/s连续相位4FSK，并加入载频偏移和噪声。除连续
% Voice/Data外，还验证只有一个Voice Sync的TDMA突发及完整相位覆盖。

cfg = wbsr.defaultConfig();

voiceSignal = synthesizeDmrChannel('MS_VOICE', 0, 0, zeros(0, 1));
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
dataSignal = synthesizeDmrChannel('MS_DATA', expectedColourCode, expectedDataType, zeros(0, 1));
dataIdentification = wbsr.recognition.identifyChannelizedSignal(dataSignal, cfg.recognition);
assert(strcmp(dataIdentification.status, 'confirmed'));
assert(strcmp(dataIdentification.standard, 'DMR'));
assert(strcmp(dataIdentification.trafficType, 'DATA'));
assert(strcmp(dataIdentification.syncType, 'MS_DATA'));
assert(strcmp(dataIdentification.validationType, 'golay_20_8_slot_type'));
assert(dataIdentification.protocolParameters.colourCode == expectedColourCode);
assert(dataIdentification.protocolParameters.dataType == expectedDataType);
assert(strcmp(dataIdentification.protocolParameters.dataTypeName, 'VOICE_LC_HEADER'));

% Golay解码器仍能纠正3 bit，但10相位快速分类只接受最多2 bit，
% 防止非线性镜像在纠错能力边界形成单次有效Slot Type。
twoErrorDataSignal = synthesizeDmrChannel('MS_DATA', expectedColourCode, expectedDataType, [2; 11]);
twoErrorIdentification = wbsr.recognition.identifyChannelizedSignal(twoErrorDataSignal, cfg.recognition);
assert(strcmp(twoErrorIdentification.status, 'confirmed'));
assert(twoErrorIdentification.validationErrorCount == 2);

threeErrorDataSignal = synthesizeDmrChannel('MS_DATA', expectedColourCode, expectedDataType, [2; 11; 19]);
threeErrorIdentification = wbsr.recognition.identifyChannelizedSignal(threeErrorDataSignal, cfg.recognition);
assert(strcmp(threeErrorIdentification.status, 'unknown'));
assert(strcmp(threeErrorIdentification.protocolParameters.dmrReason, 'dmr_sync_candidates_failed_protocol_validation'));

% 真实移动台录制只有一个Voice Sync时，相位组必须跨TDMA空档并从
% 非整数symbol起点稳定捕获，不能依靠后续360 ms重复同步补救。
burstyVoiceSignal = synthesizeBurstyDmrVoiceChannel(6, 0.95);
burstyVoiceIdentification = wbsr.recognition.identifyChannelizedSignal(burstyVoiceSignal, cfg.recognition);
assert(strcmp(burstyVoiceIdentification.status, 'confirmed'));
assert(strcmp(burstyVoiceIdentification.standard, 'DMR'));
assert(strcmp(burstyVoiceIdentification.syncType, 'MS_VOICE'));
assert(burstyVoiceIdentification.syncBitErrors == 0);
assert(strcmp(burstyVoiceIdentification.protocolParameters.timingRecoveryMethod, 'fixed_integer_phase_bank'));
assert(burstyVoiceIdentification.protocolParameters.timingPhaseCount == 10);

phaseCoverage = verifyBurstyPhaseCoverage(cfg.recognition);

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
result.burstyVoiceSyncBitErrors = burstyVoiceIdentification.syncBitErrors;
result.phaseCoverageCount = phaseCoverage.coveredTimingPhaseCount;
result.phaseCoverageMaximumSyncBitErrors = phaseCoverage.maximumSyncBitErrors;
result.phaseCoverageMinimumSyncScore = phaseCoverage.minimumSyncScore;
result.dataSyncType = dataIdentification.syncType;
result.dataColourCode = dataIdentification.protocolParameters.colourCode;
result.dataType = dataIdentification.protocolParameters.dataTypeName;
result.dsdSampleRateHz = voiceStream.sampleRateHz;
end

function signal = synthesizeDmrChannel(syncName, colourCode, dataType, slotTypeErrorIndices)
% slotTypeErrorIndices是需要翻转的20 bit Golay码字MATLAB下标；Voice忽略它。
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
    slotTypeBits(slotTypeErrorIndices) = ~slotTypeBits(slotTypeErrorIndices);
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

signal = makeDmrChannelizedSignal(iq, sampleRateHz);
end

function phaseCoverage = verifyBurstyPhaseCoverage(recognitionConfig)
% 前20例的0-based起点偏移覆盖48 kHz鉴频网格中的整数和半sample位置。
% inputStartOffsetSamples以96 kS/s IQ sample为单位；deviationRatiosLinear无量纲。
inputStartOffsetSamples = [(0:19).'; 6; 6];
deviationRatiosLinear = [0.95 * ones(20, 1); 0.75; 1.25];
selectedTimingPhasesSamples = zeros(numel(inputStartOffsetSamples), 1);
syncBitErrors = zeros(size(selectedTimingPhasesSamples));
syncScores = zeros(size(selectedTimingPhasesSamples));

for caseIndex = 1:numel(inputStartOffsetSamples)
    signal = synthesizeBurstyDmrVoiceChannel(inputStartOffsetSamples(caseIndex), deviationRatiosLinear(caseIndex));
    symbolViews = wbsr.recognition.fsk4800SymbolViews(signal.iq, signal.sampleRateHz, 0, ...
        recognitionConfig.fsk4800.frontendLowpassCutoffHz);
    phaseBankResults = wbsr.recognition.recognizeFsk4800PhaseBank(symbolViews, recognitionConfig);

    assert(phaseBankResults.dmr.validationPassed);
    assert(strcmp(phaseBankResults.dmr.syncType, 'MS_VOICE'));
    assert(phaseBankResults.dmr.syncBitErrors <= recognitionConfig.dmr.maximumSyncBitErrors);
    selectedTimingPhasesSamples(caseIndex) = phaseBankResults.dmr.protocolParameters.timingPhaseDiscriminatorSamples;
    syncBitErrors(caseIndex) = phaseBankResults.dmr.syncBitErrors;
    syncScores(caseIndex) = phaseBankResults.dmr.syncScore;
end

coveredTimingPhasesSamples = unique(selectedTimingPhasesSamples);
assert(isequal(coveredTimingPhasesSamples, (0:9).'));
phaseCoverage.coveredTimingPhaseCount = numel(coveredTimingPhasesSamples);
phaseCoverage.maximumSyncBitErrors = max(syncBitErrors);
phaseCoverage.minimumSyncScore = min(syncScores);
end

function signal = synthesizeBurstyDmrVoiceChannel(fractionalStartSamples, actualDeviationRatio)
% 0.5秒录制包含60 ms周期的移动台突发，只有第三个突发携带Voice Sync。
% fractionalStartSamples以96 kS/s IQ sample为单位；actualDeviationRatio无量纲。
protocol = wbsr.recognition.dmr.protocol();
sampleRateHz = 96e3;
samplesPerSymbol = sampleRateHz / protocol.symbolRateHz;
symbolCount = round(0.5 * protocol.symbolRateHz);
burstPeriodSymbols = round(0.060 * protocol.symbolRateHz);
burstLengthSymbols = round(0.030 * protocol.symbolRateHz);
firstBurstSymbolIndex = round(0.007 * protocol.symbolRateHz) + 1;
syncFirstSymbolIndex = round(0.141667 * protocol.symbolRateHz) + 1;

rng(5);
allowedLevels = [-3; -1; 1; 3];
levels = allowedLevels(randi(4, symbolCount, 1));
activeSymbolMask = false(symbolCount, 1);
for burstFirstSymbolIndex = firstBurstSymbolIndex:burstPeriodSymbols:symbolCount
    burstLastSymbolIndex = min(symbolCount, burstFirstSymbolIndex + burstLengthSymbols - 1);
    activeSymbolMask(burstFirstSymbolIndex:burstLastSymbolIndex) = true;
end

syncIndex = find(strcmp({protocol.syncDefinitions.name}, 'MS_VOICE'), 1);
levels(syncFirstSymbolIndex:syncFirstSymbolIndex + 23) = protocol.syncDefinitions(syncIndex).levels;

frequencyDeviationHz = repelem(levels * protocol.nominalFrequencyStepHz * actualDeviationRatio, samplesPerSymbol);
phaseRad = 2 * pi * cumsum(frequencyDeviationHz) / sampleRateHz;
activeSampleMask = repelem(activeSymbolMask, samplesPerSymbol);
iq = double(activeSampleMask) .* exp(1j * phaseRad);
iq = iq + 0.005 * (randn(size(iq)) + 1j * randn(size(iq)));

% 平移完整波形可复现接收机在一个symbol内任意sample位置开始录制。
iq = [zeros(fractionalStartSamples, 1); iq(1:end - fractionalStartSamples)];
signal = makeDmrChannelizedSignal(iq, sampleRateHz);
end

function signal = makeDmrChannelizedSignal(iq, sampleRateHz)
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
