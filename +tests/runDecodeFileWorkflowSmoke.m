function result = runDecodeFileWorkflowSmoke()
%RUNDECODEFILEWORKFLOWSMOKE 验证公共单文件任务、报告和外部解码契约。

sourcePath = [tempname, '.rawiq'];
manifestPath = [sourcePath, '.json'];
fixtureCleanup = onCleanup(@() deleteFixture(sourcePath, manifestPath));
writeDmrFixture(sourcePath, manifestPath);

testRoot = [tempname, '_decode_file'];
rootCleanup = onCleanup(@() removeDirectory(testRoot));
fixtureWavPath = fullfile(testRoot, 'fixture.wav');
mkdir(testRoot);
writeFixtureVoice(fixtureWavPath);
fakeFmePath = fullfile(testRoot, 'fake dsd-fme');
writeFakeFme(fakeFmePath, fixtureWavPath);

cfg = sigproc.defaultConfig();
cfg.search.dcGuardHalfWidthHz = 2e3;
cfg.search.edgeGuardWidthHz = 2e3;
cfg.frequencySearch.nfft = 1024;
cfg.frequencySearch.minimumPowerAboveFloorDb = 10;
cfg.frequencySearch.maximumCandidateCount = 1;
cfg.display.showFigure = false;
cfg.runtime.printProgress = false;
cfg.dsd.outputRoot = fullfile(testRoot, 'decoder_output');
cfg.dsdFme.executablePath = fakeFmePath;

[fileResult, fileReport] = workflows.decodeFile(sourcePath, cfg);
assert(strcmp(fileResult.status, 'decoded'));
assert(fileResult.candidateCount == 1);
assert(fileResult.confirmedCandidateCount == 1);
assert(strcmp(fileResult.identifiedStandards{1}, 'DMR'));
assert(fileResult.decoderStartedCount == 1);
assert(fileResult.decodedAudioCount == 1);
assert(fileResult.decoderFailedCount == 0);
assert(fileResult.decoderSkippedCount == 0);
assert(fileReport.analysis.frequencySearch.candidateCount == 1);
assert(numel(fileReport.analysis.channelizedSignals) == 1);
assert(strcmp(fileReport.analysis.identifications.status, 'confirmed'));
assert(strcmp(fileReport.analysis.identifications.standard, 'DMR'));
assert(fileReport.analysis.decoderStreams.ready);
assert(strcmp(fileReport.decoderResults.status, 'decoded'));
assert(isfile(fileReport.decoderResults.decodedWavPath));

result.passed = true;
result.status = fileResult.status;
result.candidateCount = fileResult.candidateCount;
result.decodedAudioCount = fileResult.decodedAudioCount;
clear rootCleanup fixtureCleanup;
end

function writeDmrFixture(sourcePath, manifestPath)
protocol = sigproc.recognition.dmr.protocol();
sampleRateHz = 192e3;
samplesPerSymbol = sampleRateHz / protocol.symbolRateHz;
symbolCount = 1440;
syncFirstSymbolIndex = 600;
rng(811);
allowedLevels = [-3; -1; 1; 3];
levels = allowedLevels(randi(4, symbolCount, 1));
syncIndex = find(strcmp({protocol.syncDefinitions.name}, 'MS_VOICE'), 1);
levels(syncFirstSymbolIndex:syncFirstSymbolIndex + 23) = ...
    protocol.syncDefinitions(syncIndex).levels;
frequencyOffsetHz = 40e3;
frequencyDeviationHz = repelem(levels * protocol.nominalFrequencyStepHz, samplesPerSymbol);
phaseRad = 2 * pi * cumsum(frequencyOffsetHz + frequencyDeviationHz) / sampleRateHz;
iq = 0.85 * exp(1j * phaseRad);
iCodes = max(-2048, min(2047, round(2047 * real(iq))));
qCodes = max(-2048, min(2047, round(2047 * imag(iq))));
interleaved = zeros(2 * numel(iq), 1, 'int16');
interleaved(1:2:end) = int16(iCodes);
interleaved(2:2:end) = int16(qCodes);
fileId = fopen(sourcePath, 'wb', 'ieee-le');
fwrite(fileId, interleaved, 'int16');
fclose(fileId);
manifest.format = 'ci16_le_interleaved_iq';
manifest.sampleRateHz = sampleRateHz;
manifest.centerFrequencyHz = 100e6;
manifest.analogBandwidthHz = sampleRateHz;
manifest.sampleCount = numel(iq);
fileId = fopen(manifestPath, 'w');
fwrite(fileId, jsonencode(manifest), 'char');
fclose(fileId);
end

function writeFixtureVoice(path)
sampleRateHz = 8e3;
timeSec = (0:1599).' / sampleRateHz;
audiowrite(path, 0.2 * sin(2 * pi * 440 * timeSec), sampleRateHz, 'BitsPerSample', 16);
end

function writeFakeFme(path, fixtureWavPath)
fileId = fopen(path, 'w');
fprintf(fileId, '#!/bin/sh\noutput_wav=""\n');
fprintf(fileId, 'while [ "$#" -gt 0 ]; do\n');
fprintf(fileId, '  if [ "$1" = "-w" ]; then shift; output_wav="$1"; fi\n');
fprintf(fileId, '  shift\ndone\n');
fprintf(fileId, 'cp "%s" "$output_wav"\n', fixtureWavPath);
fprintf(fileId, 'printf "Sync: DMR MS Voice\\n" >&2\n');
fclose(fileId);
assert(system(sprintf('chmod u+x "%s"', path)) == 0);
end

function deleteFixture(sourcePath, manifestPath)
if isfile(sourcePath), delete(sourcePath); end
if isfile(manifestPath), delete(manifestPath); end
end

function removeDirectory(path)
if isfolder(path), rmdir(path, 's'); end
end
