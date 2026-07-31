function packageSpectra = exportCapturePackageSpectrumImages(packageSpectra, spectrumDirectory)
%EXPORTCAPTUREPACKAGESPECTRUMIMAGES 把逐包宽带PSD导出为最终PNG。
%
% spectrumDirectory是批次下的最终频谱图目录。每个ready元素生成一张
% 140 dpi PNG，并把绝对路径写回对应packageSpectrum.imagePath。

if ~isfolder(spectrumDirectory)
    mkdir(spectrumDirectory);
end

for packageIndex = 1:numel(packageSpectra)
    if ~strcmp(packageSpectra(packageIndex).status, 'ready')
        continue;
    end

    imageFileName = sprintf('package_%06d_spectrum.png', ...
        packageSpectra(packageIndex).packageIndex);
    imagePath = fullfile(spectrumDirectory, imageFileName);
    figureHandle = wbsr.viz.plotCapturePackageSpectrum( ...
        packageSpectra(packageIndex), 'off');
    closeFigureWhenDone = onCleanup(@() close(figureHandle));
    exportgraphics(figureHandle, imagePath, 'Resolution', 140);
    packageSpectra(packageIndex).imagePath = imagePath;
    clear closeFigureWhenDone;
end
end
