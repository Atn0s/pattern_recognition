function result = runRecognitionBoundarySmoke()
%RUNRECOGNITIONBOUNDARYSMOKE 验证UNKNOWN边界和99%净功率占用带宽。
%
% 输入是一条96 kS/s单音窄带IQ。六种空口模式识别器可以运行并细化
% 信道参数，但没有协议验证通过时不得确认制式或生成后端输入流。

sampleRateHz = 96e3;
durationSec = 0.20;
sampleCount = round(sampleRateHz * durationSec);
sampleIndex = (0:sampleCount - 1).';
rng(42);
iq = exp(1j * 2 * pi * 850 * sampleIndex / sampleRateHz);
iq = iq + 0.01 * (randn(sampleCount, 1) + 1j * randn(sampleCount, 1));
channelizedSignal = makeChannelizedSignal(complex(single(iq)), sampleRateHz);

cfg = sigproc.defaultConfig();
identification = sigproc.recognition.identify(channelizedSignal, cfg.recognition);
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

% 8 kHz周期扫频模拟已知平坦占用带宽，两侧再加入超过噪声门限但总功率
% 很小的离散杂散。99%净功率带宽应保留主谱，不能退回最外侧频点跨度。
knownOccupiedBandwidthHz = 8e3;
bandwidthProbeIq = makeBandwidthProbe(sampleRateHz, 0.50, knownOccupiedBandwidthHz);
bandwidthEstimate = sigproc.recognition.estimateChannelParameters(bandwidthProbeIq, sampleRateHz, 18e3, ...
    cfg.recognition.channelEstimate.frameOverlapRatio);
assert(abs(bandwidthEstimate.centerFrequencyOffsetHz) < 150);
assert(abs(bandwidthEstimate.estimatedBandwidthHz - knownOccupiedBandwidthHz) < 250);
assert(bandwidthEstimate.frameOverlapRatio == 0.2);
assert(bandwidthEstimate.frameCount == 14);
assert(strcmp(bandwidthEstimate.method, 'welch_noise_subtracted_99_percent_obw'));

dsdStream = sigproc.decoder.dsd.makeInputStream(channelizedSignal, identification);
assert(~dsdStream.ready);
assert(strcmp(dsdStream.reason, 'no_protocol_validation'));
assert(isempty(dsdStream.samples));

% 未确认流必须在FME程序检查和输出目录创建之前停止。
dsdConfig = makeDsdConfig(tempname);
fmeConfig.executablePath = fullfile(tempdir, 'missing_dsd_fme');
[decoderResults, decoderReport] = sigproc.decoder.dsd.decode(dsdStream, dsdConfig, fmeConfig);
assert(strcmp(decoderResults.status, 'skipped'));
assert(strcmp(decoderResults.reason, 'no_protocol_validation'));
assert(decoderReport.startedCount == 0);
assert(decoderReport.skippedCount == 1);
assert(isempty(decoderReport.runDirectory));
assert(~isfolder(dsdConfig.outputRoot));

result.passed = true;
result.status = identification.status;
result.standard = identification.standard;
result.estimatedCarrierRfFrequencyHz = identification.estimatedCarrierRfFrequencyHz;
result.refinedEstimatedBandwidthHz = identification.refinedEstimatedBandwidthHz;
result.knownOccupiedBandwidthHz = bandwidthEstimate.estimatedBandwidthHz;
end

function dsdConfig = makeDsdConfig(outputRoot)
dsdConfig.outputRoot = outputRoot;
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

function iq = makeBandwidthProbe(sampleRateHz, durationSec, occupiedBandwidthHz)
sampleCount = round(sampleRateHz * durationSec);
sampleTimeSec = (0:sampleCount - 1).' / sampleRateHz;
sweepPeriodSec = 0.05;
instantaneousFrequencyHz = -occupiedBandwidthHz / 2 + occupiedBandwidthHz * mod(sampleTimeSec, sweepPeriodSec) / sweepPeriodSec;
phaseRad = 2 * pi * cumsum(instantaneousFrequencyHz) / sampleRateHz;

rng(8);
noiseIq = 0.003 * (randn(sampleCount, 1) + 1j * randn(sampleCount, 1));
spurIq = 0.03 * exp(1j * 2 * pi * 12e3 * sampleTimeSec) + 0.03 * exp(-1j * 2 * pi * 12e3 * sampleTimeSec);
iq = exp(1j * phaseRad) + spurIq + noiseIq;
end
