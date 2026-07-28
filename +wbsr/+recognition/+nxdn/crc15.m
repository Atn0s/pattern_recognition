function value = crc15(informationBits)
%CRC15 计算NXDN UDCH/FACCH2使用的CRC15。

registerBits = true(1, 15);
for informationBit = logical(informationBits(:).')
    feedbackBit = xor(informationBit, registerBits(1));
    registerBits = [xor(feedbackBit, registerBits(2)), registerBits(3), registerBits(4), ...
        xor(feedbackBit, registerBits(5)), xor(feedbackBit, registerBits(6)), registerBits(7), ...
        registerBits(8), xor(feedbackBit, registerBits(9)), xor(feedbackBit, registerBits(10)), ...
        registerBits(11), registerBits(12), registerBits(13), xor(feedbackBit, registerBits(14)), ...
        registerBits(15), feedbackBit];
end
value = bitsToInteger(registerBits);
end

function value = bitsToInteger(bits)
value = 0;
for bit = logical(bits(:).')
    value = 2 * value + double(bit);
end
end
