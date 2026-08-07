function [results, report] = decode(streams, dsdConfig, fmeConfig, tetraKitConfig)
%DECODE 按已确认 stream 的 backendHint 分发到唯一外部语音后端。
%
% `dsd-fme` 只接收四种 4FSK 鉴频 PCM，`tetra-kit` 只接收
% TETRA_TMO hard bits。未准备、未知、歧义和 TETRA_DMO stream 不会
% 创建运行目录或启动进程，也不会在后端失败时跨制式回退。

resultCount = numel(streams);
results = repmat(sigproc.decoder.emptyResult(), resultCount, 1);
report = emptyReport();
if resultCount == 0
    return;
end

dsdMask = false(resultCount, 1);
tetraKitMask = false(resultCount, 1);
for streamIndex = 1:resultCount
    stream = streams(streamIndex);
    result = makeResultFromStream(stream);
    if ~stream.ready
        result.reason = stream.reason;
    elseif strcmp(stream.backendHint, 'dsd-fme') && ...
            any(strcmp(stream.standard, {'DMR', 'P25_PHASE1', 'dPMR', 'NXDN96'}))
        dsdMask(streamIndex) = true;
    elseif strcmp(stream.backendHint, 'tetra-kit') && strcmp(stream.standard, 'TETRA_TMO')
        tetraKitMask(streamIndex) = true;
    elseif strcmp(stream.backendHint, 'dsd-fme')
        result.reason = 'standard_is_not_supported_by_dsd_adapter';
    elseif strcmp(stream.backendHint, 'tetra-kit')
        result.reason = 'standard_is_not_supported_by_tetra_kit_adapter';
    else
        result.reason = 'stream_backend_is_not_supported';
    end
    results(streamIndex) = result;
end

if ~any(dsdMask) && ~any(tetraKitMask)
    report.skippedCount = resultCount;
    return;
end

runName = ['run_' char(datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS'))];
runDirectory = fullfile(dsdConfig.outputRoot, runName);
mkdir(runDirectory);

decodeTimer = tic;
if any(dsdMask)
    routedDsdConfig = dsdConfig;
    routedDsdConfig.outputRoot = fullfile(runDirectory, 'dsd-fme');
    [dsdResults, dsdReport] = sigproc.decoder.dsd.decode(streams(dsdMask), routedDsdConfig, fmeConfig);
    results(dsdMask) = dsdResults;
    report.dsd = dsdReport;
end
if any(tetraKitMask)
    routedTetraKitConfig = tetraKitConfig;
    routedTetraKitConfig.outputRoot = fullfile(runDirectory, 'tetra-kit');
    [tetraKitResults, tetraKitReport] = sigproc.decoder.tetraKit.decode(streams(tetraKitMask), routedTetraKitConfig);
    results(tetraKitMask) = tetraKitResults;
    report.tetraKit = tetraKitReport;
end

report.runDirectory = runDirectory;
report.elapsedSec = toc(decodeTimer);
report.startedCount = nnz([results.started]);
report.fmeStartedCount = nnz([results.started] & strcmp({results.backend}, 'fme'));
report.tetraKitStartedCount = nnz([results.started] & strcmp({results.backend}, 'tetra-kit'));
report.recorderStartedCount = nnz([results.recorderStarted]);
report.decodedAudioCount = sum([results.decodedAudioFileCount] .* [results.decodedAudioReady]);
report.failedCount = nnz(strcmp({results.status}, 'failed'));
report.skippedCount = nnz(strcmp({results.status}, 'skipped'));
end

function result = makeResultFromStream(stream)
result = sigproc.decoder.emptyResult();
result.candidateRank = stream.candidateRank;
result.standard = stream.standard;
result.centerRfFrequencyHz = stream.centerRfFrequencyHz;
result.polarityInverted = stream.polarityInverted;
end

function report = emptyReport()
report.runDirectory = '';
report.elapsedSec = 0;
report.startedCount = 0;
report.fmeStartedCount = 0;
report.tetraKitStartedCount = 0;
report.recorderStartedCount = 0;
report.decodedAudioCount = 0;
report.failedCount = 0;
report.skippedCount = 0;
report.dsd = struct();
report.tetraKit = struct();
end
