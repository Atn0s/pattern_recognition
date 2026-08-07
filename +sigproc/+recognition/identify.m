function [identification, tetraTmoHardDecision] = identify(channelizedSignal, recognitionConfig)
%IDENTIFYCHANNELIZEDSIGNAL 细化参数并执行六种空口模式协议验证器。
%
% channelizedSignal.iq是Direct DDC输出的完整时长复数IQ。DMR、P25
% Phase 1和NXDN96共用4.8 ksymbol/s固定相位组；dPMR使用独立的
% 2.4 ksymbol/s支路；TETRA DMO和TMO分别验证各自同步突发。仅当
% TMO被唯一确认时，第二输出才保留可直接交付后端的完整hard bits。

identification = emptyIdentification();
tetraTmoHardDecision = sigproc.recognition.tetra_tmo.emptyHardDecision();
identification.candidateRank = channelizedSignal.candidateRank;
identification.candidatePowerAboveFloorDb = channelizedSignal.candidatePowerAboveFloorDb;
identification.coarseCenterRfFrequencyHz = channelizedSignal.centerRfFrequencyHz;
identification.coarseEstimatedBandwidthHz = channelizedSignal.estimatedBandwidthHz;

if isempty(channelizedSignal.iq)
    identification.status = 'unknown';
    identification.reason = 'empty_channelized_signal';
    return;
end

% Direct DDC 使用宽带 PSD 的粗中心。这里在候选通带内重新估计信号质心，
% 为后续同步搜索和 DSD 鉴频提供更准确的残余频偏。
searchHalfWidthHz = min(18e3, 0.45 * channelizedSignal.channelBandwidthHz);
channelEstimate = sigproc.recognition.estimateChannelParameters(channelizedSignal.iq, channelizedSignal.sampleRateHz, ...
    searchHalfWidthHz, recognitionConfig.channelEstimate.frameOverlapRatio);

identification.refinedEstimatedBandwidthHz = channelEstimate.estimatedBandwidthHz;
identification.residualFrequencyOffsetHz = channelEstimate.centerFrequencyOffsetHz;
identification.estimatedCarrierRfFrequencyHz = channelizedSignal.centerRfFrequencyHz + channelEstimate.centerFrequencyOffsetHz;
identification.channelizedSampleStart = uint64(0);
identification.channelizedSampleEnd = uint64(numel(channelizedSignal.iq));
identification.analysisStartSec = 0;
identification.analysisEndSec = numel(channelizedSignal.iq) / channelizedSignal.sampleRateHz;

fsk4800Config = recognitionConfig.fsk4800;
symbolViews = sigproc.recognition.fsk4800SymbolViews(channelizedSignal.iq, channelizedSignal.sampleRateHz, ...
    channelEstimate.centerFrequencyOffsetHz, fsk4800Config.frontendLowpassCutoffHz);
phaseBankResults = sigproc.recognition.recognizeFsk4800PhaseBank(symbolViews, recognitionConfig);
dmrResult = phaseBankResults.dmr;
p25Result = phaseBankResults.p25Phase1;
nxdnResult = phaseBankResults.nxdn96;

fsk2400Config = recognitionConfig.fsk2400;
dpmrSymbolView = sigproc.recognition.fsk2400SymbolView(channelizedSignal.iq, channelizedSignal.sampleRateHz, ...
    channelEstimate.centerFrequencyOffsetHz, fsk2400Config.frontendLowpassCutoffHz, fsk2400Config.timingReferenceOuterDeviationHz);
dpmrResult = sigproc.recognition.dpmr.recognize(dpmrSymbolView, recognitionConfig.dpmr, fsk2400Config);

tetraDmoResult = sigproc.recognition.tetra_dmo.recognize(channelizedSignal.iq, channelizedSignal.sampleRateHz, ...
    channelEstimate.centerFrequencyOffsetHz, recognitionConfig.tetra);

% TMO 的差分相位映射会从整段 symbol 自行估计公共相位偏置，因此无需先用
% 调制信号 PSD 质心旋转 IQ。真实语音回归表明，将该质心当作精确载频会翻转
% 临界 hard bit；零 Hz 表示本支路未额外施加 NCO 修正，载频质心仍保留在
% identification 中作为 RF 元数据。
tetraTmoHardDecisionFrequencyOffsetHz = 0;
[tetraTmoResult, candidateTetraTmoHardDecision] = sigproc.recognition.tetra_tmo.recognize(channelizedSignal, ...
    tetraTmoHardDecisionFrequencyOffsetHz, recognitionConfig.tetraTmo);

dmrConfirmed = dmrResult.validationPassed;
p25Confirmed = p25Result.validationPassed;
nxdnConfirmed = nxdnResult.validationPassed;
dpmrConfirmed = dpmrResult.validationPassed;
tetraDmoConfirmed = tetraDmoResult.validationPassed;
tetraTmoConfirmed = tetraTmoResult.validationPassed;
confirmedCount = nnz([dmrConfirmed, p25Confirmed, nxdnConfirmed, dpmrConfirmed, tetraDmoConfirmed, tetraTmoConfirmed]);

if confirmedCount == 1 && dmrConfirmed
    identification = applyProtocolResult(identification, dmrResult);
elseif confirmedCount == 1 && p25Confirmed
    identification = applyProtocolResult(identification, p25Result);
