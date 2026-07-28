function [results, report] = decodeWithNeo(streams, neoConfig)
%DECODEWITHNEO 将已确认的 DSD PCM 流交给 DSD-Neo 离线解码。
%
% 每个可兼容候选写入独立 WAV，并使用一个阻塞的 DSD-Neo 调用。当前
% 顺序执行便于检查输出；后续并行化或 stdin 流式传输不改变输入契约。

resultCount = numel(streams);
results = repmat(emptyResult(), resultCount, 1);
report.runDirectory = '';
report.elapsedSec = 0;
report.startedCount = 0;
report.decodedAudioCount = 0;
report.skippedCount = 0;

if resultCount == 0
    return;
end

% 没有经过协议确认的候选不能送入 DSD。先完整填写跳过原因，并在没有
% 可解码流时直接返回，避免创建空目录或无意义地检查外部程序。
decodableMask = false(resultCount, 1);
for streamIndex = 1:resultCount
    stream = streams(streamIndex);
    results(streamIndex).candidateRank = stream.candidateRank;
    results(streamIndex).standard = stream.standard;
    results(streamIndex).centerRfFrequencyHz = stream.centerRfFrequencyHz;
    if ~stream.ready
        results(streamIndex).reason = stream.reason;
    elseif ~stream.directPcmCompatible
        results(streamIndex).reason = 'stream_is_not_discriminator_pcm';
    elseif isempty(decoderModeForStandard(stream.standard))
        results(streamIndex).reason = 'standard_is_not_supported_by_dsd_neo_adapter';
    else
        decodableMask(streamIndex) = true;
        results(streamIndex).reason = '';
    end
end
report.skippedCount = nnz(~decodableMask);

if ~any(decodableMask)
    return;
end
if ~isfile(neoConfig.appImagePath)
    error('wbsr:dsd:decodeWithNeo:AppImageNotFound', 'DSD-Neo AppImage does not exist: %s', neoConfig.appImagePath);
end

runName = ['run_' char(datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS'))];
runDirectory = fullfile(neoConfig.outputRoot, runName);
inputDirectory = fullfile(runDirectory, 'input');
decodedDirectory = fullfile(runDirectory, 'decoded');
logDirectory = fullfile(runDirectory, 'logs');
mkdir(inputDirectory);
mkdir(decodedDirectory);
mkdir(logDirectory);

decodeTimer = tic;
for streamIndex = 1:resultCount
    stream = streams(streamIndex);
    result = emptyResult();
    result.candidateRank = stream.candidateRank;
    result.standard = stream.standard;
    result.centerRfFrequencyHz = stream.centerRfFrequencyHz;

    if ~decodableMask(streamIndex)
        continue;
    end

    decoderMode = decoderModeForStandard(stream.standard);
    fileStem = sprintf('candidate_%02d_%.0fHz_%s', stream.candidateRank, stream.centerRfFrequencyHz, stream.standard);
    result.reason = '';
    result.inputWavPath = wbsr.dsd.writeInputWav(stream, inputDirectory);
    result.decodedWavPath = fullfile(decodedDirectory, [fileStem '_voice.wav']);
    result.logPath = fullfile(logDirectory, [fileStem '.log']);
    result.command = makeCommand(neoConfig, decoderMode, result.inputWavPath, stream.sampleRateHz, result.decodedWavPath);

    result.started = true;
    [result.exitCode, consoleText] = system([result.command ' 2>&1']);
    writeLog(result.logPath, consoleText);

    if result.exitCode ~= 0
        result.status = 'failed';
        result.reason = 'dsd_neo_returned_nonzero_exit_code';
    elseif isfile(result.decodedWavPath)
        decodedAudioInfo = audioinfo(result.decodedWavPath);
        result.status = 'decoded';
        result.decodedAudioReady = decodedAudioInfo.TotalSamples > 0;
        result.decodedSampleRateHz = decodedAudioInfo.SampleRate;
        result.decodedSampleCount = uint64(decodedAudioInfo.TotalSamples);
    else
        result.status = 'completed_without_voice';
        result.reason = 'dsd_neo_found_no_decoded_voice_audio';
    end
    results(streamIndex) = result;
end

report.runDirectory = runDirectory;
report.elapsedSec = toc(decodeTimer);
report.startedCount = nnz([results.started]);
report.decodedAudioCount = nnz([results.decodedAudioReady]);
report.skippedCount = nnz(strcmp({results.status}, 'skipped'));
end

function decoderMode = decoderModeForStandard(standard)
if strcmp(standard, 'DMR')
    decoderMode = '-fs';
elseif strcmp(standard, 'P25_PHASE1')
    decoderMode = '-f1';
elseif strcmp(standard, 'dPMR')
    decoderMode = '-fm';
elseif strcmp(standard, 'NXDN96')
    decoderMode = '-fn';
else
    decoderMode = '';
end
end

function command = makeCommand(neoConfig, decoderMode, inputWavPath, sampleRateHz, decodedWavPath)
appImagePath = quotePath(neoConfig.appImagePath);
inputWavPath = quotePath(inputWavPath);
decodedWavPath = quotePath(decodedWavPath);
command = sprintf('APPIMAGE_EXTRACT_AND_RUN=1 %s %s -i %s -s %.0f -o %s -w %s', ...
    appImagePath, decoderMode, inputWavPath, sampleRateHz, neoConfig.audioOutput, decodedWavPath);
end

function quotedPath = quotePath(path)
quotedPath = ['"' char(path) '"'];
end

function writeLog(logPath, consoleText)
logFileId = fopen(logPath, 'w');
fwrite(logFileId, consoleText, 'char');
fclose(logFileId);
end

function result = emptyResult()
result.candidateRank = 0;
result.standard = 'UNKNOWN';
result.centerRfFrequencyHz = NaN;
result.status = 'skipped';
result.started = false;
result.exitCode = NaN;
result.decodedAudioReady = false;
result.decodedSampleRateHz = 0;
result.decodedSampleCount = uint64(0);
result.inputWavPath = '';
result.decodedWavPath = '';
result.logPath = '';
result.command = '';
result.reason = 'stream_not_processed';
end
