function schS = decodeSchS(receivedBits)
%DECODESCHS 解码DSB中的120 bit SCH/S并验证DMAC-SYNC字段。
%
% SCH/S依次经过解扰、(120,11)逆交织、rate-2/3 RCPC Viterbi、
% 16 bit块码和4个零尾bit。快速识别到这里停止，不解析后续业务PDU。

receivedBits = logical(receivedBits(:));
descrambledBits = xor(receivedBits, sigproc.recognition.tetra_dmo.scramblingSequence(120));

deinterleavedBits = false(120, 1);
for bitIndex = 1:120
    airBitIndex = 1 + mod(11 * bitIndex, 120);
    deinterleavedBits(bitIndex) = descrambledBits(airBitIndex);
end

trellis = poly2trellis(5, [31 27 35 33]);
puncturePattern = [1 1 0 0 1 0 0 0];
decodedBits = logical(vitdec(deinterleavedBits, trellis, 20, 'term', 'hard', puncturePattern));
decodedBits = decodedBits(:);

informationBits = decodedBits(1:60);
receivedParityBits = decodedBits(61:76);
tailBits = decodedBits(77:80);
computedParityBits = sigproc.recognition.tetra_dmo.blockCodeParity(informationBits);
blockCodeErrorCount = nnz(receivedParityBits ~= computedParityBits);
tailBitErrorCount = nnz(tailBits);

reencodedMotherBits = logical(convenc(decodedBits.', trellis).');
repeatedPuncturePattern = repmat(logical(puncturePattern(:)), 40, 1);
reencodedBits = reencodedMotherBits(repeatedPuncturePattern);
rcpcErrorCount = nnz(reencodedBits ~= deinterleavedBits);

fields = parseDmacSync(informationBits);
fieldConstraintsPassed = any(fields.systemCode == [12, 13]) && fields.syncPduType == 0 && ...
    fields.abChannelUsage <= 2 && fields.slotNumber >= 1 && fields.slotNumber <= 4 && ...
    fields.frameNumber >= 1 && fields.frameNumber <= 18;

schS.valid = blockCodeErrorCount == 0 && tailBitErrorCount == 0 && fieldConstraintsPassed;
schS.informationBits = informationBits;
schS.blockCodeErrorCount = blockCodeErrorCount;
schS.tailBitErrorCount = tailBitErrorCount;
schS.rcpcErrorCount = rcpcErrorCount;
schS.systemCode = fields.systemCode;
schS.syncPduType = fields.syncPduType;
schS.communicationType = fields.communicationType;
schS.abChannelUsage = fields.abChannelUsage;
schS.slotNumber = fields.slotNumber;
schS.frameNumber = fields.frameNumber;
schS.airInterfaceEncryptionState = fields.airInterfaceEncryptionState;
end

function fields = parseDmacSync(bits)
nextBit = 1;
[fields.systemCode, nextBit] = takeInteger(bits, nextBit, 4);
[fields.syncPduType, nextBit] = takeInteger(bits, nextBit, 2);
[fields.communicationType, nextBit] = takeInteger(bits, nextBit, 2);
nextBit = nextBit + 2;
[fields.abChannelUsage, nextBit] = takeInteger(bits, nextBit, 2);
[slotCode, nextBit] = takeInteger(bits, nextBit, 2);
[fields.frameNumber, nextBit] = takeInteger(bits, nextBit, 5);
[fields.airInterfaceEncryptionState, ~] = takeInteger(bits, nextBit, 2);
fields.slotNumber = slotCode + 1;
end

function [value, nextBit] = takeInteger(bits, firstBit, width)
value = 0;
for bit = logical(bits(firstBit:firstBit + width - 1).')
    value = 2 * value + double(bit);
end
nextBit = firstBit + width;
end
