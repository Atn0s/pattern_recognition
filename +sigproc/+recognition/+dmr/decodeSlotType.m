function slotType = decodeSlotType(receivedBits)
%DECODESLOTTYPE 对DMR Slot Type执行Golay(20,8)最近码字解码。
%
% receivedBits是按空口顺序拼接的20 bit：同步左侧10 bit在前，右侧
% 10 bit在后。该Golay(20,8)码最多纠正3 bit，超过时不确认数据burst。

codebook = false(256, 20);
informationByCodeword = false(256, 8);
for informationValue = 0:255
    informationBits = bitget(uint16(informationValue), 8:-1:1) ~= 0;
    codebook(informationValue + 1, :) = sigproc.recognition.dmr.golay20_8Encode(informationBits).';
    informationByCodeword(informationValue + 1, :) = informationBits;
end

bitErrorCountByCodeword = sum(xor(codebook, receivedBits(:).'), 2);
[correctedBitCount, codewordIndex] = min(bitErrorCountByCodeword);
informationBits = informationByCodeword(codewordIndex, :).';
colourCode = bitsToUnsigned(informationBits(1:4));
dataType = bitsToUnsigned(informationBits(5:8));
dataTypeNames = {'PI_HEADER', 'VOICE_LC_HEADER', 'TERMINATOR_WITH_LC', 'CSBK', ...
    'MBC_HEADER', 'MBC_CONTINUATION', 'DATA_HEADER', 'RATE_HALF_DATA', ...
    'RATE_THREE_QUARTER_DATA', 'IDLE', 'RATE_ONE_DATA', 'UNIFIED_SINGLE_BLOCK_DATA'};

slotType.valid = correctedBitCount <= 3 && dataType < numel(dataTypeNames);
slotType.correctedBitCount = correctedBitCount;
slotType.informationBits = informationBits;
slotType.colourCode = colourCode;
slotType.dataType = dataType;
if dataType < numel(dataTypeNames)
    slotType.dataTypeName = dataTypeNames{dataType + 1};
else
    slotType.dataTypeName = 'RESERVED';
end
end

function value = bitsToUnsigned(bits)
bitWeights = 2 .^ (numel(bits) - 1:-1:0).';
value = sum(double(bits(:)) .* bitWeights);
end
