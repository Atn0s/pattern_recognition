function presentationReport = finalizeCaptureDecodeSequence(sequenceDirectory, packageResults, cfg)
%FINALIZECAPTUREDECODESEQUENCE 汇总逐包结果并集中保存最终语音。
%
% sequenceDirectory是一个采集解码批次目录。packageResults按包号排列，
% 每个reportPath指向worker生成的逐包报告。函数只复制最终语音，不删除
% 任何输入或中间文件；调用方确认最终报告保存成功后再执行清理。

audioDirectory = fullfile(sequenceDirectory, 'decoded_audio');
if ~isfolder(audioDirectory)
    mkdir(audioDirectory);
end

maximumSignalCount = sum([packageResults.candidateCount]);
signalResults = repmat(emptySignalResult(), maximumSignalCount, 1);
signalResultCount = 0;
audioSequenceIndex = 0;
packageSpectra = repmat( ...
    wbsr.pipeline.emptyCapturePackageSpectrum(), numel(packageResults), 1);

for packageResultIndex = 1:numel(packageResults)
    packageResult = packageResults(packageResultIndex);
    [~, captureFileStem, captureFileExtension] = fileparts(packageResult.capturePath);
    packageSpectra(packageResultIndex).packageIndex = packageResult.packageIndex;
    packageSpectra(packageResultIndex).capturePath = packageResult.capturePath;
    packageSpectra(packageResultIndex).captureFileName = ...
        [captureFileStem captureFileExtension];
    if isempty(packageResult.reportPath) || ~isfile(packageResult.reportPath)
        continue;
    end

    loadedReport = load(packageResult.reportPath, 'packageReport');
    packageReport = loadedReport.packageReport;
    if isfield(packageReport, 'spectrum')
        packageSpectra(packageResultIndex) = packageReport.spectrum;
    end
    if ~isfield(packageReport, 'identifications')
        continue;
    end

    identifications = packageReport.identifications;
    decoderResults = packageReport.decoderResults;
    for identificationIndex = 1:numel(identifications)
        identification = identifications(identificationIndex);
        signalResult = makeSignalResult(packageResult.packageIndex, identification, cfg);

        decoderResultIndex = find([decoderResults.candidateRank] == identification.candidateRank, 1);
        if ~isempty(decoderResultIndex)
            decoderResult = decoderResults(decoderResultIndex);
            signalResult.decoderStatus = decoderResult.status;
            signalResult.decoderReason = decoderResult.reason;

            if decoderResult.decodedAudioReady
                decodedWavPaths = decoderResult.decodedWavPaths;
                if isempty(decodedWavPaths) && ~isempty(decoderResult.decodedWavPath)
                    decodedWavPaths = {decoderResult.decodedWavPath};
                end

                audioFileNames = cell(numel(decodedWavPaths), 1);
                decodedAudioPaths = cell(numel(decodedWavPaths), 1);
                for decodedWavIndex = 1:numel(decodedWavPaths)
                    sourceDecodedWavPath = decodedWavPaths{decodedWavIndex};
                    if ~isfile(sourceDecodedWavPath)
                        error('wbsr:pipeline:finalizeCaptureDecodeSequence:DecodedAudioMissing', ...
                            'Decoder marked audio ready, but the WAV file is missing: %s', sourceDecodedWavPath);
                    end

                    audioSequenceIndex = audioSequenceIndex + 1;
                    audioFileNames{decodedWavIndex} = makeAudioFileName(audioSequenceIndex, packageResult.packageIndex, ...
                        identification.candidateRank, identification.standard, ...
                        identification.estimatedCarrierRfFrequencyHz);
                    decodedAudioPaths{decodedWavIndex} = fullfile(audioDirectory, audioFileNames{decodedWavIndex});
                    copyfile(sourceDecodedWavPath, decodedAudioPaths{decodedWavIndex});
                end

                signalResult.voiceDecoded = true;
                signalResult.decodedAudioFileCount = numel(decodedAudioPaths);
                signalResult.decodedAudioFileName = audioFileNames{1};
                signalResult.decodedAudioPath = decodedAudioPaths{1};
                signalResult.decodedAudioFileNames = strjoin(audioFileNames, ';');
                signalResult.decodedAudioPaths = strjoin(decodedAudioPaths, ';');
            end
        end

        signalResult.resultLabel = resultLabel(signalResult);
        signalResultCount = signalResultCount + 1;
        signalResults(signalResultCount) = signalResult;
    end
end
signalResults = signalResults(1:signalResultCount);

spectrumDirectory = fullfile(sequenceDirectory, 'spectra');
packageSpectra = wbsr.viz.exportCapturePackageSpectrumImages( ...
    packageSpectra, spectrumDirectory);
summaryCsvPath = fullfile(sequenceDirectory, 'signal_summary.csv');
signalTable = struct2table(signalResults);
writetable(signalTable, summaryCsvPath);

