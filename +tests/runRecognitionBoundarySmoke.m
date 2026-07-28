function result = runRecognitionBoundarySmoke()
%RUNRECOGNITIONBOUNDARYSMOKE 验证无协议同步的窄带信号保持UNKNOWN。
%
% 输入是一条96 kS/s单音窄带IQ。五种识别器可以运行并细化
% 信道参数，但没有协议验证通过时不得确认制式或生成DSD输入流。

sampleRateHz = 96e3;
durationSec = 0.20;
sampleCount = round(sampleRateHz * durationSec);
sampleIndex = (0:sampleCount - 1).';
rng(42);
iq = exp(1j * 2 * pi * 850 * sampleIndex / sampleRateHz);
iq = iq + 0.01 * (randn(sampleCount, 1) + 1j * randn(sampleCount, 1));
channelizedSignal = makeChannelizedSignal(complex(single(iq)), sampleRateHz);

cfg = wbsr.defaultConfig();
identification = wbsr.recognition.identifyChannelizedSignal(channelizedSignal, cfg.recognition);
assert(strcmp(identification.status, 'unknown'));
assert(strcmp(identification.standard, 'UNKNOWN'));
assert(identification.recognitionImplemented);
assert(~identification.validationPassed);
assert(strcmp(identification.reason, 'no_protocol_validation'));
assert(isfinite(identification.estimatedCarrierRfFrequencyHz));
assert(isfinite(identification.refinedEstimatedBandwidthHz));
assert(identification.channelizedSampleStart == 0);
assert(identification.channelizedSampleEnd == sampleCount);
assert(~isfield(identification, 'confidence'));
assert(~isfield(identification, 'probeResults'));
assert(~isfield(identification, 'framePeriodSec'));
assert(~isfield(identification, 'modulationFamily'));

dsdStream = wbsr.dsd.makeInputStream(channelizedSignal, identification);
assert(~dsdStream.ready);
assert(strcmp(dsdStream.reason, 'no_protocol_validation'));
assert(isempty(dsdStream.samples));

% 未确认流必须在外部程序检查和输出目录创建之前停止。
neoConfig.appImagePath = fullfile(tempdir, 'wbsr_missing_dsd_neo.AppImage');
neoConfig.outputRoot = tempname;
neoConfig.audioOutput = 'null';
[neoResults, neoReport] = wbsr.dsd.decodeWithNeo(dsdStream, neoConfig);
assert(strcmp(neoResults.status, 'skipped'));
assert(strcmp(neoResults.reason, 'no_protocol_validation'));
assert(neoReport.startedCount == 0);
assert(neoReport.skippedCount == 1);
assert(isempty(neoReport.runDirectory));
assert(~isfolder(neoConfig.outputRoot));

result.passed = true;
result.status = identification.status;
result.standard = identification.standard;
result.estimatedCarrierRfFrequencyHz = identification.estimatedCarrierRfFrequencyHz;
result.refinedEstimatedBandwidthHz = identification.refinedEstimatedBandwidthHz;
end

function signal = makeChannelizedSignal(iq, sampleRateHz)
signal.candidateRank = 1;
signal.candidatePowerAboveFloorDb = 30;
signal.candidatePeakPowerDb = -100;
signal.iq = iq(:);
signal.sampleRateHz = sampleRateHz;
signal.centerRfFrequencyHz = 433e6;
signal.channelBandwidthHz = 40e3;
signal.estimatedBandwidthHz = 12.5e3;
signal.sourceSampleStart = uint64(0);
signal.sourceSampleEnd = uint64(numel(iq));
signal.outputSampleCount = uint64(numel(iq));
signal.durationSec = numel(iq) / sampleRateHz;
signal.decimationFactor = 1;
end
