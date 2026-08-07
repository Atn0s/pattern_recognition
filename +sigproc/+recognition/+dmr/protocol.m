function protocol = protocol()
%PROTOCOL 返回DMR同步、调制和快速确认所需的协议常量。
%
% 同步字来自ETSI TS 102 361-1表9.2。保留同步字不参与识别；
% Voice/Data、BS/MS和Direct TS1/TS2由各自同步字直接区分。

protocol.standard = 'DMR';
protocol.modulation = '4FSK';
protocol.channelAccess = '2-slot TDMA';
protocol.symbolRateHz = 4800;
protocol.decoderSampleRateHz = 48e3;
protocol.nominalChannelBandwidthHz = 12.5e3;
protocol.nominalFrequencyStepHz = 648;
protocol.nominalOuterDeviationHz = 1944;

syncNames = {'BS_VOICE', 'BS_DATA', 'MS_VOICE', 'MS_DATA', 'REVERSE_CHANNEL', 'DIRECT_TS1_VOICE', 'DIRECT_TS1_DATA', 'DIRECT_TS2_VOICE', 'DIRECT_TS2_DATA'};
syncHex = {'755FD7DF75F7', 'DFF57D75DF5D', '7F7D5DD57DFD', 'D5D7F77FD757', '77D55F7DFD77', '5D577F7757FF', 'F7FDD5DDFD55', '7DFFD5F55D5F', 'D7557F5FF7F5'};
trafficTypes = {'VOICE', 'DATA', 'VOICE', 'DATA', 'REVERSE_CHANNEL', 'VOICE', 'DATA', 'VOICE', 'DATA'};
sourceTypes = {'BASE_STATION', 'BASE_STATION', 'MOBILE_STATION', 'MOBILE_STATION', 'REVERSE_CHANNEL', 'DIRECT_MODE', 'DIRECT_MODE', 'DIRECT_MODE', 'DIRECT_MODE'};
directTimeslots = [0, 0, 0, 0, 0, 1, 1, 2, 2];

syncDefinitions = repmat(emptySyncDefinition(), numel(syncNames), 1);
for syncIndex = 1:numel(syncNames)
    definition = emptySyncDefinition();
    definition.name = syncNames{syncIndex};
    definition.hex = syncHex{syncIndex};
    definition.trafficType = trafficTypes{syncIndex};
    definition.sourceType = sourceTypes{syncIndex};
    definition.directTimeslot = directTimeslots(syncIndex);
    definition.bits = hexToBits(syncHex{syncIndex});
    definition.levels = bitsToLevels(definition.bits);
    definition.requiresSlotType = strcmp(definition.trafficType, 'DATA');
    definition.canConfirm = ~strcmp(definition.trafficType, 'REVERSE_CHANNEL');
    syncDefinitions(syncIndex) = definition;
end
protocol.syncDefinitions = syncDefinitions;
end

function definition = emptySyncDefinition()
definition.name = '';
definition.hex = '';
definition.trafficType = '';
definition.sourceType = '';
definition.directTimeslot = 0;
definition.bits = false(48, 1);
definition.levels = zeros(24, 1);
definition.requiresSlotType = false;
definition.canConfirm = false;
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
