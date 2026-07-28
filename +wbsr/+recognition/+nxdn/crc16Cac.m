function remainder = crc16Cac(informationAndCrcBits)
%CRC16CAC 计算NXDN CAC信息连同CRC后的余数，零表示校验通过。

registerValue = uint32(hex2dec('C3EE'));
polynomialValue = uint32(hex2dec('1021'));
for bit = logical(informationAndCrcBits(:).')
    registerValue = bitand(bitor(bitshift(registerValue, 1), uint32(bit)), uint32(hex2dec('1FFFF')));
    if bitand(registerValue, uint32(hex2dec('10000'))) ~= 0
        registerValue = bitxor(bitand(registerValue, uint32(65535)), polynomialValue);
    end
end
registerValue = bitxor(registerValue, uint32(65535));
remainder = double(bitand(registerValue, uint32(65535)));
end
