%PREVIEW_PSD_DDC 从整段宽带 IQ 一直处理到 DSD-Neo 解码语音。
projectRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(projectRoot);

% sourcePath 是当前要搜索的完整 BVSP 录制；两遍都按 Chunk 顺序读取，
% 不会把 61.44 MS/s 的原始宽带 IQ 一次性载入内存。
sourcePath = '/home/lzkj/lzkj_workspace/DMR_signal/3.bvsp';

cfg = wbsr.defaultConfig();

% 当前先用 3.bvsp 打通单路 DSD 接入。60 dB 是平均 PSD 高出全带中值
% 噪声底的门限，可保留约 81.8 dB 的主峰并暂时排除约 41.5 dB 的镜像。
% 这是测试入口的临时覆盖；恢复弱信号和多候选测试时删除这一行即可。
cfg.frequencySearch.minimumPowerAboveFloorDb = 60;

[frequencySearch, channelizedSignals, identifications, dsdStreams, report] = wbsr.pipeline.previewPsdRecognitionFile(sourcePath, cfg);

fprintf('Capture: %.6f MHz center, %.3f MS/s, %.3f s\n', ...
    report.capture.centerFrequencyHz / 1e6, report.capture.sampleRateHz / 1e6, report.processedDurationSec);
fprintf('Whole-file PSD: NFFT %d, %d Welch frames, %d candidates, %.3f s\n', ...
    report.psdNfft, report.psdFrameCount, report.candidateCount, report.psdElapsedSec);

for candidateIndex = 1:frequencySearch.candidateCount
    candidate = frequencySearch.candidates(candidateIndex);
    fprintf('  #%d: %.6f MHz, %.1f kHz coarse bandwidth, %.1f dB above floor\n', ...
        candidate.rank, candidate.centerRfFrequencyHz / 1e6, candidate.estimatedBandwidthHz / 1e3, candidate.powerAboveFloorDb);
end

if report.processedCandidateCount > 0
    fprintf('Direct DDC: all %d candidates in one source-file pass, %.3f s total\n', report.processedCandidateCount, report.ddcElapsedSec);
else
    fprintf('Direct DDC: no candidate exceeded the search threshold\n');
end

fprintf('Recognition: all %d candidates, %.3f s total; confidence is an evidence score, not probability\n', report.processedCandidateCount, report.recognitionElapsedSec);
for candidateIndex = 1:numel(identifications)
    channelizedSignal = channelizedSignals(candidateIndex);
    identification = identifications(candidateIndex);
    dsdStream = dsdStreams(candidateIndex);
    fprintf('\nCandidate #%d: %.6f MHz coarse center, %.1f dB above floor\n', ...
        identification.candidateRank, channelizedSignal.centerRfFrequencyHz / 1e6, identification.candidatePowerAboveFloorDb);
    fprintf('  Final: %s / %s, score %.3f, recognition %.3f s\n', ...
        identification.status, identification.standard, identification.confidence, report.recognitionElapsedSecByCandidate(candidateIndex));

    for probeIndex = 1:numel(identification.probeResults)
        probe = identification.probeResults(probeIndex);
        fprintf('    %-12s %-10s score %.3f, sync %d, max %.3f, periodic pairs %d, ratio %.3f\n', ...
            probe.standard, probe.status, probe.confidence, probe.syncCount, probe.maximumSyncScore, probe.periodicPairCount, probe.periodicityRatio);
    end

    if strcmp(identification.status, 'confirmed')
        fprintf('  Carrier: %.6f MHz, residual offset %.1f Hz, estimated occupied bandwidth %.1f kHz\n', ...
            identification.estimatedCarrierRfFrequencyHz / 1e6, identification.residualFrequencyOffsetHz, identification.refinedEstimatedBandwidthHz / 1e3);
        fprintf('  Air interface: %s, %s, %.1f ksym/s, %.1f kHz nominal channel\n', ...
            identification.modulation, identification.channelAccess, identification.symbolRateHz / 1e3, identification.nominalChannelBandwidthHz / 1e3);
        if isfinite(identification.nominalDeviationHz)
            fprintf('  Nominal outer deviation: %.1f Hz\n', identification.nominalDeviationHz);
        end
    end

    if dsdStream.ready
        fprintf('  DSD input: %s, %.1f kS/s, %s, %d samples\n', ...
            dsdStream.streamType, dsdStream.sampleRateHz / 1e3, dsdStream.sampleFormat, dsdStream.sampleCount);
    else
        fprintf('  DSD input: not generated (%s)\n', dsdStream.reason);
    end
end

[neoResults, neoReport] = wbsr.dsd.decodeWithNeo(dsdStreams, cfg.dsdNeo);
fprintf('\nDSD-Neo: %d started, %d decoded audio, %d skipped, %.3f s\n', ...
    neoReport.startedCount, neoReport.decodedAudioCount, neoReport.skippedCount, neoReport.elapsedSec);
if ~isempty(neoReport.runDirectory)
    fprintf('  Run directory: %s\n', neoReport.runDirectory);
end

for resultIndex = 1:numel(neoResults)
    result = neoResults(resultIndex);
    fprintf('  Candidate #%d %s: %s\n', result.candidateRank, result.standard, result.status);
    if result.decodedAudioReady
        fprintf('    DSD input: %s\n', result.inputWavPath);
        fprintf('    Decoded voice: %s\n', result.decodedWavPath);
        fprintf('    Decoder log: %s\n', result.logPath);
    elseif ~isempty(result.reason)
        fprintf('    Reason: %s\n', result.reason);
    end
end
