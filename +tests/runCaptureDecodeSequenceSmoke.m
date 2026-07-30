function result = runCaptureDecodeSequenceSmoke()
%RUNCAPTUREDECODESEQUENCESMOKE 验证两包模拟采集与独立进程DSD联动。
%
% 本机TCP服务模拟CH9364命令回显和有限payload。每个payload包含相同的
% 合成DMR语音同步；假DSD后端生成固定非零WAV，不依赖真实设备或FME。

testRootDirectory = [tempname, '_capture_decode_sequence'];
mkdir(testRootDirectory);
removeTestDirectoryWhenDone = onCleanup(@() rmdir(testRootDirectory, 's'));

poolBeforeTest = gcp('nocreate');
removeTestPoolWhenDone = onCleanup(@() removePoolCreatedByTest(poolBeforeTest));

fixtureVoiceWavPath = fullfile(testRootDirectory, 'fixture_voice.wav');
writeFixtureVoice(fixtureVoiceWavPath);
fakeFmePath = fullfile(testRootDirectory, 'fake dsd-fme');
writeFakeFme(fakeFmePath, fixtureVoiceWavPath);

[payloadBytes, sampleCount, sampleRateHz] = makeDmrPayload();
portReservation = javaObject('java.net.ServerSocket', 0);
mockServerPort = double(portReservation.getLocalPort());
portReservation.close();
mockServer = tcpserver('127.0.0.1', mockServerPort, 'Timeout', 5);
configureTerminator(mockServer, 'CR/LF');
mockState.requestCount = 0;
mockState.configurationCommandCount = 0;
mockState.requestedSampleCounts = uint64(zeros(0, 1));
mockState.payloadBytes = payloadBytes;
mockServer.UserData = mockState;
configureCallback(mockServer, 'terminator', @handleMockCommand);
pause(0.1);

captureConfig = wbsr.capture.defaultProbeConfig();
captureConfig.connection.deviceIpAddress = '127.0.0.1';
captureConfig.connection.devicePort = mockServerPort;
captureConfig.connection.connectTimeoutSec = 2;
captureConfig.connection.commandTimeoutSec = 2;
captureConfig.receiver.sampleRateHz = sampleRateHz;
captureConfig.receiver.centerFrequencyHz = 100e6;
captureConfig.receiver.analogBandwidthHz = sampleRateHz;
captureConfig.capture.durationSec = double(sampleCount) / sampleRateHz;
captureConfig.capture.noDataTimeoutSec = 5;
captureConfig.output.directory = fullfile(testRootDirectory, 'capture_decode_runs');
captureConfig.output.filePrefix = 'integration';
captureConfig.runtime.printProgress = false;
requestedPackageCount = 2;

cfg = wbsr.defaultConfig();
cfg.search.dcGuardHalfWidthHz = 2e3;
cfg.search.edgeGuardWidthHz = 2e3;
cfg.frequencySearch.minimumPowerAboveFloorDb = 10;
cfg.frequencySearch.maximumCandidateCount = 1;
cfg.display.showFigure = false;
cfg.runtime.printProgress = false;
cfg.runtime.captureQueuePollIntervalSec = 0.02;
cfg.dsdFme.executablePath = fakeFmePath;

[completedCaptures, packageResults, runReport] = ...
    wbsr.pipeline.runCaptureDecodeSequence(captureConfig, requestedPackageCount, cfg);

assert(mockServer.UserData.requestCount == requestedPackageCount);
assert(mockServer.UserData.configurationCommandCount == 5);
assert(all(mockServer.UserData.requestedSampleCounts == sampleCount));
assert(numel(completedCaptures) == requestedPackageCount);
assert(numel(packageResults) == requestedPackageCount);
assert(runReport.completedPackageCount == requestedPackageCount);
assert(runReport.processedPackageCount == requestedPackageCount);
assert(runReport.failedPackageCount == 0);
assert(runReport.decoderFailedCount == 0);
assert(runReport.decodedPackageCount == requestedPackageCount);
assert(runReport.decodedAudioCount == requestedPackageCount);
assert(isfile(runReport.reportPath));
assert(isfile(runReport.decode.reportPath));
assert(isempty(dir(fullfile(runReport.sequenceDirectory, '*.part'))));

for packageIndex = 1:requestedPackageCount
    packageResult = packageResults(packageIndex);
    assert(packageResult.packageIndex == packageIndex);
    assert(strcmp(packageResult.status, 'decoded'));
    assert(packageResult.candidateCount == 1);
    assert(packageResult.confirmedCandidateCount == 1);
    assert(strcmp(packageResult.identifiedStandards{1}, 'DMR'));
    assert(packageResult.decoderStartedCount == 1);
    assert(packageResult.decodedAudioCount == 1);
    assert(packageResult.decoderFailedCount == 0);
    assert(isfile(packageResult.reportPath));
