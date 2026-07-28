function value = crc8(informationBits)
%CRC8 计算dPMR MI/HI使用的X^8+X^2+X+1校验值。

registerValue = uint16(0);
polynomialValue = uint16(7);
for informationBit = logical(informationBits(:).')
    feedbackBit = xor(bitget(registerValue, 8) ~= 0, informationBit);
    registerValue = bitand(bitshift(registerValue, 1), uint16(255));
    if feedbackBit
        registerValue = bitxor(registerValue, polynomialValue);
    end
end
value = double(registerValue);
end
