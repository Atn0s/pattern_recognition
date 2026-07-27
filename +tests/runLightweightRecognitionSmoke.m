function result = runLightweightRecognitionSmoke()
%RUNLIGHTWEIGHTRECOGNITIONSMOKE 用五种合成物理层验证轻量识别和 DSD 契约。

rng(42);
definitions = wbsr.recognition.protocolDefinitions();
recognitionConfig.maximumAnalysisSec = 1.5;
identifiedStandards = cell(numel(definitions), 1);

for definitionIndex = 1:4
    channelizedSignal = synthesizeFskChannel(definitions(definitionIndex));
    identification = wbsr.recognition.identifyChannelizedSignal(channelizedSignal, recognitionConfig);
    assert(strcmp(identification.status, 'confirmed'));
    assert(strcmp(identification.standard, definitions(definitionIndex).standard));

    dsdStream = wbsr.dsd.makeInputStream(channelizedSignal, identification);
    assert(dsdStream.ready);
    assert(dsdStream.directPcmCompatible);
    assert(dsdStream.sampleRateHz == 48e3);
    assert(isa(dsdStream.samples, 'int16'));
    identifiedStandards{definitionIndex} = identification.standard;
end

channelizedSignal = synthesizeTetraChannel(definitions(5));
identification = wbsr.recognition.identifyChannelizedSignal(channelizedSignal, recognitionConfig);
assert(strcmp(identification.status, 'confirmed'));
assert(strcmp(identification.standard, 'TETRA_DMO'));
dsdStream = wbsr.dsd.makeInputStream(channelizedSignal, identification);
assert(dsdStream.ready);
assert(~dsdStream.directPcmCompatible);
assert(dsdStream.sampleRateHz == 72e3);
assert(~isreal(dsdStream.samples));
identifiedStandards{5} = identification.standard;

noiseIq = complex(single(0.05 * randn(96000, 1)), single(0.05 * randn(96000, 1)));
noiseSignal = makeChannelizedSignal(noiseIq, 96e3, 433e6, 40e3);
noiseIdentification = wbsr.recognition.identifyChannelizedSignal(noiseSignal, recognitionConfig);
assert(~strcmp(noiseIdentification.status, 'confirmed'));
noiseStream = wbsr.dsd.makeInputStream(noiseSignal, noiseIdentification);
assert(~noiseStream.ready);

result.passed = true;
result.identifiedStandards = identifiedStandards;
result.noiseStatus = noiseIdentification.status;
end

function channelizedSignal = synthesizeFskChannel(definition)
sampleRateHz = 96e3;
durationSec = 1.5;
symbolCount = round(durationSec * definition.symbolRateHz);
levelTable = [-3; -1; 1; 3];
levels = levelTable(randi(4, symbolCount, 1));
syncLevels = definition.syncTemplates{1};
periodSymbols = round(definition.framePeriodSec * definition.symbolRateHz);

for syncStartSymbol = 51:periodSymbols:(symbolCount - numel(syncLevels) + 1)
    levels(syncStartSymbol:syncStartSymbol + numel(syncLevels) - 1) = syncLevels;
end

samplesPerSymbol = sampleRateHz / definition.symbolRateHz;
frequencyDeviationHz = repelem(levels * definition.nominalDeviationHz / 3, samplesPerSymbol);
frequencyOffsetHz = 430;
instantaneousFrequencyHz = frequencyOffsetHz + frequencyDeviationHz;
phaseRad = 2 * pi * cumsum(instantaneousFrequencyHz) / sampleRateHz;
iq = exp(1j * phaseRad);
iq = iq + 0.015 * (randn(size(iq)) + 1j * randn(size(iq)));
channelizedSignal = makeChannelizedSignal(complex(single(iq)), sampleRateHz, 433e6, 40e3);
end

function channelizedSignal = synthesizeTetraChannel(definition)
sampleRateHz = definition.decoderSampleRateHz;
durationSec = 1.0;
transitionCount = round(durationSec * definition.symbolRateHz);
bits = logical(randi([0, 1], 2 * transitionCount, 1));
syncTrainingBits = logical([1 1 0 0 0 0 0 1 1 0 0 1 1 1 0 0 1 1 1 0 1 0 0 1 1 1 0 0 0 0 0 1 1 0 0 1 1 1].');

for syncStartBit = 401:510:(numel(bits) - numel(syncTrainingBits) + 1)
    bits(syncStartBit:syncStartBit + numel(syncTrainingBits) - 1) = syncTrainingBits;
end

bitPairs = reshape(bits, 2, []).';
dibitValues = 2 * double(bitPairs(:, 1)) + double(bitPairs(:, 2));
phaseIncrementTableRad = [pi / 4; 3 * pi / 4; -pi / 4; -3 * pi / 4];
phaseIncrementRad = phaseIncrementTableRad(dibitValues + 1);
symbols = exp(1j * cumsum([0; phaseIncrementRad]));
transmitTaps = rcosdesign(0.35, 20, definition.samplesPerSymbol, 'sqrt');
iq = upfirdn(symbols, transmitTaps, definition.samplesPerSymbol, 1);

frequencyOffsetHz = 350;
sampleIndex = (0:numel(iq) - 1).';
iq = iq .* exp(1j * 2 * pi * frequencyOffsetHz * sampleIndex / sampleRateHz);
iq = iq + 0.005 * (randn(size(iq)) + 1j * randn(size(iq)));
channelizedSignal = makeChannelizedSignal(complex(single(iq)), sampleRateHz, 433e6, 40e3);
end

function signal = makeChannelizedSignal(iq, sampleRateHz, centerRfFrequencyHz, channelBandwidthHz)
signal.candidateRank = 1;
signal.candidatePowerAboveFloorDb = 30;
signal.candidatePeakPowerDb = -100;
signal.iq = iq(:);
signal.sampleRateHz = sampleRateHz;
signal.centerRfFrequencyHz = centerRfFrequencyHz;
signal.channelBandwidthHz = channelBandwidthHz;
signal.estimatedBandwidthHz = channelBandwidthHz;
signal.sourceSampleStart = uint64(0);
signal.sourceSampleEnd = uint64(numel(iq));
signal.outputSampleCount = uint64(numel(iq));
signal.durationSec = numel(iq) / sampleRateHz;
signal.decimationFactor = 1;
end
