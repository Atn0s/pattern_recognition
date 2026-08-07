function result = runNxdnRecognitionSmoke()
%RUNNXDNRECOGNITIONSMOKE 验证NXDN96 FSW、LICH、SACCH和DSD输入边界。

cfg = sigproc.defaultConfig();
expectedRan = 17;
expectedLichValue = bin2dec('1010110');
channelizedSignal = synthesizeNxdnChannel(expectedLichValue, expectedRan);
identification = sigproc.recognition.identify(channelizedSignal, cfg.recognition);

assert(strcmp(identification.status, 'confirmed'));
assert(strcmp(identification.standard, 'NXDN96'));
assert(strcmp(identification.syncType, 'FRAME_SYNC_WORD'));
assert(strcmp(identification.validationType, 'SACCH'));
assert(identification.protocolParameters.lichValue == expectedLichValue);
assert(strcmp(identification.protocolParameters.rfChannelType, 'RDCH'));
assert(strcmp(identification.protocolParameters.functionalChannel, 'SACCH'));
assert(identification.protocolParameters.ran == expectedRan);
assert(strcmp(identification.protocolParameters.timingRecoveryMethod, 'fixed_integer_phase_bank'));
assert(identification.protocolParameters.timingPhaseCount == 10);

dsdStream = sigproc.decoder.dsd.makeInputStream(channelizedSignal, identification);
assert(dsdStream.ready);
assert(dsdStream.directPcmCompatible);
assert(dsdStream.sampleRateHz == 48e3);
assert(isa(dsdStream.samples, 'int16'));

result.passed = true;
result.lichValue = identification.protocolParameters.lichValue;
result.rfChannelType = identification.protocolParameters.rfChannelType;
result.ran = identification.protocolParameters.ran;
result.dsdSampleRateHz = dsdStream.sampleRateHz;
end

function signal = synthesizeNxdnChannel(lichValue, ran)
protocol = sigproc.recognition.nxdn.protocol();
sampleRateHz = 96e3;
samplesPerSymbol = sampleRateHz / protocol.symbolRateHz;
symbolCount = 960;
frameFirstSymbolIndex = 300;
rng(81);

levels = [-3; -1; 1; 3];
levels = levels(randi(4, symbolCount, 1));
frameLevels = makeFrameLevels(lichValue, ran);
levels(frameFirstSymbolIndex:frameFirstSymbolIndex + protocol.frameSymbolCount - 1) = frameLevels;

frequencyOffsetHz = 390;
frequencyDeviationHz = repelem(levels * protocol.nominalFrequencyStepHz, samplesPerSymbol);
instantaneousFrequencyHz = frequencyOffsetHz + frequencyDeviationHz;
phaseRad = 2 * pi * cumsum(instantaneousFrequencyHz) / sampleRateHz;
iq = exp(1j * phaseRad);
iq = iq + 0.01 * (randn(size(iq)) + 1j * randn(size(iq)));
signal = makeChannelizedSignal(iq, sampleRateHz, 460e6, protocol.nominalChannelBandwidthHz);
end

function frameLevels = makeFrameLevels(lichValue, ran)
protocol = sigproc.recognition.nxdn.protocol();
frameBits = false(364, 1);

lichInformationBits = integerToBits(lichValue, 7);
lichParityBit = mod(sum(double(lichInformationBits(1:4))), 2) ~= 0;
lichDibits = uint8(1 + 2 * [lichInformationBits; lichParityBit]);
frameBits(1:2:16) = bitget(lichDibits, 2) ~= 0;
frameBits(2:2:16) = true;

sacchInformationBits = [integerToBits(0, 2); integerToBits(ran, 6); logical(mod((1:18).', 3) == 0)];
sacchCrcValue = sigproc.recognition.nxdn.crc6(sacchInformationBits);
sacchType2Bits = [sacchInformationBits; integerToBits(sacchCrcValue, 6); false(4, 1)];
motherBits = logical(convenc(sacchType2Bits.', poly2trellis(5, [23 35])).');
puncturePattern = repmat(logical([1 1 1 1 1 0 1 1 1 1 1 0]).', 6, 1);
puncturedBits = motherBits(puncturePattern);
interleavedBits = reshape(reshape(puncturedBits, 12, 5).', [], 1);
frameBits(17:76) = interleavedBits;

postDibits = uint8(2 * frameBits(1:2:end) + frameBits(2:2:end));
invertMostSignificantBit = sigproc.recognition.nxdn.pn9Sequence(protocol.scrambledDibitCount);
postDibits(invertMostSignificantBit) = bitxor(postDibits(invertMostSignificantBit), uint8(2));
postBits = false(364, 1);
postBits(1:2:end) = bitget(postDibits, 2) ~= 0;
postBits(2:2:end) = bitget(postDibits, 1) ~= 0;
frameLevels = [protocol.frameSyncLevels; bitsToLevels(postBits)];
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
