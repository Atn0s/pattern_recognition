function phaseBankResults = recognizeFsk4800PhaseBank(symbolViews, recognitionConfig)
%RECOGNIZEFSK4800PHASEBANK 在全部4.8 ksymbol/s整数相位上执行协议验证。
%
% symbolViews的每个元素对应48 kHz鉴频波形的一个0-based sample相位。
% 每种制式只返回一个首选结果，避免同一空口同步在相邻相位重复上报。
% phaseBankResults分别保存三种制式的首选结果、定时方法和搜索相位总数。

timingPhaseCount = numel(symbolViews);
firstSymbolView = symbolViews(1);
dmrResult = sigproc.recognition.dmr.recognize(firstSymbolView, recognitionConfig.dmr, recognitionConfig.fsk4800);
p25Result = sigproc.recognition.p25.recognize(firstSymbolView, recognitionConfig.p25, recognitionConfig.fsk4800);
nxdnResult = sigproc.recognition.nxdn.recognize(firstSymbolView, recognitionConfig.nxdn);
dmrResult = addTimingMetadata(dmrResult, firstSymbolView, timingPhaseCount);
p25Result = addTimingMetadata(p25Result, firstSymbolView, timingPhaseCount);
nxdnResult = addTimingMetadata(nxdnResult, firstSymbolView, timingPhaseCount);

for timingPhaseIndex = 2:timingPhaseCount
    symbolView = symbolViews(timingPhaseIndex);
    phaseDmrResult = sigproc.recognition.dmr.recognize(symbolView, recognitionConfig.dmr, recognitionConfig.fsk4800);
    phaseP25Result = sigproc.recognition.p25.recognize(symbolView, recognitionConfig.p25, recognitionConfig.fsk4800);
    phaseNxdnResult = sigproc.recognition.nxdn.recognize(symbolView, recognitionConfig.nxdn);
    phaseDmrResult = addTimingMetadata(phaseDmrResult, symbolView, timingPhaseCount);
    phaseP25Result = addTimingMetadata(phaseP25Result, symbolView, timingPhaseCount);
    phaseNxdnResult = addTimingMetadata(phaseNxdnResult, symbolView, timingPhaseCount);

    dmrResult = selectPreferredResult(dmrResult, phaseDmrResult);
    p25Result = selectPreferredResult(p25Result, phaseP25Result);
    nxdnResult = selectPreferredResult(nxdnResult, phaseNxdnResult);
end

phaseBankResults.dmr = dmrResult;
phaseBankResults.p25Phase1 = p25Result;
phaseBankResults.nxdn96 = nxdnResult;
phaseBankResults.timingRecoveryMethod = 'fixed_integer_phase_bank';
phaseBankResults.timingPhaseCount = timingPhaseCount;
end

function result = addTimingMetadata(result, symbolView, timingPhaseCount)
result.protocolParameters.timingRecoveryMethod = 'fixed_integer_phase_bank';
result.protocolParameters.timingPhaseDiscriminatorSamples = symbolView.timingPhaseDiscriminatorSamples;
result.protocolParameters.timingPhaseSec = symbolView.timingPhaseSec;
result.protocolParameters.timingPhaseCount = timingPhaseCount;
result.protocolParameters.discriminatorSampleRateHz = symbolView.discriminatorSampleRateHz;
end

function selectedResult = selectPreferredResult(selectedResult, candidateResult)
if candidateResult.validationPassed && ~selectedResult.validationPassed
    selectedResult = candidateResult;
    return;
end
if ~candidateResult.validationPassed && selectedResult.validationPassed
    return;
end

if ~candidateResult.validationPassed
    if candidateResult.syncCandidateCount > selectedResult.syncCandidateCount
        selectedResult = candidateResult;
    end
    return;
end

% 两个相位都通过协议校验时，硬同步和受保护字段的离散误码优先于
% 软相关；时间及相位只负责让完全相同的证据得到确定结果。
selectedRank = [selectedResult.syncBitErrors, selectedResult.validationErrorCount, ...
    -selectedResult.syncScore, selectedResult.syncTimeSec, ...
    selectedResult.protocolParameters.timingPhaseDiscriminatorSamples];
candidateRank = [candidateResult.syncBitErrors, candidateResult.validationErrorCount, ...
    -candidateResult.syncScore, candidateResult.syncTimeSec, ...
    candidateResult.protocolParameters.timingPhaseDiscriminatorSamples];
[~, order] = sortrows([selectedRank; candidateRank], 1:numel(selectedRank));
if order(1) == 2
    selectedResult = candidateResult;
end
end
