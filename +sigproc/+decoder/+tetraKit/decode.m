function [results, report] = decode(streams, tetraKitConfig)
%DECODE 使用 tetra-kit 离线解码已经确认的 TETRA TMO hard bits。
%
% 每条输入 stream.bits 是 B×1 logical，按 36 kbit/s 空口时间顺序排列。
% 每个候选使用独立 UDP 端口和工作目录，避免 usage marker、JSON 和 PCM
% 在不同候选之间串流。当前接口处理完整离线 stream，不保留跨调用状态。

resultCount = numel(streams);
results = repmat(sigproc.decoder.emptyResult(), resultCount, 1);
report = emptyReport();
if resultCount == 0
    return;
end

decodableMask = false(resultCount, 1);
for streamIndex = 1:resultCount
    stream = streams(streamIndex);
    result = makeResultFromStream(stream);
    if ~stream.ready
        result.reason = stream.reason;
    elseif ~strcmp(stream.backendHint, 'tetra-kit')
        result.reason = 'stream_backend_is_not_tetra_kit';
    elseif ~strcmp(stream.standard, 'TETRA_TMO')
        result.reason = 'standard_is_not_supported_by_tetra_kit_adapter';
    elseif ~strcmp(stream.streamType, 'hard_decision_bits')
        result.reason = 'stream_is_not_hard_decision_bits';
    elseif ~strcmp(stream.externalBitFormat, 'uint8_one_bit_per_byte')
        result.reason = 'hard_bit_format_is_not_supported_by_tetra_kit_adapter';
    else
        result.backend = 'tetra-kit';
        result.reason = '';
        decodableMask(streamIndex) = true;
    end
    results(streamIndex) = result;
end

if ~any(decodableMask)
    report.skippedCount = resultCount;
    return;
end
if ~isfile(tetraKitConfig.decoderExecutablePath)
    error('sigproc:decoder:tetraKit:decode:DecoderExecutableNotFound', ...
        'tetra-kit decoder executable does not exist: %s', tetraKitConfig.decoderExecutablePath);
end
if ~isfile(tetraKitConfig.recorderExecutablePath)
    error('sigproc:decoder:tetraKit:decode:RecorderExecutableNotFound', ...
        'tetra-kit recorder executable does not exist: %s', tetraKitConfig.recorderExecutablePath);
end
if ~isfile(tetraKitConfig.timeoutExecutablePath)
    error('sigproc:decoder:tetraKit:decode:TimeoutExecutableNotFound', ...
        'Process timeout executable does not exist: %s', tetraKitConfig.timeoutExecutablePath);
end

