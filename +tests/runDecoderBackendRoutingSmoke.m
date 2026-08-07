function result = runDecoderBackendRoutingSmoke()
%RUNDECODERBACKENDROUTINGSMOKE 验证统一入口只启动匹配的离线后端。
%
% 假后端只模拟进程与文件边界，不依赖本机安装 DSD-FME 或占用 UDP
% socket。TMO fake recorder 仍保持后台进程，验证精确 PID 停止和 WAV 列表。

testRootDirectory = [tempname '_decoder_routing'];
mkdir(testRootDirectory);
testCleanup = onCleanup(@() rmdir(testRootDirectory, 's'));

voiceSampleRateHz = 8e3;
fixtureVoiceWavPath = fullfile(testRootDirectory, 'fixture_voice.wav');
voiceTimeSec = (0:1599).' / voiceSampleRateHz;
audiowrite(fixtureVoiceWavPath, 0.2 * sin(2 * pi * 440 * voiceTimeSec), voiceSampleRateHz, ...
    'BitsPerSample', 16);

fixtureRawPath = fullfile(testRootDirectory, 'fixture_tetra_voice.raw');
rawTimeSec = (0:959).' / voiceSampleRateHz;
rawSamples = int16(round(12000 * sin(2 * pi * 660 * rawTimeSec)));
rawFileId = fopen(fixtureRawPath, 'wb', 'ieee-le');
fwrite(rawFileId, rawSamples, 'int16');
fclose(rawFileId);

fakeFmePath = fullfile(testRootDirectory, 'fake dsd-fme');
fakeDecoderPath = fullfile(testRootDirectory, 'fake tetra decoder');
fakeRecorderPath = fullfile(testRootDirectory, 'fake tetra recorder');
writeFakeFme(fakeFmePath, fixtureVoiceWavPath);
writeFakeDecoder(fakeDecoderPath);
writeFakeRecorder(fakeRecorderPath, fixtureRawPath);
assert(system(sprintf('chmod u+x "%s" "%s" "%s"', ...
    fakeFmePath, fakeDecoderPath, fakeRecorderPath)) == 0);

streams = repmat(sigproc.decoder.emptyInputStream(), 5, 1);
streams(1) = makeDsdStream();
streams(2) = makeTetraTmoStream();
streams(3).candidateRank = 3;
streams(3).standard = 'TETRA_DMO';
streams(3).reason = 'tetra_dmo_has_no_dsd_decoder';
streams(4).candidateRank = 4;
streams(4).standard = 'UNKNOWN';
streams(4).reason = 'no_protocol_validation';
streams(5) = makeTetraTmoStream();
streams(5).candidateRank = 5;
streams(5).backendHint = 'dsd-fme';

cfg = sigproc.defaultConfig();
dsdConfig = cfg.dsd;
dsdConfig.outputRoot = fullfile(testRootDirectory, 'decoder output');
fmeConfig.executablePath = fakeFmePath;
tetraKitConfig = cfg.tetraKit;
tetraKitConfig.decoderExecutablePath = fakeDecoderPath;
tetraKitConfig.recorderExecutablePath = fakeRecorderPath;
tetraKitConfig.udpPort = 45123;
tetraKitConfig.recorderStartupDelaySec = 0.05;
tetraKitConfig.recorderDrainDelaySec = 0.05;
tetraKitConfig.recorderStopTimeoutSec = 2;

[decoderResults, decoderReport] = sigproc.decoder.decode( ...
    streams, dsdConfig, fmeConfig, tetraKitConfig);

assert(strcmp(decoderResults(1).backend, 'fme'));
assert(strcmp(decoderResults(1).status, 'decoded'));
assert(decoderResults(1).decodedAudioFileCount == 1);
assert(strcmp(decoderResults(2).backend, 'tetra-kit'));
assert(strcmp(decoderResults(2).status, 'decoded'));
assert(decoderResults(2).decodedAudioFileCount == 2);
assert(decoderResults(2).decodedSampleRateHz == voiceSampleRateHz);
assert(decoderResults(2).decodedSampleCount == uint64(2 * numel(rawSamples)));
assert(decoderResults(2).protocolMessageCount == 3);
assert(decoderResults(2).tchSpeechMessageCount == 2);
assert(decoderResults(2).unencryptedTchSpeechMessageCount == 1);
assert(isfile(decoderResults(2).inputBitPath));
assert(isfile(decoderResults(2).decodedWavPath));
assert(isfile(decoderResults(2).protocolLogPath));
assert(~decoderResults(3).started);
assert(strcmp(decoderResults(3).reason, 'tetra_dmo_has_no_dsd_decoder'));
assert(~decoderResults(4).started);
assert(strcmp(decoderResults(4).reason, 'no_protocol_validation'));
assert(~decoderResults(5).started);
assert(strcmp(decoderResults(5).reason, 'standard_is_not_supported_by_dsd_adapter'));

assert(decoderReport.startedCount == 2);
assert(decoderReport.fmeStartedCount == 1);
assert(decoderReport.tetraKitStartedCount == 1);
assert(decoderReport.recorderStartedCount == 1);
assert(decoderReport.decodedAudioCount == 3);
assert(decoderReport.failedCount == 0);
assert(decoderReport.skippedCount == 3);
assert(isfolder(decoderReport.runDirectory));

