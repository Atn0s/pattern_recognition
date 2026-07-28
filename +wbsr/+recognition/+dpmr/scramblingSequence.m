function sequence = scramblingSequence(bitCount)
%SCRAMBLINGSEQUENCE 生成dPMR的X^9+X^5+1逐bit扰码序列。
%
% 每个受保护块都从9个全1状态重新开始。sequence与空口bit异或即可
% 完成加扰或解扰。

registerBits = true(1, 9);
sequence = false(bitCount, 1);
for bitIndex = 1:bitCount
    sequence(bitIndex) = registerBits(1);
    feedbackBit = xor(registerBits(5), registerBits(1));
    registerBits = [registerBits(2:9), feedbackBit];
end
end
