function result = runDsdBackendSmoke()
%RUNDSDBACKENDSMOKE 验证四种制式统一进入FME及其命令行参数。
%
% 测试使用临时假后端模拟DSD-FME命令行，只验证项目的外部进程边界，
% 不把本机是否安装DSD-FME变成普通算法回归的前置条件。

testRootDirectory = [tempname, '_dsd_backend'];
mkdir(testRootDirectory);
removeTestDirectoryWhenDone = onCleanup(@() rmdir(testRootDirectory, 's'));

fixtureVoiceWavPath = fullfile(testRootDirectory, 'fixture_voice.wav');
voiceSampleRateHz = 8e3;
voiceTimeSec = (0:1599).' / voiceSampleRateHz;
fixtureVoice = 0.2 * [sin(2 * pi * 440 * voiceTimeSec), sin(2 * pi * 660 * voiceTimeSec)];
audiowrite(fixtureVoiceWavPath, fixtureVoice, voiceSampleRateHz, 'BitsPerSample', 16);

fakeFmePath = fullfile(testRootDirectory, 'fake dsd-fme');
writeFakeFme(fakeFmePath, fixtureVoiceWavPath);
chmodCommand = sprintf('chmod u+x "%s"', fakeFmePath);
assert(system(chmodCommand) == 0);

stream = sigproc.decoder.emptyInputStream();
stream.ready = true;
stream.candidateRank = 0;
stream.standard = '';
stream.backendHint = 'dsd-fme';
stream.centerRfFrequencyHz = 0;
stream.sampleRateHz = 48e3;
stream.samples = int16(repmat([-24000; -8000; 8000; 24000], 480, 1));
stream.directPcmCompatible = true;
stream.polarityInverted = false;
stream.reason = '';

standards = {'DMR', 'P25_PHASE1', 'dPMR', 'NXDN96', 'dPMR'};
polarityInverted = [false, false, false, false, true];
streams = repmat(stream, numel(standards), 1);
for standardIndex = 1:numel(standards)
    streams(standardIndex).candidateRank = standardIndex;
    streams(standardIndex).standard = standards{standardIndex};
    streams(standardIndex).centerRfFrequencyHz = 460e6 + standardIndex * 12.5e3;
    streams(standardIndex).polarityInverted = polarityInverted(standardIndex);
end

dsdConfig.outputRoot = fullfile(testRootDirectory, 'decoder output');
fmeConfig.executablePath = fakeFmePath;

[decoderResults, decoderReport] = sigproc.decoder.dsd.decode(streams, dsdConfig, fmeConfig);

assert(all(strcmp({decoderResults.backend}, 'fme')));
assert(all(strcmp({decoderResults.status}, 'decoded')));
assert(all([decoderResults.started]));
assert(all([decoderResults.exitCode] == 0));
assert(all([decoderResults.decodedAudioReady]));
assert(all([decoderResults.decodedAudioNonzero]));
assert(all([decoderResults.decodedSampleRateHz] == voiceSampleRateHz));
assert(all([decoderResults.decodedSampleCount] == 1600));

for resultIndex = 1:numel(decoderResults)
    decoderResult = decoderResults(resultIndex);
    assert(isfile(decoderResult.inputWavPath));
    assert(isfile(decoderResult.decodedWavPath));
    assert(isfile(decoderResult.logPath));
    assert(contains(decoderResult.command, 'env -u LD_LIBRARY_PATH '));
    assert(contains(decoderResult.command, ' -o - -w '));
    assert(contains(decoderResult.command, ' > /dev/null 2> '));
    assert(~contains(decoderResult.command, '-o null'));

    decoderLog = fileread(decoderResult.logPath);
    assert(contains(decoderLog, 'Sync: NXDN96 RDCH Voice RAN 40'));
end

assert(contains(decoderResults(1).command, ' -fs -mg -l '));
assert(contains(decoderResults(2).command, ' -f1 '));
assert(contains(decoderResults(3).command, ' -fm '));
assert(~contains(decoderResults(3).command, ' -xd '));
assert(contains(decoderResults(4).command, ' -fn '));
assert(contains(decoderResults(5).command, ' -fm -xd '));
assert(~decoderResults(3).polarityInverted);
assert(decoderResults(5).polarityInverted);

inputWavFiles = dir(fullfile(decoderReport.runDirectory, 'input', '*.wav'));
assert(numel(inputWavFiles) == numel(standards));
assert(decoderReport.startedCount == numel(standards));
assert(decoderReport.fmeStartedCount == numel(standards));
assert(decoderReport.decodedAudioCount == numel(standards));
assert(decoderReport.failedCount == 0);
assert(decoderReport.skippedCount == 0);

result.passed = true;
result.backend = decoderResults(1).backend;
result.inputWavCount = numel(inputWavFiles);
result.decodedSampleCount = decoderResults(1).decodedSampleCount;
result.dmrCommand = decoderResults(1).command;
result.invertedDpmrCommand = decoderResults(5).command;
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
fprintf(scriptFileId, 'printf "Sync: NXDN96 RDCH Voice RAN 40\\n" >&2\n');
fclose(scriptFileId);
end
