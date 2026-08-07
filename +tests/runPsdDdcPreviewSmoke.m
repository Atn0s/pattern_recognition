function result = runPsdDdcPreviewSmoke(sourcePath)
%RUNPSDDDCPREVIEWSMOKE 用真实 BVSP 验证频率搜索到窄带 IQ 的完整链路。

if nargin < 1
    sourcePath = '/home/lzkj/lzkj_workspace/DMR_signal/3.bvsp';
end

cfg = sigproc.defaultConfig();
cfg.runtime.maxDurationSec = 0.2;
cfg.runtime.printProgress = false;
cfg.display.showFigure = false;
[frequencySearch, channelizedSignal, report] = workflows.internal.previewPsdDdc(sourcePath, cfg);

assert(frequencySearch.candidateCount >= 1);
assert(report.selectedCandidateRank == 1);
assert(abs(channelizedSignal.centerRfFrequencyHz - 432.235e6) < 30e3);
assert(channelizedSignal.sampleRateHz == 96e3);
assert(channelizedSignal.outputSampleCount == floor(report.processedSourceSampleCount / report.ddc.decimationFactor));
assert(abs(channelizedSignal.durationSec - report.processedDurationSec) <= 1 / channelizedSignal.sampleRateHz);

result.passed = true;
result.testedDurationSec = report.processedDurationSec;
result.candidateCount = frequencySearch.candidateCount;
result.selectedCenterRfFrequencyHz = channelizedSignal.centerRfFrequencyHz;
result.outputSampleRateHz = channelizedSignal.sampleRateHz;
result.outputSampleCount = channelizedSignal.outputSampleCount;
end
