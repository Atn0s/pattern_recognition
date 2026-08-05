function sequences = trainingSequences()
%TRAININGSEQUENCES 返回 TMO 连续下行突发使用的空口训练序列。
%
% 每个字段都是按空口传输顺序排列的 logical 列向量。sync 有 38 bit，
% normal1/2/3 各有 22 bit；normal sequence 只用于选择硬判决映射。

sequences.sync = logical([ ...
    1 1 0 0 0 0 0 1 1 0 0 1 1 1 0 0 1 1 1 0 1 0 0 1 1 1 0 0 0 0 0 1 1 0 0 1 1 1]).';
sequences.normal1 = logical([1 1 0 1 0 0 0 0 1 1 1 0 1 0 0 1 1 1 0 1 0 0]).';
sequences.normal2 = logical([0 1 1 1 1 0 1 0 0 1 0 0 0 0 1 1 0 1 1 1 1 0]).';
sequences.normal3 = logical([1 0 1 1 0 1 1 1 0 0 0 0 0 1 1 0 1 0 1 1 0 1]).';
end
