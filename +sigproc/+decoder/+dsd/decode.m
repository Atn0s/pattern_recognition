function [results, report] = decode(streams, dsdConfig, fmeConfig)
%DECODE 将确认后的鉴频流写成 WAV，并统一交给 DSD-FME。
%
% dsdConfig.outputRoot是本次运行目录的父目录，fmeConfig.executablePath
% 是DSD-FME可执行文件。四种4FSK制式不再按制式选择不同后端。

resultCount = numel(streams);
results = repmat(sigproc.decoder.emptyResult(), resultCount, 1);
report.runDirectory = '';
report.elapsedSec = 0;
report.startedCount = 0;
report.fmeStartedCount = 0;
report.decodedAudioCount = 0;
report.failedCount = 0;
report.skippedCount = 0;

if resultCount == 0
    return;
end

% 协议未确认的流必须在外部程序检查和目录创建之前停止，避免一次没有
% 可解码候选的搜索仍产生空运行目录。
decodableMask = false(resultCount, 1);
for streamIndex = 1:resultCount
    stream = streams(streamIndex);
    result = sigproc.decoder.emptyResult();
    result.candidateRank = stream.candidateRank;
    result.standard = stream.standard;
    result.centerRfFrequencyHz = stream.centerRfFrequencyHz;
    result.polarityInverted = stream.polarityInverted;

    if ~stream.ready
        result.reason = stream.reason;
    elseif ~strcmp(stream.backendHint, 'dsd-fme')
        result.reason = 'stream_backend_is_not_dsd_fme';
    elseif ~stream.directPcmCompatible
        result.reason = 'stream_is_not_discriminator_pcm';
    elseif ~any(strcmp(stream.standard, {'DMR', 'P25_PHASE1', 'dPMR', 'NXDN96'}))
        result.reason = 'standard_is_not_supported_by_dsd_adapter';
    else
        result.backend = 'fme';
        result.reason = '';
        decodableMask(streamIndex) = true;
    end
    results(streamIndex) = result;
end
report.skippedCount = nnz(~decodableMask);

if ~any(decodableMask)
    return;
end
if ~isfile(fmeConfig.executablePath)
    error('sigproc:decoder:dsd:decode:FmeExecutableNotFound', 'DSD-FME executable does not exist: %s', fmeConfig.executablePath);
end

runName = ['run_' char(datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS'))];
runDirectory = fullfile(dsdConfig.outputRoot, runName);
inputDirectory = fullfile(runDirectory, 'input');
mkdir(inputDirectory);

fmeDecodedDirectory = fullfile(runDirectory, 'decoded', 'fme');
fmeLogDirectory = fullfile(runDirectory, 'logs', 'fme');
mkdir(fmeDecodedDirectory);
mkdir(fmeLogDirectory);

decodeTimer = tic;
for streamIndex = 1:resultCount
    if ~decodableMask(streamIndex)
        continue;
    end

    stream = streams(streamIndex);
    result = results(streamIndex);
    inputWavPath = sigproc.decoder.dsd.writeInputWav(stream, inputDirectory);
    result = sigproc.decoder.dsd.decodeWavWithFme(result, inputWavPath, stream.sampleRateHz, fmeDecodedDirectory, fmeLogDirectory, fmeConfig);
    results(streamIndex) = result;
end

startedMask = [results.started].';
report.runDirectory = runDirectory;
report.elapsedSec = toc(decodeTimer);
report.startedCount = nnz(startedMask);
report.fmeStartedCount = nnz(startedMask);
report.decodedAudioCount = sum([results.decodedAudioFileCount] .* [results.decodedAudioReady]);
report.failedCount = nnz(strcmp({results.status}, 'failed'));
report.skippedCount = nnz(strcmp({results.status}, 'skipped'));
end
