function parityBits = blockCodeParity(informationBits)
%BLOCKCODEPARITY 计算DMO SCH/S使用的16 bit循环块码校验。

informationBits = logical(informationBits(:).');
informationBitCount = numel(informationBits);
divisionBits = [informationBits, false(1, 16)];
divisionBits(1:16) = ~divisionBits(1:16);
generatorBits = false(1, 17);
generatorBits([1 5 12 17]) = true;

for bitIndex = 1:informationBitCount
    if divisionBits(bitIndex)
        divisionBits(bitIndex:bitIndex + 16) = xor(divisionBits(bitIndex:bitIndex + 16), generatorBits);
    end
end
parityBits = ~divisionBits(informationBitCount + 1:informationBitCount + 16).';
end
