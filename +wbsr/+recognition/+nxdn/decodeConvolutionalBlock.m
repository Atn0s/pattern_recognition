function decoded = decodeConvolutionalBlock(interleavedBits, rowCount, depth, puncturePattern)
%DECODECONVOLUTIONALBLOCK 逆交织并用NXDN K=5卷积码恢复信息序列。
%
% interleavedBits是空口物理bit；rowCount×depth给出协议矩阵尺寸。
% puncturePattern中true表示母码bit被发送。输出errorCount是恢复码字
% 与收到的非打孔bit之间的距离，用于结果诊断而非协议CRC替代物。

interleavedBits = logical(interleavedBits(:));
interleavingMatrix = reshape(interleavedBits, depth, rowCount).';
puncturedBits = interleavingMatrix(:);

trellis = poly2trellis(5, [23 35]);
decodedBits = vitdec(puncturedBits, trellis, 20, 'term', 'hard', puncturePattern);
decodedBits = logical(decodedBits(:));

reencodedMotherBits = convenc(decodedBits.', trellis).';
repeatedPuncturePattern = repmat(logical(puncturePattern(:)), ceil(numel(reencodedMotherBits) / numel(puncturePattern)), 1);
repeatedPuncturePattern = repeatedPuncturePattern(1:numel(reencodedMotherBits));
reencodedPuncturedBits = reencodedMotherBits(repeatedPuncturePattern);

decoded.bits = decodedBits;
decoded.errorCount = nnz(reencodedPuncturedBits ~= puncturedBits);
end
