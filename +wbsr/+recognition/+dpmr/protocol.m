function protocol = protocol()
%PROTOCOL 返回dPMR快速确认所需的空口常量。
%
% 四种Frame Sync、2.4 ksymbol/s符号率和1050 Hz最外层频偏来自
% ETSI TS 102 658。同步后的最短验证块按各自帧结构选择。

protocol.standard = 'dPMR';
protocol.modulation = '4FSK';
protocol.channelAccess = 'FDMA';
protocol.symbolRateHz = 2400;
protocol.decoderSampleRateHz = 48e3;
protocol.nominalChannelBandwidthHz = 6.25e3;
protocol.nominalFrequencyStepHz = 350;
protocol.nominalOuterDeviationHz = 1050;

protocol.syncDefinitions = [
    makeDefinition('FS1', 'HEADER', '57FF5F75D577', 'CRC8_MI_OR_HI', 60)
    makeDefinition('FS2', 'VOICE', '5FF77D', 'CRC7_CCH', 36)
    makeDefinition('FS3', 'TERMINATOR', '7DDFF5', 'CRC7_REPEATED_END', 36)
    makeDefinition('FS4', 'DATA_HEADER', 'FD55F5DF7FDD', 'CRC8_MI_OR_HI', 60)
];
end

function definition = makeDefinition(name, trafficType, syncHex, validationType, validationSymbolCount)
definition.name = name;
definition.trafficType = trafficType;
definition.syncHex = syncHex;
definition.bits = hexToBits(syncHex);
definition.levels = bitsToLevels(definition.bits);
definition.validationType = validationType;
definition.validationSymbolCount = validationSymbolCount;
end

function bits = hexToBits(hexText)
hexValues = hex2dec(hexText(:));
bitsByHexDigit = dec2bin(hexValues, 4) == '1';
bits = reshape(bitsByHexDigit.', [], 1);
end

function levels = bitsToLevels(bits)
dibits = reshape(bits, 2, []).';
levels = zeros(size(dibits, 1), 1);
levels(dibits(:, 1) == 0 & dibits(:, 2) == 1) = 3;
levels(dibits(:, 1) == 0 & dibits(:, 2) == 0) = 1;
levels(dibits(:, 1) == 1 & dibits(:, 2) == 0) = -1;
levels(dibits(:, 1) == 1 & dibits(:, 2) == 1) = -3;
end
