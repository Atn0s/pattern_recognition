function value = crc6(informationBits)
%CRC6 计算NXDN SACCH使用的CRC6。

registerBits = true(1, 6);
for informationBit = logical(informationBits(:).')
    feedbackBit = xor(informationBit, registerBits(1));
    registerBits = [xor(feedbackBit, registerBits(2)), registerBits(3), registerBits(4), ...
        xor(feedbackBit, registerBits(5)), xor(feedbackBit, registerBits(6)), feedbackBit];
end
value = bitsToInteger(registerBits);
end

function value = bitsToInteger(bits)
value = 0;
for bit = logical(bits(:).')
    value = 2 * value + double(bit);
end
end
