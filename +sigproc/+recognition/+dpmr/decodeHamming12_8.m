function decoded = decodeHamming12_8(receivedBits)
%DECODEHAMMING12_8 最近码字解码一个dPMR shortened Hamming块。
%
% 码字只有256种。预先建立完整表后按Hamming距离选最近项，使协议
% bit顺序直接可见，并明确拒绝超过单bit纠错能力的块。

persistent informationTable codewordTable
if isempty(codewordTable)
    informationTable = false(256, 8);
    codewordTable = false(256, 12);
    for informationValue = 0:255
        informationBits = bitget(uint8(informationValue), 8:-1:1) ~= 0;
        informationTable(informationValue + 1, :) = informationBits;
        codewordTable(informationValue + 1, :) = sigproc.recognition.dpmr.hamming12_8Encode(informationBits);
    end
end

bitErrorsByCodeword = sum(codewordTable ~= receivedBits(:).', 2);
[correctedBitCount, bestIndex] = min(bitErrorsByCodeword);
decoded.valid = correctedBitCount <= 1;
decoded.informationBits = informationTable(bestIndex, :).';
decoded.correctedCodewordBits = codewordTable(bestIndex, :).';
decoded.correctedBitCount = correctedBitCount;
end