presentationReport.sequenceDirectory = sequenceDirectory;
presentationReport.audioDirectory = audioDirectory;
presentationReport.spectrumDirectory = spectrumDirectory;
presentationReport.summaryCsvPath = summaryCsvPath;
presentationReport.minimumPowerAboveFloorDb = cfg.frequencySearch.minimumPowerAboveFloorDb;
presentationReport.processedPackageCount = numel(packageResults);
presentationReport.failedPackageCount = nnz(strcmp({packageResults.status}, 'failed'));
presentationReport.thresholdSignalCount = numel(signalResults);
presentationReport.confirmedSignalCount = nnz([signalResults.validationPassed]);
presentationReport.decodedVoiceCount = nnz([signalResults.voiceDecoded]);
presentationReport.decodedAudioFileCount = sum([signalResults.decodedAudioFileCount]);
presentationReport.signalResults = signalResults;
presentationReport.packageSpectrumCount = nnz(strcmp({packageSpectra.status}, 'ready'));
presentationReport.packageSpectra = packageSpectra;
presentationReport.createdAt = char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss.SSS'));
presentationReport.reportPath = fullfile(sequenceDirectory, 'presentation_report.mat');
save(presentationReport.reportPath, 'presentationReport');
end

function signalResult = makeSignalResult(packageIndex, identification, cfg)
signalResult = emptySignalResult();
signalResult.packageIndex = packageIndex;
signalResult.candidateRank = identification.candidateRank;

% 进入identifications的候选都已通过宽带PSD功率门限；额外保存相对门限
% 的裕量，便于区分刚刚过门限和明显高于门限的信号。
signalResult.thresholdPassed = true;
signalResult.candidatePowerAboveFloorDb = identification.candidatePowerAboveFloorDb;
signalResult.powerAboveThresholdDb = identification.candidatePowerAboveFloorDb - ...
    cfg.frequencySearch.minimumPowerAboveFloorDb;
signalResult.carrierRfFrequencyHz = identification.estimatedCarrierRfFrequencyHz;
signalResult.estimatedBandwidthHz = identification.refinedEstimatedBandwidthHz;
signalResult.recognitionStatus = identification.status;
signalResult.standard = identification.standard;
signalResult.validationPassed = identification.validationPassed;
signalResult.trafficType = identification.trafficType;
signalResult.modulation = identification.modulation;
signalResult.symbolRateHz = identification.symbolRateHz;
signalResult.syncType = identification.syncType;
signalResult.syncScore = identification.syncScore;
signalResult.syncBitErrors = identification.syncBitErrors;
signalResult.validationErrorCount = identification.validationErrorCount;
signalResult.recognitionReason = identification.reason;
end

function signalResult = emptySignalResult()
signalResult.packageIndex = 0;
signalResult.candidateRank = 0;
signalResult.thresholdPassed = false;
signalResult.candidatePowerAboveFloorDb = NaN;
signalResult.powerAboveThresholdDb = NaN;
signalResult.carrierRfFrequencyHz = NaN;
signalResult.estimatedBandwidthHz = NaN;
signalResult.recognitionStatus = '';
signalResult.standard = 'UNKNOWN';
signalResult.validationPassed = false;
signalResult.trafficType = '';
signalResult.modulation = '';
signalResult.symbolRateHz = NaN;
signalResult.syncType = '';
signalResult.syncScore = NaN;
signalResult.syncBitErrors = NaN;
signalResult.validationErrorCount = NaN;
signalResult.decoderStatus = 'not_started';
signalResult.voiceDecoded = false;
signalResult.decodedAudioFileCount = 0;
signalResult.resultLabel = '';
signalResult.decodedAudioFileName = '';
signalResult.decodedAudioPath = '';
signalResult.decodedAudioFileNames = '';
signalResult.decodedAudioPaths = '';
signalResult.recognitionReason = '';
signalResult.decoderReason = '';
end

function label = resultLabel(signalResult)
if signalResult.voiceDecoded
    label = '语音解码完成';
elseif signalResult.validationPassed
    label = '制式识别完成';
else
    label = '信号已过门限';
end
end

function audioFileName = makeAudioFileName(audioSequenceIndex, packageIndex, candidateRank, standard, carrierRfFrequencyHz)
safeStandard = regexprep(standard, '[^A-Za-z0-9_-]', '_');
if isempty(safeStandard)
    safeStandard = 'UNKNOWN';
end

if isfinite(carrierRfFrequencyHz)
    frequencyText = sprintf('%.0fHz', carrierRfFrequencyHz);
else
    frequencyText = 'unknownHz';
end

audioFileName = sprintf('voice_%06d_package_%06d_signal_%02d_%s_%s.wav', ...
    audioSequenceIndex, packageIndex, candidateRank, safeStandard, frequencyText);
end