% tetra-kit decoder 失败只能形成该后端失败，不能把 hard bits 回退给 FME。
failedDsdConfig = dsdConfig;
failedDsdConfig.outputRoot = fullfile(testRootDirectory, 'failed decoder output');
failedTetraKitConfig = tetraKitConfig;
failedTetraKitConfig.decoderExecutablePath = '/usr/bin/false';
[failedResult, failedReport] = sigproc.decoder.decode( ...
    streams(2), failedDsdConfig, fmeConfig, failedTetraKitConfig);
assert(strcmp(failedResult.backend, 'tetra-kit'));
assert(strcmp(failedResult.status, 'failed'));
assert(strcmp(failedResult.reason, 'tetra_kit_decoder_returned_nonzero_exit_code'));
assert(failedReport.fmeStartedCount == 0);
assert(failedReport.tetraKitStartedCount == 1);
assert(failedReport.failedCount == 1);

result.passed = true;
result.startedCount = decoderReport.startedCount;
result.fmeStartedCount = decoderReport.fmeStartedCount;
result.tetraKitStartedCount = decoderReport.tetraKitStartedCount;
result.decodedAudioCount = decoderReport.decodedAudioCount;
end

function stream = makeDsdStream()
stream = sigproc.decoder.emptyInputStream();
stream.ready = true;
stream.candidateRank = 1;
stream.standard = 'DMR';
stream.backendHint = 'dsd-fme';
stream.streamType = 'fm_discriminator_audio';
stream.centerRfFrequencyHz = 460e6;
stream.sampleRateHz = 48e3;
stream.samples = int16(repmat([-24000; -8000; 8000; 24000], 480, 1));
stream.sampleCount = uint64(numel(stream.samples));
stream.directPcmCompatible = true;
stream.reason = '';
end

function stream = makeTetraTmoStream()
stream = sigproc.decoder.emptyInputStream();
stream.ready = true;
stream.candidateRank = 2;
stream.standard = 'TETRA_TMO';
stream.backendHint = 'tetra-kit';
stream.streamType = 'hard_decision_bits';
stream.centerRfFrequencyHz = 423.375e6;
stream.bitFormat = 'logical_column_one_bit_per_element';
stream.externalBitFormat = 'uint8_one_bit_per_byte';
stream.bitRateHz = 36e3;
stream.bits = logical(repmat([0; 1; 1; 0], 64, 1));
stream.bitCount = uint64(numel(stream.bits));
stream.reason = '';
end

function writeFakeFme(fakeFmePath, fixtureVoiceWavPath)
scriptFileId = fopen(fakeFmePath, 'w');
fprintf(scriptFileId, '#!/bin/sh\n');
fprintf(scriptFileId, 'output_wav=""\n');
fprintf(scriptFileId, 'while [ "$#" -gt 0 ]; do\n');
fprintf(scriptFileId, '  if [ "$1" = "-w" ]; then shift; output_wav="$1"; fi\n');
fprintf(scriptFileId, '  shift\n');
fprintf(scriptFileId, 'done\n');
fprintf(scriptFileId, 'cp "%s" "$output_wav"\n', fixtureVoiceWavPath);
fprintf(scriptFileId, 'printf "Sync: DMR Voice\\n" >&2\n');
fclose(scriptFileId);
end

function writeFakeDecoder(fakeDecoderPath)
scriptFileId = fopen(fakeDecoderPath, 'w');
fprintf(scriptFileId, '#!/bin/sh\n');
fprintf(scriptFileId, 'input_bits=""\n');
fprintf(scriptFileId, 'while [ "$#" -gt 0 ]; do\n');
fprintf(scriptFileId, '  if [ "$1" = "-i" ]; then shift; input_bits="$1"; fi\n');
fprintf(scriptFileId, '  shift\n');
fprintf(scriptFileId, 'done\n');
fprintf(scriptFileId, 'test -f "$input_bits" || exit 2\n');
fprintf(scriptFileId, 'printf "Clean exit\\n"\n');
fclose(scriptFileId);
end

function writeFakeRecorder(fakeRecorderPath, fixtureRawPath)
scriptFileId = fopen(fakeRecorderPath, 'w');
fprintf(scriptFileId, '#!/bin/sh\n');
fprintf(scriptFileId, 'protocol_log="decoder.jsonl"\n');
fprintf(scriptFileId, 'while [ "$#" -gt 0 ]; do\n');
fprintf(scriptFileId, '  if [ "$1" = "-o" ]; then shift; protocol_log="$1"; fi\n');
fprintf(scriptFileId, '  shift\n');
fprintf(scriptFileId, 'done\n');
fprintf(scriptFileId, 'cp "%s" "raw/fake_000001_21.raw"\n', fixtureRawPath);
fprintf(scriptFileId, 'cp "%s" "raw/fake_000001_22.raw"\n', fixtureRawPath);
fprintf(scriptFileId, 'printf ''%%s\\n'' ''{"service":"UPLANE","pdu":"TCH_S","encryption mode":0}'' > "$protocol_log"\n');
fprintf(scriptFileId, 'printf ''%%s\\n'' ''{"service":"UPLANE","pdu":"TCH_S","encryption mode":1}'' >> "$protocol_log"\n');
fprintf(scriptFileId, 'printf ''%%s\\n'' ''{"service":"CMCE","pdu":"D-TX CEASED"}'' >> "$protocol_log"\n');
fprintf(scriptFileId, 'trap ''printf "Clean exit\\n"; exit 0'' INT TERM\n');
fprintf(scriptFileId, 'while :; do sleep 0.05; done\n');
fclose(scriptFileId);
end
