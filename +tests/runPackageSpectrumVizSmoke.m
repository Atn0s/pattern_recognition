function result = runPackageSpectrumVizSmoke()
%RUNPACKAGESPECTRUMVIZSMOKE 验证展示DTO、无窗口绘图和PNG导出。

emptySpectrum = sigproc.viz.emptyPackageSpectrum();
expectedFields = {'packageIndex'; 'capturePath'; 'captureFileName'; 'status'; ...
    'sampleRateHz'; 'centerFrequencyHz'; 'analogBandwidthHz'; ...
    'processedDurationSec'; 'frequencyBinCount'; 'rfFrequencyHz'; ...
    'averagePowerDb'; 'searchFloorDb'; 'detectionThresholdDb'; ...
    'candidateCount'; 'candidates'; 'imagePath'};
assert(isequal(fieldnames(emptySpectrum), expectedFields));

capture.sampleRateHz = 192e3;
capture.centerFrequencyHz = 100e6;
capture.analogBandwidthHz = 160e3;
frequencySearch.rfFrequencyHz = linspace(99.92e6, 100.08e6, 64).';
frequencySearch.averagePowerDb = linspace(-90, -40, 64).';
frequencySearch.searchFloorDb = -88;
frequencySearch.detectionThresholdDb = -70;
frequencySearch.candidateCount = 1;
frequencySearch.candidates.rank = 1;
frequencySearch.candidates.centerRfFrequencyHz = 100.03e6;
frequencySearch.candidates.centerFrequencyOffsetHz = 30e3;
frequencySearch.candidates.peakRfFrequencyHz = 100.03e6;
frequencySearch.candidates.peakPowerDb = -42;
frequencySearch.candidates.powerAboveFloorDb = 35;
packageSpectrum = sigproc.viz.makePackageSpectrum( ...
    7, '/tmp/capture_000007.dat', capture, frequencySearch, 0.25);
assert(strcmp(packageSpectrum.status, 'ready'));
assert(packageSpectrum.frequencyBinCount == 64);
assert(isa(packageSpectrum.averagePowerDb, 'single'));

figureHandle = sigproc.viz.plotPackageSpectrum(packageSpectrum, 'off');
figureCleanup = onCleanup(@() close(figureHandle));
assert(isgraphics(figureHandle, 'figure'));

spectrumDirectory = [tempname, '_spectra'];
directoryCleanup = onCleanup(@() removeDirectory(spectrumDirectory));
exportedSpectrum = sigproc.viz.exportPackageSpectrumImages( ...
    packageSpectrum, spectrumDirectory);
assert(isfile(exportedSpectrum.imagePath));
[~, imageName, imageExtension] = fileparts(exportedSpectrum.imagePath);
assert(strcmp([imageName imageExtension], 'package_000007_spectrum.png'));
imageInfo = imfinfo(exportedSpectrum.imagePath);
assert(imageInfo.Width > imageInfo.Height);

result.passed = true;
result.fieldCount = numel(expectedFields);
result.imageWidth = imageInfo.Width;
result.imageHeight = imageInfo.Height;
clear directoryCleanup figureCleanup;
end

function removeDirectory(directoryPath)
if isfolder(directoryPath)
    rmdir(directoryPath, 's');
end
end
