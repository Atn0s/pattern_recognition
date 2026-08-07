function bsch = decodeBsch(receivedAirBits)
%DECODEBSCH 解码同步突发 BKN1 中的 120 bit BSCH 并校验 CRC16。
%
% receivedAirBits 是按空口顺序排列的 120×1 logical type-5 bit。
% informationBits 是 Viterbi 后的 60 bit MAC-SYNC，不解析其它突发块。

protocol = sigproc.recognition.tetra_tmo.protocol();
receivedAirBits = logical(receivedAirBits(:));
descrambledBits = xor(receivedAirBits, protocol.bschScramblingBits);

deinterleavedBits = false(protocol.bschAirBitCount, 1);
for bitIndex = 1:protocol.bschAirBitCount
    airBitIndex = 1 + mod(11 * bitIndex, protocol.bschAirBitCount);
    deinterleavedBits(bitIndex) = descrambledBits(airBitIndex);
end

% Communications Toolbox 的终止 Viterbi 直接接受打孔模式，避免手工
% 给擦除位置填入 hard bit。该参数对应 TETRA 16-state rate-1/4 母码。
trellis = poly2trellis(5, [31 27 35 33]);
puncturePattern = [1 1 0 0 1 0 0 0];
decodedBits = logical(vitdec(deinterleavedBits, trellis, 20, 'term', 'hard', puncturePattern));
decodedBits = decodedBits(:);

informationBits = decodedBits(1:60);
receivedCrcBits = decodedBits(61:76);
tailBits = decodedBits(77:80);
crcResidual = crc16CcittResidual(decodedBits(1:76), protocol);
crcValid = crcResidual == protocol.crcExpectedResidual;

% 重编码误差只描述候选与译码码字的距离，不参与单-SB确认；快速确认
% 条件仍然是同步突发边界成立并且 BSCH CRC16 通过。
reencodedMotherBits = logical(convenc(decodedBits.', trellis).');
repeatedPuncturePattern = repmat(logical(puncturePattern(:)), 40, 1);
reencodedBits = reencodedMotherBits(repeatedPuncturePattern);
rcpcErrorCount = nnz(reencodedBits ~= deinterleavedBits);

fields = parseMacSync(informationBits);
bsch.valid = crcValid;
bsch.crcValid = crcValid;
bsch.crcResidual = double(crcResidual);
bsch.expectedCrcResidual = double(protocol.crcExpectedResidual);
bsch.informationBits = informationBits;
bsch.receivedCrcBits = receivedCrcBits;
bsch.tailBits = tailBits;
bsch.tailBitErrorCount = nnz(tailBits);
bsch.rcpcErrorCount = rcpcErrorCount;
bsch.systemCode = fields.systemCode;
bsch.colourCode = fields.colourCode;
bsch.slotNumber = fields.slotNumber;
bsch.frameNumber = fields.frameNumber;
bsch.multiframeNumber = fields.multiframeNumber;
bsch.sharingMode = fields.sharingMode;
bsch.reservedFrames = fields.reservedFrames;
bsch.uPlaneDtx = fields.uPlaneDtx;
bsch.frame18Extension = fields.frame18Extension;
bsch.mcc = fields.mcc;
bsch.mnc = fields.mnc;
% 额外 BSCH 可以出现在其它帧；该字段只标记标准规定的 FN18 强制映射。
bsch.mandatoryBschMapping = fields.frameNumber == 18 && mod(fields.multiframeNumber + fields.slotNumber, 4) == 3;
end

function crcResidual = crc16CcittResidual(bits, protocol)
crcResidual = protocol.crcInitialValue;
for bit = logical(bits(:).')
    crcResidual = bitxor(crcResidual, bitshift(uint16(bit), 15));
    if bitand(crcResidual, uint16(hex2dec('8000'))) ~= 0
        crcResidual = bitxor(bitshift(crcResidual, 1), protocol.crcPolynomial);
    else
        crcResidual = bitshift(crcResidual, 1);
    end
end
end

function fields = parseMacSync(bits)
nextBitIndex = 1;
[fields.systemCode, nextBitIndex] = takeInteger(bits, nextBitIndex, 4);
[fields.colourCode, nextBitIndex] = takeInteger(bits, nextBitIndex, 6);
[slotCode, nextBitIndex] = takeInteger(bits, nextBitIndex, 2);
[fields.frameNumber, nextBitIndex] = takeInteger(bits, nextBitIndex, 5);
[fields.multiframeNumber, nextBitIndex] = takeInteger(bits, nextBitIndex, 6);
[fields.sharingMode, nextBitIndex] = takeInteger(bits, nextBitIndex, 2);
[fields.reservedFrames, nextBitIndex] = takeInteger(bits, nextBitIndex, 3);
fields.uPlaneDtx = logical(bits(nextBitIndex));
nextBitIndex = nextBitIndex + 1;
fields.frame18Extension = logical(bits(nextBitIndex));
nextBitIndex = nextBitIndex + 2;
[fields.mcc, nextBitIndex] = takeInteger(bits, nextBitIndex, 10);
[fields.mnc, ~] = takeInteger(bits, nextBitIndex, 14);
fields.slotNumber = slotCode + 1;
end

function [value, nextBitIndex] = takeInteger(bits, firstBitIndex, width)
value = 0;
for bit = logical(bits(firstBitIndex:firstBitIndex + width - 1).')
    value = 2 * value + double(bit);
end
nextBitIndex = firstBitIndex + width;
end
