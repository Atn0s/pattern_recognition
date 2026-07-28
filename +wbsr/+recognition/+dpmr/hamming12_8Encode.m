function codewordBits = hamming12_8Encode(informationBits)
%HAMMING12_8ENCODE 使用dPMR规定的systematic shortened Hamming码。
%
% informationBits包含8个高位在前的信息bit；输出为8个信息bit后接
% 4个parity bit。该编码器同时作为解码器码字表和测试Golden Reference。

generatorMatrix = [
    1 0 0 0 0 0 0 0 1 1 1 0
    0 1 0 0 0 0 0 0 0 1 1 1
    0 0 1 0 0 0 0 0 1 0 1 0
    0 0 0 1 0 0 0 0 0 1 0 1
    0 0 0 0 1 0 0 0 1 0 1 1
    0 0 0 0 0 1 0 0 1 1 0 0
    0 0 0 0 0 0 1 0 0 1 1 0
    0 0 0 0 0 0 0 1 0 0 1 1
];
codewordBits = mod(double(informationBits(:).') * generatorMatrix, 2) ~= 0;
codewordBits = codewordBits(:);
end
