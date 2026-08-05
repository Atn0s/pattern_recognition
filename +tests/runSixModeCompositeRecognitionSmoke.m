function result = runSixModeCompositeRecognitionSmoke()
%RUNSIXMODECOMPOSITERECOGNITIONSMOKE 验证六路宽带合成输入中的 TMO。
%
% 本项依赖本机五路 Golden Fixture 和公开 TMO WAV，会生成约 62 MiB
% 临时 RAWIQ，因此作为显式验收运行，不加入日常 tests.runAll。

projectRoot = fileparts(fileparts(mfilename('fullpath')));
baseFixturePath = '/home/lzkj/lzkj_workspace/matlab_docs/signal_data/synthesized_5sync_2.5MHz.rawiq';
tmoSourcePath = fullfile(projectRoot, 'tetra_tmo', 'data', '12-04-29_423375kHz.wav');
if ~isfile(baseFixturePath) || ~isfile([baseFixturePath, '.json']) || ~isfile(tmoSourcePath)
    result.passed = true;
    result.status = 'skipped';
    result.reason = 'local_composite_fixture_sources_are_not_present';
    return;
end

outputPath = [tempname, '.rawiq'];
deleteFixtureWhenDone = onCleanup(@() deleteFixture(outputPath));
manifest = tests.synthesizeSixModeCompositeFixture(baseFixturePath, tmoSourcePath, outputPath);

cfg = wbsr.defaultConfig();
cfg.runtime.printProgress = false;
cfg.display.showFigure = false;
[frequencySearch, ~, identifications, decoderStreams, report] = ...
    wbsr.pipeline.previewPsdRecognitionFile(outputPath, cfg);

expectedFrequencyOffsetsHz = [-800e3; -400e3; -200e3; 200e3; 400e3; 800e3];
expectedStandards = {'DMR'; 'P25_PHASE1'; 'TETRA_TMO'; 'dPMR'; 'NXDN96'; 'TETRA_DMO'};
matchedCandidateIndices = zeros(numel(expectedFrequencyOffsetsHz), 1);
for expectedIndex = 1:numel(expectedFrequencyOffsetsHz)
    frequencyErrorsHz = abs([identifications.estimatedCarrierRfFrequencyHz].' - expectedFrequencyOffsetsHz(expectedIndex));
    [minimumFrequencyErrorHz, candidateIndex] = min(frequencyErrorsHz);
    assert(minimumFrequencyErrorHz < 5e3);
    matchedCandidateIndices(expectedIndex) = candidateIndex;
    assert(strcmp(identifications(candidateIndex).status, 'confirmed'));
    assert(strcmp(identifications(candidateIndex).standard, expectedStandards{expectedIndex}));
end

assert(numel(unique(matchedCandidateIndices)) == numel(expectedFrequencyOffsetsHz));
assert(frequencySearch.candidateCount == numel(expectedFrequencyOffsetsHz));
assert(report.confirmedCandidateCount == numel(expectedFrequencyOffsetsHz));
assert(report.ddc.inputPassCount == 1);

tmoCandidateIndex = matchedCandidateIndices(3);
tmoIdentification = identifications(tmoCandidateIndex);
tmoStream = decoderStreams(tmoCandidateIndex);
assert(tmoIdentification.protocolParameters.colourCode == 14);
assert(tmoIdentification.protocolParameters.mcc == 250);
assert(tmoIdentification.protocolParameters.mnc == 78);
assert(tmoIdentification.protocolParameters.bschCrcResidual == hex2dec('1D0F'));
assert(tmoStream.ready);
assert(strcmp(tmoStream.backendHint, 'tetra-kit'));
assert(strcmp(tmoStream.streamType, 'hard_decision_bits'));
assert(tmoStream.bitCount > uint64(150000));

dmoCandidateIndex = matchedCandidateIndices(6);
assert(~decoderStreams(dmoCandidateIndex).ready);
assert(strcmp(decoderStreams(dmoCandidateIndex).reason, 'tetra_dmo_has_no_dsd_decoder'));
dsdCandidateIndices = matchedCandidateIndices([1 2 4 5]);
assert(all([decoderStreams(dsdCandidateIndices).ready]));
assert(all(strcmp({decoderStreams(dsdCandidateIndices).backendHint}, 'dsd-fme')));

result.passed = true;
result.status = 'passed';
result.candidateCount = frequencySearch.candidateCount;
result.confirmedStandards = expectedStandards;
result.tmoFrequencyOffsetHz = manifest.tmoFrequencyOffsetHz;
result.tmoBitCount = tmoStream.bitCount;
result.tmoColourCode = tmoIdentification.protocolParameters.colourCode;
result.tmoMcc = tmoIdentification.protocolParameters.mcc;
result.tmoMnc = tmoIdentification.protocolParameters.mnc;
clear deleteFixtureWhenDone;
end

function deleteFixture(outputPath)
if isfile(outputPath)
    delete(outputPath);
end
manifestPath = [outputPath, '.json'];
if isfile(manifestPath)
    delete(manifestPath);
end
end
