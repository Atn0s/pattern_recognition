function ending = decodeEndBlock(receivedBits)
%DECODEENDBLOCK 解码FS3后重复发送的72 bit END保护块。
%
% END的36 bit Hamming编码结果被完整重复一次。两份都通过CRC7且恢复
% 为相同的17 bit信息时才确认，避免短FS3同步在随机数据中的碰撞。

descrambledBits = xor(logical(receivedBits(:)), sigproc.recognition.dpmr.scramblingSequence(72));
firstCopy = decodeCopy(descrambledBits(1:36));
secondCopy = decodeCopy(descrambledBits(37:72));

ending.valid = firstCopy.valid && secondCopy.valid && isequal(firstCopy.informationBits, secondCopy.informationBits);
ending.informationBits = firstCopy.informationBits;
ending.endType = bitsToInteger(firstCopy.informationBits(1:3));
ending.correctedBitCount = firstCopy.correctedBitCount + secondCopy.correctedBitCount;
ending.repeatedBitDifferenceCount = nnz(descrambledBits(1:36) ~= descrambledBits(37:72));
ending.firstCopyPassed = firstCopy.valid;
ending.secondCopyPassed = secondCopy.valid;
end

function copy = decodeCopy(encodedBits)
decodedBits = false(24, 1);
correctedBitCount = 0;
hammingPassed = true;
for blockIndex = 1:3
    firstCodewordBit = (blockIndex - 1) * 12 + 1;
    decodedCodeword = sigproc.recognition.dpmr.decodeHamming12_8(encodedBits(firstCodewordBit:firstCodewordBit + 11));
    firstInformationBit = (blockIndex - 1) * 8 + 1;
    decodedBits(firstInformationBit:firstInformationBit + 7) = decodedCodeword.informationBits;
    correctedBitCount = correctedBitCount + decodedCodeword.correctedBitCount;
    hammingPassed = hammingPassed && decodedCodeword.valid;
end

informationBits = decodedBits(1:17);
receivedCrcValue = bitsToInteger(decodedBits(18:24));
copy.valid = hammingPassed && receivedCrcValue == sigproc.recognition.dpmr.crc7(informationBits);
copy.informationBits = informationBits;
copy.correctedBitCount = correctedBitCount;
end

function value = bitsToInteger(bits)
value = 0;
for bit = logical(bits(:).')
    value = 2 * value + double(bit);
end
end
