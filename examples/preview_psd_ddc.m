%PREVIEW_PSD_DDC 从整段宽带IQ搜索候选、执行五制式确认并调用DSD后端。
projectRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(projectRoot);

% sourcePath 指向 capture.m 完成一次采集后写出的完整二进制 IQ 文件。
% 两遍都按 Chunk 顺序读取，不会把 61.44 MS/s 的原始宽带 IQ 一次性载入内存。
% sourcePath = '/home/lzkj/lzkj_workspace/capture/ch9364Capture.dat';
% 使用五载波合成RAWIQ时，将上一行替换为下一行；同名JSON清单会自动读取。
sourcePath = '/home/lzkj/lzkj_workspace/matlab_docs/signal_data/synthesized_5sync_2.5MHz.rawiq';

cfg = wbsr.defaultConfig();

[frequencySearch, channelizedSignals, identifications, dsdStreams, report] = wbsr.pipeline.previewPsdRecognitionFile(sourcePath, cfg);

fprintf('Capture: %.6f MHz center, %.3f MS/s, %.3f s\n', ...
    report.capture.centerFrequencyHz / 1e6, report.capture.sampleRateHz / 1e6, report.processedDurationSec);
fprintf('Whole-file PSD: NFFT %d, %d Welch frames, %d candidates, %.3f s\n', ...
    report.psdNfft, report.psdFrameCount, report.candidateCount, report.psdElapsedSec);

for candidateIndex = 1:frequencySearch.candidateCount
    candidate = frequencySearch.candidates(candidateIndex);
    fprintf('  #%d: %.6f MHz, %.1f kHz coarse bandwidth, %.1f dB above floor\n', ...
        candidate.rank, candidate.centerRfFrequencyHz / 1e6, candidate.estimatedBandwidthHz / 1e3, candidate.powerAboveFloorDb);
end

if report.processedCandidateCount > 0
    fprintf('Direct DDC: all %d candidates in one source-file pass, %.3f s total\n', report.processedCandidateCount, report.ddcElapsedSec);
else
    fprintf('Direct DDC: no candidate exceeded the search threshold\n');
end

fprintf('Channel inspection: all %d candidates, %.3f s total\n', report.processedCandidateCount, report.channelInspectionElapsedSec);
for candidateIndex = 1:numel(identifications)
    channelizedSignal = channelizedSignals(candidateIndex);
    identification = identifications(candidateIndex);
    dsdStream = dsdStreams(candidateIndex);
    fprintf('\nCandidate #%d: %.6f MHz coarse center, %.1f dB above floor\n', ...
        identification.candidateRank, channelizedSignal.centerRfFrequencyHz / 1e6, identification.candidatePowerAboveFloorDb);
    fprintf('  Channel parameters: %.6f MHz carrier, %.1f Hz residual offset, %.1f kHz 99%% occupied bandwidth\n', ...
        identification.estimatedCarrierRfFrequencyHz / 1e6, identification.residualFrequencyOffsetHz, identification.refinedEstimatedBandwidthHz / 1e3);
    fprintf('  Protocol result: %s / %s, %.3f s (%s)\n', identification.status, identification.standard, ...
        report.channelInspectionElapsedSecByCandidate(candidateIndex), identification.reason);
    if strcmp(identification.status, 'confirmed')
        fprintf('  Protocol evidence: %s %s, sync %.3f, %d bit errors, validation %s\n', ...
            identification.trafficType, identification.syncType, identification.syncScore, identification.syncBitErrors, identification.validationType);
        fprintf('  Air interface: %s, %s, %.1f ksymbol/s, %.1f kHz nominal channel\n', ...
            identification.modulation, identification.channelAccess, identification.symbolRateHz / 1e3, identification.nominalChannelBandwidthHz / 1e3);
        if any(strcmp(identification.standard, {'DMR', 'P25_PHASE1', 'dPMR', 'NXDN96'}))
            fprintf('  Estimated outer deviation: %.1f Hz\n', identification.protocolParameters.estimatedOuterDeviationHz);
        end
        if strcmp(identification.standard, 'DMR') && strcmp(identification.trafficType, 'DATA')
            fprintf('  Slot Type: Colour Code %d, Data Type %d (%s), corrected bits %d\n', ...
                identification.protocolParameters.colourCode, identification.protocolParameters.dataType, ...
                identification.protocolParameters.dataTypeName, identification.validationErrorCount);
        elseif strcmp(identification.standard, 'P25_PHASE1')
            fprintf('  P25 NID: NAC 0x%03X, DUID 0x%X (%s), corrected bits %d\n', ...
                identification.protocolParameters.nac, identification.protocolParameters.duid, ...
                identification.protocolParameters.duidName, identification.validationErrorCount);
        elseif strcmp(identification.standard, 'dPMR')
            polarityLabel = 'normal';
            if identification.protocolParameters.polarityInverted
                polarityLabel = 'inverted';
            end
            fprintf('  dPMR protected block: frame %.0f, message type %.0f, end type %.0f, corrected bits %d, polarity %s\n', ...
                identification.protocolParameters.frameNumber, identification.protocolParameters.messageType, ...
                identification.protocolParameters.endType, identification.validationErrorCount, polarityLabel);
        elseif strcmp(identification.standard, 'NXDN96')
            fprintf('  NXDN LICH: 0x%02X, %s/%s, RAN %.0f, structure %.0f\n', ...
                identification.protocolParameters.lichValue, identification.protocolParameters.rfChannelType, ...
                identification.protocolParameters.functionalChannel, identification.protocolParameters.ran, ...
                identification.protocolParameters.structure);
        elseif strcmp(identification.standard, 'TETRA_DMO')
            fprintf('  TETRA SCH/S: system %d, frame %d, slot %d, communication type %d\n', ...
                identification.protocolParameters.systemCode, identification.protocolParameters.frameNumber, ...
                identification.protocolParameters.slotNumber, identification.protocolParameters.communicationType);
        end
    end

    if dsdStream.ready
        fprintf('  DSD input: %s, %.1f kS/s, %s, %d samples\n', ...
            dsdStream.streamType, dsdStream.sampleRateHz / 1e3, dsdStream.sampleFormat, dsdStream.sampleCount);
    else
        fprintf('  DSD input: not generated (%s)\n', dsdStream.reason);
    end
end

[decoderResults, decoderReport] = wbsr.dsd.decode(dsdStreams, cfg.dsd, cfg.dsdFme);
fprintf('\nDSD-FME: %d started, %d decoded audio, %d skipped, %.3f s\n', ...
    decoderReport.fmeStartedCount, ...
    decoderReport.decodedAudioCount, decoderReport.skippedCount, decoderReport.elapsedSec);
if ~isempty(decoderReport.runDirectory)
    fprintf('  Run directory: %s\n', decoderReport.runDirectory);
end

for resultIndex = 1:numel(decoderResults)
    result = decoderResults(resultIndex);
    if isempty(result.backend)
        backendLabel = 'none';
    else
        backendLabel = result.backend;
    end
    fprintf('  Candidate #%d %s [%s]: %s\n', result.candidateRank, result.standard, backendLabel, result.status);
    if result.decodedAudioReady
        fprintf('    DSD input: %s\n', result.inputWavPath);
        fprintf('    Decoded voice: %s\n', result.decodedWavPath);
        fprintf('    Decoder log: %s\n', result.logPath);
    elseif ~isempty(result.reason)
        fprintf('    Reason: %s\n', result.reason);
    end
end
