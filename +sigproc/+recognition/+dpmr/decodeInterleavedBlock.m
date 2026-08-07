function block = decodeInterleavedBlock(receivedBits, informationBitCount, crcWidth)
%DECODEINTERLEAVEDBLOCK 解码一个dPMR交织、加扰和Hamming保护的数据块。
%
% receivedBits是同步后紧邻的空口bit列向量。informationBitCount只取
% 41（CCH）或72（MI/HI）；crcWidth分别为7或8 bit。

receivedBits = logical(receivedBits(:));
descrambledBits = xor(receivedBits, sigproc.recognition.dpmr.scramblingSequence(numel(receivedBits)));
blockCount = numel(descrambledBits) / 12;

% 空口按交织矩阵的行发送。接收端先按行写入，再按列读出，恢复连续
% 的12 bit Hamming码字；这种显式矩阵写法与协议表中的编号一致。
interleavingMatrix = reshape(descrambledBits, blockCount, 12).';
deinterleavedBits = interleavingMatrix(:);

decodedBits = false(blockCount * 8, 1);
correctedBitCount = 0;
hammingPassed = true;
for blockIndex = 1:blockCount
    firstCodewordBit = (blockIndex - 1) * 12 + 1;
    codewordBits = deinterleavedBits(firstCodewordBit:firstCodewordBit + 11);
    decodedCodeword = sigproc.recognition.dpmr.decodeHamming12_8(codewordBits);
    firstInformationBit = (blockIndex - 1) * 8 + 1;
    decodedBits(firstInformationBit:firstInformationBit + 7) = decodedCodeword.informationBits;
    correctedBitCount = correctedBitCount + decodedCodeword.correctedBitCount;
    hammingPassed = hammingPassed && decodedCodeword.valid;
end

informationBits = decodedBits(1:informationBitCount);
receivedCrcValue = bitsToInteger(decodedBits(informationBitCount + 1:informationBitCount + crcWidth));
if crcWidth == 7
    computedCrcValue = sigproc.recognition.dpmr.crc7(informationBits);
else
    computedCrcValue = sigproc.recognition.dpmr.crc8(informationBits);
end

block.valid = hammingPassed && receivedCrcValue == computedCrcValue;
block.informationBits = informationBits;
block.receivedCrcValue = receivedCrcValue;
block.computedCrcValue = computedCrcValue;
block.correctedBitCount = correctedBitCount;
block.hammingPassed = hammingPassed;
end

function value = bitsToInteger(bits)
value = 0;
for bit = logical(bits(:).')
    value = 2 * value + double(bit);
end
end