runName = ['run_' char(datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS'))];
runDirectory = fullfile(tetraKitConfig.outputRoot, runName);
mkdir(runDirectory);

decodeTimer = tic;
for streamIndex = 1:resultCount
    if ~decodableMask(streamIndex)
        continue;
    end
    results(streamIndex) = decodeOneStream(streams(streamIndex), results(streamIndex), ...
        runDirectory, tetraKitConfig);
end

report.runDirectory = runDirectory;
report.elapsedSec = toc(decodeTimer);
report.startedCount = nnz([results.started]);
report.recorderStartedCount = nnz([results.recorderStarted]);
report.decodedAudioCount = sum([results.decodedAudioFileCount] .* [results.decodedAudioReady]);
report.protocolMessageCount = sum([results.protocolMessageCount]);
report.tchSpeechMessageCount = sum([results.tchSpeechMessageCount]);
report.failedCount = nnz(strcmp({results.status}, 'failed'));
report.skippedCount = nnz(strcmp({results.status}, 'skipped'));
end

function result = decodeOneStream(stream, result, runDirectory, tetraKitConfig)
fileStem = sprintf('candidate_%02d_%.0fHz_TETRA_TMO', stream.candidateRank, stream.centerRfFrequencyHz);
candidateDirectory = fullfile(runDirectory, fileStem);
inputDirectory = fullfile(candidateDirectory, 'input');
decodedDirectory = fullfile(candidateDirectory, 'decoded');
logDirectory = fullfile(candidateDirectory, 'logs');
rawDirectory = fullfile(candidateDirectory, 'raw');
mkdir(inputDirectory);
mkdir(decodedDirectory);
mkdir(logDirectory);
mkdir(rawDirectory);

result.inputBitPath = fullfile(inputDirectory, [fileStem '.bits']);
result.decoderLogPath = fullfile(logDirectory, 'decoder.log');
result.recorderLogPath = fullfile(logDirectory, 'recorder.log');
result.protocolLogPath = fullfile(candidateDirectory, 'decoder.jsonl');
result.logPath = result.protocolLogPath;
sigproc.decoder.tetraKit.writeInputFile(result.inputBitPath, stream);

udpPort = chooseUdpPort(tetraKitConfig.udpPort);
result.udpPort = udpPort;
[recorderPid, result.recorderCommand] = startRecorder(candidateDirectory, udpPort, ...
    result.recorderLogPath, result.protocolLogPath, tetraKitConfig);
recorderCleanup = onCleanup(@() stopRecorderIfRunning(recorderPid, tetraKitConfig.recorderStopTimeoutSec));
pause(tetraKitConfig.recorderStartupDelaySec);
if ~isProcessRunning(recorderPid)
    result.status = 'failed';
    result.reason = 'tetra_kit_recorder_failed_to_start';
    return;
end
result.recorderStarted = true;

result.command = makeDecoderCommand(candidateDirectory, result.inputBitPath, udpPort, ...
    result.decoderLogPath, tetraKitConfig);
result.started = true;
result.exitCode = system(result.command);

% decoder 关闭输入文件后，已经不会产生新 JSON。这里仍保留短暂排空时间，
% 让 recorder 消费内核 UDP 队列中的末尾业务帧，再只终止本候选 PID。
pause(tetraKitConfig.recorderDrainDelaySec);
recorderStoppedCleanly = stopRecorder(recorderPid, tetraKitConfig.recorderStopTimeoutSec, result.recorderLogPath);
clear recorderCleanup;
if recorderStoppedCleanly
    result.recorderExitCode = 0;
else
    result.recorderExitCode = 1;
end

[result.protocolMessageCount, result.tchSpeechMessageCount, ...
    result.unencryptedTchSpeechMessageCount] = inspectProtocolLog(result.protocolLogPath);
[result.decodedWavPaths, result.rawAudioPaths, result.decodedSampleCount, ...
    result.decodedAudioNonzero] = convertRawAudio(rawDirectory, decodedDirectory, ...
    tetraKitConfig.decodedSampleRateHz);
result.decodedAudioFileCount = numel(result.decodedWavPaths);
result.decodedAudioReady = result.decodedAudioFileCount > 0 && result.decodedAudioNonzero;
if result.decodedAudioFileCount > 0
    result.decodedWavPath = result.decodedWavPaths{1};
    result.decodedSampleRateHz = tetraKitConfig.decodedSampleRateHz;
end

if result.exitCode == 124
    result.status = 'failed';
    result.reason = 'tetra_kit_decoder_timed_out';
elseif result.exitCode ~= 0
    result.status = 'failed';
    result.reason = 'tetra_kit_decoder_returned_nonzero_exit_code';
elseif ~recorderStoppedCleanly
    result.status = 'failed';
    result.reason = 'tetra_kit_recorder_did_not_stop_cleanly';
elseif result.decodedAudioReady
    result.status = 'decoded';
    result.reason = '';
elseif result.protocolMessageCount == 0
    result.status = 'completed_without_voice';
    result.reason = 'tetra_kit_produced_no_protocol_messages';
else
    result.status = 'completed_without_voice';
    result.reason = 'tetra_kit_found_no_decoded_voice_audio';
end
end

function result = makeResultFromStream(stream)
result = sigproc.decoder.emptyResult();
result.candidateRank = stream.candidateRank;
result.standard = stream.standard;
result.centerRfFrequencyHz = stream.centerRfFrequencyHz;
result.polarityInverted = stream.polarityInverted;
end

function [recorderPid, recorderCommand] = startRecorder(candidateDirectory, udpPort, recorderLogPath, ...
    protocolLogPath, tetraKitConfig)
packageDirectory = fileparts(mfilename('fullpath'));
launcherPath = fullfile(packageDirectory, 'startRecorder.sh');
[~, protocolLogName, protocolLogExtension] = fileparts(protocolLogPath);
protocolLogFileName = [protocolLogName protocolLogExtension];
pidPath = fullfile(candidateDirectory, 'recorder.pid');

recorderCommand = sprintf('sh %s %s %s %d %s > %s 2>&1 < /dev/null & echo $! > %s', ...
    quotePath(launcherPath), quotePath(candidateDirectory), ...
    quotePath(tetraKitConfig.recorderExecutablePath), udpPort, ...
    quotePath(protocolLogFileName), quotePath(recorderLogPath), quotePath(pidPath));
launchExitCode = system(recorderCommand);
if launchExitCode ~= 0 || ~isfile(pidPath)
    recorderPid = NaN;
    return;
end
recorderPid = str2double(strtrim(fileread(pidPath)));
if ~isfinite(recorderPid) || recorderPid <= 1 || recorderPid ~= floor(recorderPid)
    recorderPid = NaN;
end
end

function command = makeDecoderCommand(candidateDirectory, inputBitPath, udpPort, decoderLogPath, tetraKitConfig)
command = sprintf(['cd %s && env -u LD_LIBRARY_PATH %s --signal=INT --kill-after=2s %.3fs ' ...
    '%s -i %s -t %d -d %d > %s 2>&1'], ...
    quotePath(candidateDirectory), quotePath(tetraKitConfig.timeoutExecutablePath), ...
    tetraKitConfig.decoderTimeoutSec, quotePath(tetraKitConfig.decoderExecutablePath), ...
    quotePath(inputBitPath), udpPort, tetraKitConfig.debugLevel, quotePath(decoderLogPath));
end

function udpPort = chooseUdpPort(configuredUdpPort)
% udpPort=0 表示由操作系统分配当前可用的本机 UDP 端口。释放探测
% socket 后立即启动 recorder；每个候选顺序执行，使端口竞争窗口最小。
if configuredUdpPort > 0
    udpPort = configuredUdpPort;
    return;
end
portProbe = udpport('datagram', 'IPV4', 'LocalPort', 0);
udpPort = portProbe.LocalPort;
clear portProbe;
end

function stoppedCleanly = stopRecorder(recorderPid, stopTimeoutSec, recorderLogPath)
stoppedCleanly = false;
if ~isProcessRunning(recorderPid)
    return;
end
system(sprintf('kill -INT %d > /dev/null 2>&1', recorderPid));

stopTimer = tic;
while isProcessRunning(recorderPid) && toc(stopTimer) < stopTimeoutSec
    pause(0.05);
end
if isProcessRunning(recorderPid)
    system(sprintf('kill -TERM %d > /dev/null 2>&1', recorderPid));
    pause(0.05);
end
if ~isProcessRunning(recorderPid) && isfile(recorderLogPath)
    stoppedCleanly = contains(fileread(recorderLogPath), 'Clean exit');
end
end

function stopRecorderIfRunning(recorderPid, stopTimeoutSec)
if ~isProcessRunning(recorderPid)
    return;
end
system(sprintf('kill -TERM %d > /dev/null 2>&1', recorderPid));
stopTimer = tic;
while isProcessRunning(recorderPid) && toc(stopTimer) < stopTimeoutSec
    pause(0.05);
end
if isProcessRunning(recorderPid)
    system(sprintf('kill -KILL %d > /dev/null 2>&1', recorderPid));
end
end

function running = isProcessRunning(processId)
if ~isfinite(processId) || processId <= 1 || processId ~= floor(processId)
    running = false;
    return;
end
running = system(sprintf('kill -0 %d > /dev/null 2>&1', processId)) == 0;
end

function [messageCount, tchSpeechMessageCount, unencryptedTchSpeechMessageCount] = inspectProtocolLog(protocolLogPath)
messageCount = 0;
tchSpeechMessageCount = 0;
unencryptedTchSpeechMessageCount = 0;
if ~isfile(protocolLogPath)
    return;
end

protocolLines = splitlines(string(fileread(protocolLogPath)));
protocolLines = protocolLines(strlength(strtrim(protocolLines)) > 0);
messageCount = numel(protocolLines);
tchMask = contains(protocolLines, '"service":"UPLANE"') & contains(protocolLines, '"pdu":"TCH_S"');
tchSpeechMessageCount = nnz(tchMask);
unencryptedTchSpeechMessageCount = nnz(tchMask & contains(protocolLines, '"encryption mode":0'));
end

function [decodedWavPaths, rawAudioPaths, totalSampleCount, hasNonzeroSamples] = ...
    convertRawAudio(rawDirectory, decodedDirectory, decodedSampleRateHz)
% tetra-kit raw 文件是 little-endian int16 单声道 PCM；每个文件属于一个
% 独立 usage marker。输出路径保持一一对应，不把并行通话拼成一个 WAV。
rawFiles = dir(fullfile(rawDirectory, '*.raw'));
decodedWavPaths = cell(numel(rawFiles), 1);
rawAudioPaths = cell(numel(rawFiles), 1);
validAudioFileCount = 0;
totalSampleCount = uint64(0);
hasNonzeroSamples = false;
for rawFileIndex = 1:numel(rawFiles)
    rawAudioPath = fullfile(rawFiles(rawFileIndex).folder, rawFiles(rawFileIndex).name);
    rawFileId = fopen(rawAudioPath, 'rb', 'ieee-le');
    rawFileCleanup = onCleanup(@() fclose(rawFileId));
    decodedSamples = fread(rawFileId, inf, 'int16=>int16');
    clear rawFileCleanup;
    if isempty(decodedSamples)
        continue;
    end

    [~, rawFileStem] = fileparts(rawFiles(rawFileIndex).name);
    decodedWavPath = fullfile(decodedDirectory, [rawFileStem '.wav']);
    audiowrite(decodedWavPath, decodedSamples, decodedSampleRateHz, 'BitsPerSample', 16);
    validAudioFileCount = validAudioFileCount + 1;
    decodedWavPaths{validAudioFileCount} = decodedWavPath;
    rawAudioPaths{validAudioFileCount} = rawAudioPath;
    totalSampleCount = totalSampleCount + uint64(numel(decodedSamples));
    hasNonzeroSamples = hasNonzeroSamples || any(decodedSamples ~= 0);
end
decodedWavPaths = decodedWavPaths(1:validAudioFileCount);
rawAudioPaths = rawAudioPaths(1:validAudioFileCount);
end

function report = emptyReport()
report.runDirectory = '';
report.elapsedSec = 0;
report.startedCount = 0;
report.recorderStartedCount = 0;
report.decodedAudioCount = 0;
report.protocolMessageCount = 0;
report.tchSpeechMessageCount = 0;
report.failedCount = 0;
report.skippedCount = 0;
end

function quotedPath = quotePath(path)
quotedPath = ['"' char(path) '"'];
end