elseif confirmedCount == 1 && nxdnConfirmed
    identification = applyProtocolResult(identification, nxdnResult);
elseif confirmedCount == 1 && dpmrConfirmed
    identification = applyProtocolResult(identification, dpmrResult);
elseif confirmedCount == 1 && tetraDmoConfirmed
    identification = applyProtocolResult(identification, tetraDmoResult);
elseif confirmedCount == 1 && tetraTmoConfirmed
    identification = applyProtocolResult(identification, tetraTmoResult);
    tetraTmoHardDecision = candidateTetraTmoHardDecision;
elseif confirmedCount > 1
    confirmedStandards = cell(0, 1);
    if dmrConfirmed
        confirmedStandards{end + 1, 1} = 'DMR';
    end
    if p25Confirmed
        confirmedStandards{end + 1, 1} = 'P25_PHASE1';
    end
    if nxdnConfirmed
        confirmedStandards{end + 1, 1} = 'NXDN96';
    end
    if dpmrConfirmed
        confirmedStandards{end + 1, 1} = 'dPMR';
    end
    if tetraDmoConfirmed
        confirmedStandards{end + 1, 1} = 'TETRA_DMO';
    end
    if tetraTmoConfirmed
        confirmedStandards{end + 1, 1} = 'TETRA_TMO';
    end
    identification.status = 'ambiguous';
    identification.standard = 'AMBIGUOUS';
    identification.recognitionImplemented = true;
    identification.protocolParameters.confirmedStandards = confirmedStandards;
    identification.reason = 'multiple_protocol_validations_passed';
else
    identification.recognitionImplemented = true;
    identification.protocolParameters.dmrReason = dmrResult.reason;
    identification.protocolParameters.p25Phase1Reason = p25Result.reason;
    identification.protocolParameters.nxdn96Reason = nxdnResult.reason;
    identification.protocolParameters.dpmrReason = dpmrResult.reason;
    identification.protocolParameters.tetraDmoReason = tetraDmoResult.reason;
    identification.protocolParameters.tetraTmoReason = tetraTmoResult.reason;
    identification.protocolParameters.fsk4800TimingRecoveryMethod = phaseBankResults.timingRecoveryMethod;
    identification.protocolParameters.fsk4800TimingPhaseCount = phaseBankResults.timingPhaseCount;
    identification.reason = 'no_protocol_validation';
end

if isfinite(identification.syncTimeSec)
    identification.syncChannelizedSample = uint64(round(identification.syncTimeSec * channelizedSignal.sampleRateHz));
    identification.syncSampleKnown = false;
end
end

function identification = applyProtocolResult(identification, protocolResult)
identification.status = protocolResult.status;
identification.standard = protocolResult.standard;
identification.recognitionImplemented = protocolResult.recognitionImplemented;
identification.validationPassed = protocolResult.validationPassed;
identification.trafficType = protocolResult.trafficType;
identification.syncType = protocolResult.syncType;
identification.syncScore = protocolResult.syncScore;
identification.syncBitErrors = protocolResult.syncBitErrors;
identification.syncTimeSec = protocolResult.syncTimeSec;
identification.validationType = protocolResult.validationType;
identification.validationErrorCount = protocolResult.validationErrorCount;
identification.protocolParameters = protocolResult.protocolParameters;
identification.modulation = protocolResult.modulation;
identification.channelAccess = protocolResult.channelAccess;
identification.symbolRateHz = protocolResult.symbolRateHz;
identification.decoderSampleRateHz = protocolResult.decoderSampleRateHz;
identification.decoderLowpassCutoffHz = protocolResult.decoderLowpassCutoffHz;
identification.nominalChannelBandwidthHz = protocolResult.nominalChannelBandwidthHz;
identification.nominalDeviationHz = protocolResult.nominalDeviationHz;
identification.reason = protocolResult.reason;
end

function identification = emptyIdentification()
identification.status = 'unknown';
identification.standard = 'UNKNOWN';
identification.recognitionImplemented = false;
identification.validationPassed = false;
identification.candidateRank = 0;
identification.candidatePowerAboveFloorDb = NaN;
identification.coarseCenterRfFrequencyHz = NaN;
identification.estimatedCarrierRfFrequencyHz = NaN;
identification.residualFrequencyOffsetHz = NaN;
identification.coarseEstimatedBandwidthHz = NaN;
identification.refinedEstimatedBandwidthHz = NaN;
identification.channelizedSampleStart = uint64(0);
identification.channelizedSampleEnd = uint64(0);
identification.analysisStartSec = 0;
identification.analysisEndSec = 0;
identification.trafficType = '';
identification.syncType = '';
identification.syncScore = NaN;
identification.syncBitErrors = NaN;
identification.syncTimeSec = NaN;
identification.syncChannelizedSample = uint64(0);
identification.syncSampleKnown = false;
identification.validationType = '';
identification.validationErrorCount = NaN;
identification.protocolParameters = struct();
identification.modulation = '';
identification.channelAccess = '';
identification.symbolRateHz = NaN;
identification.decoderSampleRateHz = NaN;
identification.decoderLowpassCutoffHz = NaN;
identification.nominalChannelBandwidthHz = NaN;
identification.nominalDeviationHz = NaN;
identification.reason = 'not_processed';
end
