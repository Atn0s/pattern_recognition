function lich = decodeLich(descrambledLichDibits)
%DECODELICH 解码8个NXDN LICH dibit并验证偶校验和固定LSB。
%
% 每个LICH信息bit被映射为01或11，因此dibit的MSB承载7 bit控制值
% 及1 bit偶校验，LSB应恒为1。允许一个LSB错误，但不纠正控制bit。

lichDibits = uint8(descrambledLichDibits(:));
informationAndParityBits = bitget(lichDibits, 2) ~= 0;
fixedLowBits = bitget(lichDibits, 1) ~= 0;
receivedParity = informationAndParityBits(8);
computedParity = mod(sum(double(informationAndParityBits(1:4))), 2) ~= 0;

lich.valid = receivedParity == computedParity && nnz(fixedLowBits) >= 7;
lich.value = bitsToInteger(informationAndParityBits(1:7));
lich.informationBits = informationAndParityBits(1:7);
lich.receivedParity = receivedParity;
lich.computedParity = computedParity;
lich.fixedLowBitErrorCount = 8 - nnz(fixedLowBits);
end

function value = bitsToInteger(bits)
value = 0;
for bit = logical(bits(:).')
    value = 2 * value + double(bit);
end
end
