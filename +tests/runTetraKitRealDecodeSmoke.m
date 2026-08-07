function result = runTetraKitRealDecodeSmoke()
%RUNTETRAKITREALDECODESMOKE 验证真实 TMO bitstream 到语音 WAV 的主线后端。

projectRoot = fileparts(fileparts(mfilename('fullpath')));
bitPath = fullfile(projectRoot, 'tetra_tmo', 'artifacts', '12-04-29_423375kHz.bits');
referenceWavPath = fullfile(projectRoot, 'tetra_tmo', 'artifacts', 'tetra_kit', ...
    '12-04-29_423375kHz_usage22.wav');
cfg = sigproc.defaultConfig();
requiredPaths = {bitPath; referenceWavPath; cfg.tetraKit.decoderExecutablePath; ...
    cfg.tetraKit.recorderExecutablePath};
if ~all(cellfun(@isfile, requiredPaths))
    result.passed = true;
    result.status = 'skipped';
    result.reason = 'local_tetra_kit_golden_reference_is_not_present';
    return;
end

bitFileId = fopen(bitPath, 'rb');
inputBits = fread(bitFileId, inf, '*uint8');
fclose(bitFileId);
stream = makeTetraTmoStream(logical(inputBits));

outputRoot = [tempname '_tetra_kit_real'];
outputCleanup = onCleanup(@() removeDirectoryIfPresent(outputRoot));
cfg.tetraKit.outputRoot = outputRoot;
[decoderResult, decoderReport] = sigproc.decoder.tetraKit.decode(stream, cfg.tetraKit);

assert(strcmp(decoderResult.status, 'decoded'));
assert(decoderResult.started);
assert(decoderResult.recorderStarted);
assert(decoderResult.exitCode == 0);
assert(decoderResult.recorderExitCode == 0);
assert(decoderResult.protocolMessageCount == 147);
assert(decoderResult.tchSpeechMessageCount == 132);
assert(decoderResult.unencryptedTchSpeechMessageCount == 132);
assert(decoderResult.decodedAudioFileCount == 1);
assert(decoderResult.decodedSampleRateHz == 8e3);
assert(decoderResult.decodedSampleCount == uint64(23040));
assert(isfile(decoderResult.decodedWavPath));

generatedSamples = audioread(decoderResult.decodedWavPath, 'native');
referenceSamples = audioread(referenceWavPath, 'native');
assert(isequal(generatedSamples, referenceSamples));
assert(decoderReport.startedCount == 1);
assert(decoderReport.recorderStartedCount == 1);
assert(decoderReport.decodedAudioCount == 1);
assert(decoderReport.failedCount == 0);

result.passed = true;
result.status = decoderResult.status;
result.protocolMessageCount = decoderResult.protocolMessageCount;
result.tchSpeechMessageCount = decoderResult.tchSpeechMessageCount;
result.decodedSampleCount = decoderResult.decodedSampleCount;
result.audioMatchesReference = true;
end

function stream = makeTetraTmoStream(bits)
stream = sigproc.decoder.emptyInputStream();
stream.ready = true;
stream.candidateRank = 1;
stream.standard = 'TETRA_TMO';
stream.backendHint = 'tetra-kit';
stream.streamType = 'hard_decision_bits';
stream.centerRfFrequencyHz = 423.375e6;
stream.bitFormat = 'logical_column_one_bit_per_element';
stream.externalBitFormat = 'uint8_one_bit_per_byte';
stream.bitRateHz = 36e3;
stream.bits = bits(:);
stream.bitCount = uint64(numel(bits));
stream.reason = '';
end

function removeDirectoryIfPresent(directoryPath)
if isfolder(directoryPath)
    rmdir(directoryPath, 's');
end
end
