function packageSpectrum = makeCapturePackageSpectrum(packageIndex, capturePath, capture, frequencySearch, processedDurationSec)
%MAKECAPTUREPACKAGESPECTRUM 提取最终显示所需的逐包宽带PSD数据。
%
% frequencySearch来自整文件Welch平均PSD。rfFrequencyHz和averagePowerDb
% 都是frequencyBinCount x 1列向量，单位分别为Hz和dBFS/Hz；函数不保留
% averagePowerLinear或逐Frame频谱。

[~, captureFileStem, captureFileExtension] = fileparts(capturePath);
packageSpectrum = wbsr.pipeline.emptyCapturePackageSpectrum();
packageSpectrum.packageIndex = packageIndex;
packageSpectrum.capturePath = capturePath;
packageSpectrum.captureFileName = [captureFileStem captureFileExtension];
packageSpectrum.status = 'ready';
packageSpectrum.sampleRateHz = capture.sampleRateHz;
packageSpectrum.centerFrequencyHz = capture.centerFrequencyHz;
packageSpectrum.analogBandwidthHz = capture.analogBandwidthHz;
packageSpectrum.processedDurationSec = processedDurationSec;
packageSpectrum.frequencyBinCount = numel(frequencySearch.rfFrequencyHz);
packageSpectrum.rfFrequencyHz = frequencySearch.rfFrequencyHz;
packageSpectrum.averagePowerDb = single(frequencySearch.averagePowerDb);
packageSpectrum.searchFloorDb = frequencySearch.searchFloorDb;
packageSpectrum.detectionThresholdDb = frequencySearch.detectionThresholdDb;
packageSpectrum.candidateCount = frequencySearch.candidateCount;
packageSpectrum.candidates = frequencySearch.candidates;
end
