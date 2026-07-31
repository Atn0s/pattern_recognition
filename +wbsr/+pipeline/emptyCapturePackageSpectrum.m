function packageSpectrum = emptyCapturePackageSpectrum()
%EMPTYCAPTUREPACKAGESPECTRUM 创建一个尚未生成的逐包宽带频谱结果。

packageSpectrum.packageIndex = 0;
packageSpectrum.capturePath = '';
packageSpectrum.captureFileName = '';
packageSpectrum.status = 'unavailable';
packageSpectrum.sampleRateHz = 0;
packageSpectrum.centerFrequencyHz = NaN;
packageSpectrum.analogBandwidthHz = 0;
packageSpectrum.processedDurationSec = 0;
packageSpectrum.frequencyBinCount = 0;
packageSpectrum.rfFrequencyHz = zeros(0, 1);
packageSpectrum.averagePowerDb = single(zeros(0, 1));
packageSpectrum.searchFloorDb = NaN;
packageSpectrum.detectionThresholdDb = NaN;
packageSpectrum.candidateCount = 0;
packageSpectrum.candidates = repmat(struct(), 0, 1);
packageSpectrum.imagePath = '';
end
