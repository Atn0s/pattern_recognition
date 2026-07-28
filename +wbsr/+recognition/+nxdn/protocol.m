function protocol = protocol()
%PROTOCOL 返回NXDN96快速确认所需的空口常量。

protocol.standard = 'NXDN96';
protocol.modulation = '4FSK';
protocol.channelAccess = 'FDMA';
protocol.symbolRateHz = 4800;
protocol.bitRateHz = 9600;
protocol.frameDurationSec = 0.040;
protocol.frameSymbolCount = 192;
protocol.decoderSampleRateHz = 48e3;
protocol.nominalChannelBandwidthHz = 12.5e3;
protocol.nominalFrequencyStepHz = 800;
protocol.nominalOuterDeviationHz = 2400;
protocol.frameSyncBits = hexToBits('CDF59');
protocol.frameSyncLevels = [-3; 1; -3; 3; -3; -3; 3; 3; -1; 3];
protocol.scrambledDibitCount = 182;
protocol.pn9Seed = uint16(hex2dec('0E4'));
end

function bits = hexToBits(hexText)
hexValues = hex2dec(hexText(:));
bitsByHexDigit = dec2bin(hexValues, 4) == '1';
bits = reshape(bitsByHexDigit.', [], 1);
end
