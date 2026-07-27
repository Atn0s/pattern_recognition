function family = modulationFamily(iq, sampleRateHz)
%MODULATIONFAMILY 用差分相位先区分 4FSK 与 pi/4-DQPSK。
%
% 这里只在证据明显时排除另一类调制。模糊结果保留为 uncertain，
% 后续同步探针仍会运行，避免调制门控本身造成漏检。

maximumAnalysisSampleCount = round(0.25 * sampleRateHz);
analysisIq = double(iq(max(1, end - maximumAnalysisSampleCount + 1):end));
amplitude = abs(analysisIq);
activeAmplitudeThreshold = localQuantile(amplitude, 0.60);
activePairMask = amplitude(1:end - 1) >= activeAmplitudeThreshold & amplitude(2:end) >= activeAmplitudeThreshold;
differentialPhaseRad = angle(analysisIq(2:end) .* conj(analysisIq(1:end - 1)));
differentialPhaseRad = differentialPhaseRad(activePairMask);

family.name = 'uncertain';
family.confidence = 0;
family.phaseCenterRad = NaN;
family.phaseAbsQ75Rad = NaN;
family.phaseAbsQ90Rad = NaN;
family.phaseTailFractionAbove020 = NaN;
family.differentialFourthMoment = NaN;
family.activeAmplitudeThreshold = activeAmplitudeThreshold;
family.activePairCount = numel(differentialPhaseRad);
family.reason = 'insufficient_or_ambiguous_modulation_evidence';

if numel(differentialPhaseRad) < max(128, round(0.01 * numel(analysisIq)))
    return;
end

phaseCenterRad = angle(mean(exp(1j * differentialPhaseRad)));
phaseResidualRad = abs(angle(exp(1j * (differentialPhaseRad - phaseCenterRad))));

% 统一折算到 125 kS/s，使同一调制在 48、72 或 96 kS/s 输入下使用
% 相同阈值。这只是特征坐标换算，不改变原始 IQ。
phaseResidualAtReferenceRateRad = phaseResidualRad * sampleRateHz / 125e3;
phaseAbsQ75Rad = localQuantile(phaseResidualAtReferenceRateRad, 0.75);
phaseAbsQ90Rad = localQuantile(phaseResidualAtReferenceRateRad, 0.90);
phaseTailFraction = mean(phaseResidualAtReferenceRateRad > 0.20);
differentialFourthMoment = abs(mean(exp(1j * 4 * phaseResidualAtReferenceRateRad)));

family.phaseCenterRad = phaseCenterRad;
family.phaseAbsQ75Rad = phaseAbsQ75Rad;
family.phaseAbsQ90Rad = phaseAbsQ90Rad;
family.phaseTailFractionAbove020 = phaseTailFraction;
family.differentialFourthMoment = differentialFourthMoment;

if phaseAbsQ75Rad >= 0.16 && phaseTailFraction >= 0.18 && differentialFourthMoment >= 0.35
    family.name = 'pi4dqpsk';
    family.confidence = min(0.995, 0.90 + 0.30 * min(0.25, phaseAbsQ75Rad - 0.16) + 0.15 * min(0.30, phaseTailFraction - 0.18));
    family.reason = 'strong_pi4dqpsk_differential_phase_evidence';
elseif phaseAbsQ75Rad <= 0.13 && phaseTailFraction <= 0.08 && differentialFourthMoment >= 0.70
    family.name = 'fsk4';
    family.confidence = min(0.995, 0.90 + 0.30 * min(0.13, 0.13 - phaseAbsQ75Rad) + 0.20 * min(0.08, 0.08 - phaseTailFraction));
    family.reason = 'strong_4fsk_differential_phase_evidence';
end
end

function value = localQuantile(values, fraction)
values = sort(values(isfinite(values)));
if isempty(values)
    value = NaN;
    return;
end
index = max(1, min(numel(values), ceil(fraction * numel(values))));
value = values(index);
end
