function protocol = protocol()
%PROTOCOL 返回P25 Phase 1快速确认所需的空口常量。
%
% Frame Sync和NID结构来自TIA-102.BAAA。NID前16 bit依次为12 bit
% NAC和4 bit DUID；只有标准定义的DUID才可用于确认。

protocol.standard = 'P25_PHASE1';
protocol.modulation = 'C4FM / 4FSK';
protocol.channelAccess = 'FDMA';
protocol.symbolRateHz = 4800;
protocol.decoderSampleRateHz = 48e3;
protocol.nominalChannelBandwidthHz = 12.5e3;
protocol.nominalFrequencyStepHz = 600;
protocol.nominalOuterDeviationHz = 1800;
protocol.frameSyncHex = '5575F5FF77FF';
protocol.frameSyncBits = hexToBits(protocol.frameSyncHex);
protocol.frameSyncLevels = bitsToLevels(protocol.frameSyncBits);

protocol.legalDuidValues = [0, 3, 5, 7, 10, 12, 15];
protocol.duidNames = {'HDU', 'TDU', 'LDU1', 'TSBK', 'LDU2', 'PDU', 'TDULC'};
protocol.trafficTypes = {'VOICE_HEADER', 'TERMINATOR', 'VOICE', 'CONTROL', 'VOICE', 'PACKET_DATA', 'TERMINATOR'};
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
