function hardDecision = recoverHardBits(channelizedSignal, frequencyOffsetHz, receiverConfig)
%RECOVERHARDBITS 从单信道复数 IQ 恢复 TMO 下行 hard bits。
%
% channelizedSignal.iq 是 N×1 complex single；sourceSampleStart/End 是
% 原始 source 的零基半开 sample 范围。frequencyOffsetHz 是相对该 IQ
% 直流位置的残余载频。返回 bits 是 B×1 logical，不执行 burst/FEC/MAC。

protocol = sigproc.recognition.tetra_tmo.protocol();
inputIq = channelizedSignal.iq(:);
inputSampleRateHz = channelizedSignal.sampleRateHz;
[resampleUp, resampleDown] = rat(protocol.frontendSampleRateHz / inputSampleRateHz, 1e-12);

% R2022b resample 只接受 double。重采样后立即回到 complex single，
% 与主线 IQ 类型一致并限制长录音的内存占用。
frontendIq = complex(single(resample(double(inputIq), resampleUp, resampleDown)));
frontendSampleIndex = single((0:numel(frontendIq) - 1).');
frequencyRotation = exp(-1j * 2 * single(pi) * single(frequencyOffsetHz) * ...
    frontendSampleIndex / single(protocol.frontendSampleRateHz));
frequencyCorrectedIq = frontendIq .* frequencyRotation;

matchedFilter = single(rcosdesign(receiverConfig.rrcRollOff, receiverConfig.rrcSpanSymbols, ...
    protocol.frontendSamplesPerSymbol, 'sqrt'));
matchedIq = filter(matchedFilter, 1, frequencyCorrectedIq);

% Gardner 定时不依赖未知业务 bit，适合离线 TMO Golden Reference。
% 后续流式迁移必须保留该对象的环路、插值和滤波状态。
symbolSynchronizer = comm.SymbolSynchronizer( ...
    'Modulation', 'PAM/PSK/QAM', ...
    'TimingErrorDetector', 'Gardner (non-data-aided)', ...
    'SamplesPerSymbol', protocol.frontendSamplesPerSymbol, ...
    'DampingFactor', receiverConfig.symbolTiming.dampingFactor, ...
    'NormalizedLoopBandwidth', receiverConfig.symbolTiming.normalizedLoopBandwidth, ...
    'DetectorGain', receiverConfig.symbolTiming.detectorGain);
recoveredSymbols = symbolSynchronizer(matchedIq);

differentialPhaseRad = angle(recoveredSymbols(2:end) .* conj(recoveredSymbols(1:end - 1)));
transitionAmplitude = min(abs(recoveredSymbols(2:end)), abs(recoveredSymbols(1:end - 1)));

% TMO 后级只接受一种固定空口映射。同步与 normal training sequence
% 在这里选择映射，避免协议层同时维护四份完整 hard-bit 流。
variantNames = {'STANDARD', 'CONJUGATE', 'SWAP_BITS', 'CONJUGATE_SWAP'};
variantCount = numel(variantNames);
decisionBitsByVariant = cell(variantCount, 1);
variantReports = repmat(emptyVariantReport(), variantCount, 1);
for variantIndex = 1:variantCount
    variantName = variantNames{variantIndex};
    [decisionBits, phaseOffsetRad, meanDecisionDistanceRad] = ...
        sigproc.recognition.tetra_tmo.mapDifferentialPhaseToBits(differentialPhaseRad, transitionAmplitude, variantName);
    trainingReport = sigproc.recognition.tetra_tmo.scoreTrainingSequences(decisionBits, receiverConfig.maximumTrainingBitErrors);

    decisionBitsByVariant{variantIndex} = decisionBits;
    variantReports(variantIndex).name = variantName;
    variantReports(variantIndex).phaseOffsetRad = phaseOffsetRad;
    variantReports(variantIndex).meanDecisionDistanceRad = meanDecisionDistanceRad;
    variantReports(variantIndex).training = trainingReport;
end

selectedVariantIndex = selectVariant(variantReports);
selectedVariantReport = variantReports(selectedVariantIndex);
selectedBits = decisionBitsByVariant{selectedVariantIndex};

hardDecision = sigproc.recognition.tetra_tmo.emptyHardDecision();
hardDecision.status = 'unverified';
if selectedVariantReport.training.sync.exactMatchCount > 0
    hardDecision.status = 'verified';
end
hardDecision.bits = selectedBits;
hardDecision.bitEnd = uint64(numel(selectedBits));
hardDecision.bitCount = uint64(numel(selectedBits));
hardDecision.decisionSymbolEnd = uint64(numel(differentialPhaseRad));
hardDecision.decisionSymbolCount = uint64(numel(differentialPhaseRad));
hardDecision.sourceSampleStart = channelizedSignal.sourceSampleStart;
hardDecision.sourceSampleEnd = channelizedSignal.sourceSampleEnd;
hardDecision.inputSampleRateHz = inputSampleRateHz;
hardDecision.frontendSampleRateHz = protocol.frontendSampleRateHz;
hardDecision.symbolRateHz = protocol.symbolRateHz;
hardDecision.bitRateHz = protocol.bitRateHz;
hardDecision.frequencyOffsetHz = frequencyOffsetHz;
hardDecision.variant = selectedVariantReport.name;
hardDecision.phaseOffsetRad = selectedVariantReport.phaseOffsetRad;
hardDecision.meanDecisionDistanceRad = selectedVariantReport.meanDecisionDistanceRad;
hardDecision.training = selectedVariantReport.training;
hardDecision.variantReports = variantReports;
end

function selectedVariantIndex = selectVariant(variantReports)
variantCount = numel(variantReports);
variantRank = zeros(variantCount, 4);
for variantIndex = 1:variantCount
    training = variantReports(variantIndex).training;
    variantRank(variantIndex, :) = [training.sync.minimumBitErrors, -training.sync.exactMatchCount, ...
        -training.normalExactMatchCount, variantIndex];
end
[~, order] = sortrows(variantRank, [1 2 3 4]);
selectedVariantIndex = order(1);
end

function report = emptyVariantReport()
report.name = '';
report.phaseOffsetRad = NaN;
report.meanDecisionDistanceRad = NaN;
report.training = struct();
end
