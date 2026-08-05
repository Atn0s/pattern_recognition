function [decisionBits, phaseOffsetRad, meanDecisionDistanceRad] = mapDifferentialPhaseToBits(differentialPhaseRad, transitionAmplitude, variantName)
%MAPDIFFERENTIALPHASETOBITS 将相邻 symbol 的差分相位硬判决为 TETRA bit。
%
% differentialPhaseRad 和 transitionAmplitude 均为 S×1，S 是相邻
% recovered symbol transition 数。variantName 描述 I/Q 共轭和 dibit
% 位序假设。decisionBits 为 2S×1 logical，两个连续元素组成一个 dibit。

if startsWith(variantName, 'CONJUGATE')
    observedPhaseRad = -double(differentialPhaseRad(:));
else
    observedPhaseRad = double(differentialPhaseRad(:));
end
transitionAmplitude = double(transitionAmplitude(:));

% π/4-DQPSK 四个理想差分相位的四次方都位于负实轴。四次方均值
% 可以在未知业务内容下估计公共相位偏差，同时消除四种 symbol 数据。
weights = transitionAmplitude .^ 2;
weightedPhasor = sum(weights .* exp(1j * 4 * observedPhaseRad));
phaseOffsetRad = wrapToPi(angle(weightedPhasor) - pi) / 4;

correctedPhaseRad = wrapToPi(observedPhaseRad - phaseOffsetRad);
phaseCentersRad = [-3; -1; 1; 3] * pi / 4;
phaseDistanceRad = abs(wrapToPi(correctedPhaseRad - phaseCentersRad.'));
[minimumDistanceRad, centerIndex] = min(phaseDistanceRad, [], 2);

% Osmocom float_to_bits 的 TETRA 映射：-3,-1,+1,+3 个 π/4 分别对应
% 11、10、00、01。输出保持空口 bit 的时间顺序。
bitPairs = logical([1 1; 1 0; 0 0; 0 1]);
bitPairs = bitPairs(centerIndex, :);
if endsWith(variantName, 'SWAP_BITS')
    bitPairs = bitPairs(:, [2 1]);
end

decisionBits = reshape(bitPairs.', [], 1);
meanDecisionDistanceRad = mean(minimumDistanceRad);
end
