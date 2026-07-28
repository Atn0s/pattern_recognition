function value = crc7(informationBits)
%CRC7 计算dPMR CCH/END使用的X^7+X^3+1校验值。

registerValue = uint8(0);
polynomialValue = uint8(9);
for informationBit = logical(informationBits(:).')
    feedbackBit = xor(bitget(registerValue, 7) ~= 0, informationBit);
    registerValue = bitand(bitshift(registerValue, 1), uint8(127));
    if feedbackBit
        registerValue = bitxor(registerValue, polynomialValue);
    end
end
value = double(registerValue);
end