end

configureCallback(mockServer, 'off');
clear mockServer;

result.passed = true;
result.packageCount = requestedPackageCount;
result.sampleCountPerPackage = sampleCount;
result.decodedAudioCount = runReport.decodedAudioCount;
result.elapsedSec = runReport.elapsedSec;
end

function [payloadBytes, sampleCount, sampleRateHz] = makeDmrPayload()
% 192 kS/s宽带经2倍DDC得到识别入口使用的96 kS/s窄带。
protocol = wbsr.recognition.dmr.protocol();
sampleRateHz = 192e3;
samplesPerSymbol = sampleRateHz / protocol.symbolRateHz;
symbolCount = 1440;
syncFirstSymbolIndex = 600;
rng(73);

allowedLevels = [-3; -1; 1; 3];
levels = allowedLevels(randi(4, symbolCount, 1));
syncIndex = find(strcmp({protocol.syncDefinitions.name}, 'MS_VOICE'), 1);
levels(syncFirstSymbolIndex:syncFirstSymbolIndex + 23) = protocol.syncDefinitions(syncIndex).levels;

frequencyOffsetHz = 40e3;
frequencyDeviationHz = repelem(levels * protocol.nominalFrequencyStepHz, samplesPerSymbol);
phaseRad = 2 * pi * cumsum(frequencyOffsetHz + frequencyDeviationHz) / sampleRateHz;
iq = 0.85 * exp(1j * phaseRad);
iq = iq + 0.005 * (randn(size(iq)) + 1j * randn(size(iq)));

iCodes = max(-2048, min(2047, round(2047 * real(iq))));
qCodes = max(-2048, min(2047, round(2047 * imag(iq))));
interleavedCodes = zeros(2 * numel(iq), 1);
interleavedCodes(1:2:end) = iCodes;
interleavedCodes(2:2:end) = qCodes;
rawWords = uint16(mod(interleavedCodes, 4096));
payloadBytes = typecast(rawWords, 'uint8');
sampleCount = uint64(numel(iq));
end

function handleMockCommand(server, ~)
commandText = char(readline(server));
echoBytes = [uint8(commandText), uint8(13), uint8(10)];
write(server, echoBytes, 'uint8');

mockState = server.UserData;
if ~startsWith(commandText, 'rx_total_length=')
    mockState.configurationCommandCount = mockState.configurationCommandCount + 1;
    server.UserData = mockState;
    return;
end

requestedSampleCount = uint64(str2double(extractAfter(commandText, 'rx_total_length=')));
mockState.requestCount = mockState.requestCount + 1;
mockState.requestedSampleCounts(end + 1, 1) = requestedSampleCount;
server.UserData = mockState;
write(server, mockState.payloadBytes, 'uint8');
end

function writeFixtureVoice(fixtureVoiceWavPath)
voiceSampleRateHz = 8e3;
voiceTimeSec = (0:1599).' / voiceSampleRateHz;
fixtureVoice = 0.2 * [sin(2 * pi * 440 * voiceTimeSec), sin(2 * pi * 660 * voiceTimeSec)];
audiowrite(fixtureVoiceWavPath, fixtureVoice, voiceSampleRateHz, 'BitsPerSample', 16);
end

function writeFakeFme(fakeFmePath, fixtureVoiceWavPath)
scriptFileId = fopen(fakeFmePath, 'w');
fprintf(scriptFileId, '#!/bin/sh\n');
fprintf(scriptFileId, 'output_wav=""\n');
fprintf(scriptFileId, 'while [ "$#" -gt 0 ]; do\n');
fprintf(scriptFileId, '  if [ "$1" = "-w" ]; then\n');
fprintf(scriptFileId, '    shift\n');
fprintf(scriptFileId, '    output_wav="$1"\n');
fprintf(scriptFileId, '  fi\n');
fprintf(scriptFileId, '  shift\n');
fprintf(scriptFileId, 'done\n');
fprintf(scriptFileId, 'cp "%s" "$output_wav"\n', fixtureVoiceWavPath);
fprintf(scriptFileId, 'printf "Sync: DMR MS Voice\\n" >&2\n');
fclose(scriptFileId);

chmodCommand = sprintf('chmod u+x "%s"', fakeFmePath);
assert(system(chmodCommand) == 0);
end

function removePoolCreatedByTest(poolBeforeTest)
poolAfterTest = gcp('nocreate');
if isempty(poolBeforeTest) && ~isempty(poolAfterTest)
    delete(poolAfterTest);
end
end
