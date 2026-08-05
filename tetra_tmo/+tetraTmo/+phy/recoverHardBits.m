function hardDecision = recoverHardBits(channelizedSignal, receiverConfig)
%RECOVERHARDBITS 从单信道复数 IQ 恢复 TMO 下行硬判决 bit。
%
% channelizedSignal 沿用主线结构，其中 iq 是 N×1 complex single，
% sourceSampleStart/End 是原始 source 的零基半开 sample 范围。返回的
% hardDecision.bits 是 B×1 logical，不包含 burst/FEC/MAC 处理。

inputIq = channelizedSignal.iq(:);
inputSampleRateHz = channelizedSignal.sampleRateHz;
[resampleUp, resampleDown] = rat(receiverConfig.frontendSampleRateHz / inputSampleRateHz, 1e-12);

% R2022b resample 只接受 double。重采样后立即回到 complex single，
% 与主线 IQ 类型一致并限制长录音的内存占用。
frontendIq = complex(single(resample(double(inputIq), resampleUp, resampleDown)));
frontendSampleIndex = single((0:numel(frontendIq) - 1).');
frequencyRotation = exp(-1j * 2 * single(pi) * single(receiverConfig.frequencyOffsetHz) * ...
    frontendSampleIndex / single(receiverConfig.frontendSampleRateHz));
frequencyCorrectedIq = frontendIq .* frequencyRotation;

matchedFilter = single(rcosdesign(receiverConfig.rrcRollOff, receiverConfig.rrcSpanSymbols, ...
    receiverConfig.frontendSamplesPerSymbol, 'sqrt'));
matchedIq = filter(matchedFilter, 1, frequencyCorrectedIq);

% Gardner 定时不依赖未知业务 bit，适合先建立真实 TMO 录音的离线
% Golden Reference。流式迁移时需要保留该对象对应的环路和插值状态。
symbolSynchronizer = comm.SymbolSynchronizer( ...
    'Modulation', 'PAM/PSK/QAM', ...
    'TimingErrorDetector', 'Gardner (non-data-aided)', ...
    'SamplesPerSymbol', receiverConfig.frontendSamplesPerSymbol, ...
    'DampingFactor', receiverConfig.symbolTiming.dampingFactor, ...
    'NormalizedLoopBandwidth', receiverConfig.symbolTiming.normalizedLoopBandwidth, ...
    'DetectorGain', receiverConfig.symbolTiming.detectorGain);
recoveredSymbols = symbolSynchronizer(matchedIq);

differentialPhaseRad = angle(recoveredSymbols(2:end) .* conj(recoveredSymbols(1:end - 1)));
transitionAmplitude = min(abs(recoveredSymbols(2:end)), abs(recoveredSymbols(1:end - 1)));

% TMO 后级只接受一种固定空口映射。这里利用同步训练序列选择映射，
% 而不是把四份候选都交给协议层并扩大后续状态空间。
variantNames = {'STANDARD', 'CONJUGATE', 'SWAP_BITS', 'CONJUGATE_SWAP'};
variantCount = numel(variantNames);
decisionBitsByVariant = cell(variantCount, 1);
variantReports = repmat(emptyVariantReport(), variantCount, 1);
for variantIndex = 1:variantCount
    variantName = variantNames{variantIndex};
    [decisionBits, phaseOffsetRad, meanDecisionDistanceRad] = tetraTmo.phy.mapDifferentialPhaseToBits( ...
        differentialPhaseRad, transitionAmplitude, variantName);
    trainingReport = tetraTmo.phy.scoreTrainingSequences(decisionBits, receiverConfig.maximumTrainingBitErrors);

    decisionBitsByVariant{variantIndex} = decisionBits;
    variantReports(variantIndex).name = variantName;
    variantReports(variantIndex).phaseOffsetRad = phaseOffsetRad;
    variantReports(variantIndex).meanDecisionDistanceRad = meanDecisionDistanceRad;
    variantReports(variantIndex).training = trainingReport;
end

selectedVariantIndex = selectVariant(variantReports);
selectedVariantReport = variantReports(selectedVariantIndex);
selectedBits = decisionBitsByVariant{selectedVariantIndex};

hardDecision.status = 'unverified';
if selectedVariantReport.training.sync.exactMatchCount > 0
    hardDecision.status = 'verified';
end
hardDecision.bits = selectedBits;
hardDecision.bitStart = uint64(0);
hardDecision.bitEnd = uint64(numel(selectedBits));
hardDecision.bitCount = uint64(numel(selectedBits));
hardDecision.decisionSymbolStart = uint64(0);
hardDecision.decisionSymbolEnd = uint64(numel(differentialPhaseRad));
hardDecision.decisionSymbolCount = uint64(numel(differentialPhaseRad));
hardDecision.sourceSampleStart = channelizedSignal.sourceSampleStart;
hardDecision.sourceSampleEnd = channelizedSignal.sourceSampleEnd;
hardDecision.inputSampleRateHz = inputSampleRateHz;
hardDecision.frontendSampleRateHz = receiverConfig.frontendSampleRateHz;
hardDecision.symbolRateHz = receiverConfig.symbolRateHz;
hardDecision.bitRateHz = receiverConfig.symbolRateHz * receiverConfig.bitsPerSymbol;
hardDecision.frequencyOffsetHz = receiverConfig.frequencyOffsetHz;
hardDecision.variant = selectedVariantReport.name;
hardDecision.phaseOffsetRad = selectedVariantReport.phaseOffsetRad;
hardDecision.meanDecisionDistanceRad = selectedVariantReport.meanDecisionDistanceRad;
hardDecision.training = selectedVariantReport.training;
hardDecision.variantReports = variantReports;
hardDecision.internalFormat = 'logical_column_one_bit_per_element';
hardDecision.externalFormat = 'uint8_one_bit_per_byte';
end

function selectedVariantIndex = selectVariant(variantReports)
variantCount = numel(variantReports);
rank = zeros(variantCount, 4);
for variantIndex = 1:variantCount
    training = variantReports(variantIndex).training;
    rank(variantIndex, :) = [training.sync.minimumBitErrors, -training.sync.exactMatchCount, ...
        -training.normalExactMatchCount, variantIndex];
end
[~, order] = sortrows(rank, [1 2 3 4]);
selectedVariantIndex = order(1);
end

function report = emptyVariantReport()
report.name = '';
report.phaseOffsetRad = NaN;
report.meanDecisionDistanceRad = NaN;
report.training = struct();
end
