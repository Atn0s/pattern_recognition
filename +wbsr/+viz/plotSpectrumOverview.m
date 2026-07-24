function figureHandle = plotSpectrumOverview(overview, displayConfig, outputPath)
%PLOTSPECTRUMOVERVIEW 弹出频谱、噪声底和两种检测门限余量图。
%
% overview 中四个矩阵的行对应 RF 频率，列对应时间。outputPath 为空时不保存文件；showFigure 为 false 时创建隐藏 Figure 供导出使用。

if nargin < 3
    outputPath = '';
end

figureVisibility = 'off';
if displayConfig.showFigure
    figureVisibility = 'on';
end

figureHandle = figure('Visible', figureVisibility, 'Color', 'w', ...
    'Position', [100, 30, 1400, 1050], ...
    'Name', 'WBSR Spectrum, Noise, and CFAR Overview');
layout = tiledlayout(figureHandle, 4, 1, 'TileSpacing', 'compact', 'Padding', 'compact');

% 原始功率和噪声底共用色阶，二者的绝对 dB 值才能直接比较。
[lowerPowerDb, upperPowerDb] = powerDisplayLimits(overview.powerDb, displayConfig.powerRangeDb, ...
    displayConfig.typicalPowerColorPosition);

powerAxes = nexttile(layout);
imagesc(powerAxes, overview.timeSec, overview.rfFrequencyHz / 1e6, overview.powerDb);
axis(powerAxes, 'xy');
ylabel(powerAxes, 'RF (MHz)');
title(powerAxes, 'Measured coarse spectrum');
clim(powerAxes, [lowerPowerDb, upperPowerDb]);
powerColorbar = colorbar(powerAxes);
powerColorbar.Label.String = 'Power (dBFS/Hz)';

noiseAxes = nexttile(layout);
noiseImage = imagesc(noiseAxes, overview.timeSec, overview.rfFrequencyHz / 1e6, overview.noiseFloorDb);
noiseImage.AlphaData = isfinite(overview.noiseFloorDb);
noiseAxes.Color = [0.85, 0.85, 0.85];
axis(noiseAxes, 'xy');
ylabel(noiseAxes, 'RF (MHz)');
title(noiseAxes, 'Estimated noise floor');
clim(noiseAxes, [lowerPowerDb, upperPowerDb]);
noiseColorbar = colorbar(noiseAxes);
noiseColorbar.Label.String = 'Noise (dBFS/Hz)';

powerAboveNoiseAxes = nexttile(layout);
powerAboveNoiseImage = imagesc(powerAboveNoiseAxes, overview.timeSec, ...
    overview.rfFrequencyHz / 1e6, overview.powerAboveNoiseDb);
powerAboveNoiseImage.AlphaData = isfinite(overview.powerAboveNoiseDb);
powerAboveNoiseAxes.Color = [0.85, 0.85, 0.85];
axis(powerAboveNoiseAxes, 'xy');
ylabel(powerAboveNoiseAxes, 'RF (MHz)');
title(powerAboveNoiseAxes, 'Power above estimated noise');
clim(powerAboveNoiseAxes, displayConfig.powerAboveNoiseRangeDb);
powerAboveNoiseColorbar = colorbar(powerAboveNoiseAxes);
powerAboveNoiseColorbar.Label.String = 'Power above noise (dB)';

cfarAxes = nexttile(layout);
cfarImage = imagesc(cfarAxes, overview.timeSec, ...
    overview.rfFrequencyHz / 1e6, overview.powerAboveCfarThresholdDb);
cfarImage.AlphaData = isfinite(overview.powerAboveCfarThresholdDb);
cfarAxes.Color = [0.85, 0.85, 0.85];
axis(cfarAxes, 'xy');
xlabel(cfarAxes, 'Time (s)');
ylabel(cfarAxes, 'RF (MHz)');
title(cfarAxes, 'Power above CFAR threshold (detection > 0 dB)');
clim(cfarAxes, displayConfig.powerAboveCfarThresholdRangeDb);
cfarColorbar = colorbar(cfarAxes);
cfarColorbar.Label.String = 'Power above CFAR (dB)';

colormap(figureHandle, turbo(256));
linkaxes([powerAxes, noiseAxes, powerAboveNoiseAxes, cfarAxes], 'xy');
title(layout, sprintf('WBSR NoiseModel and CFAR: %s', overview.captureId), 'Interpreter', 'none');

description = sprintf('NFFT %d | overlap %.0f%% | frame hop %.3f ms | %d x %d bins | readiness %.0f%%', ...
    overview.nfft, 100 * overview.overlapSamples / overview.nfft, ...
    1000 * overview.hopSamples / overview.sampleRateHz, ...
    numel(overview.rfFrequencyHz), numel(overview.timeSec), ...
    100 * overview.noiseModelReadinessRatio(end));
text(powerAxes, 0.99, 0.97, description, 'Units', 'normalized', ...
    'HorizontalAlignment', 'right', 'VerticalAlignment', 'top', ...
    'FontSize', 8, 'Color', 'k', 'BackgroundColor', 'w', 'Margin', 2, ...
    'Interpreter', 'none');

if ~isempty(outputPath)
    outputDirectory = fileparts(outputPath);
    if ~isempty(outputDirectory) && ~isfolder(outputDirectory)
        mkdir(outputDirectory);
    end
    exportgraphics(figureHandle, outputPath, 'Resolution', displayConfig.exportResolutionDpi);
end
end

function [lowerPowerDb, upperPowerDb] = powerDisplayLimits(powerDb, powerRangeDb, typicalPowerColorPosition)
finitePowerDb = powerDb(isfinite(powerDb));

% 大矩阵只均匀抽样用于计算中位数，避免绘图统计成为主要耗时。
maximumStatisticsSampleCount = 200000;
if numel(finitePowerDb) > maximumStatisticsSampleCount
    statisticsSampleIndices = round(linspace(1, numel(finitePowerDb), maximumStatisticsSampleCount));
    finitePowerDb = finitePowerDb(statisticsSampleIndices);
end

% 中位功率代表典型背景；把它放在黄绿色附近，避免不同录制增益下整图
% 过度偏红或偏蓝。
typicalPowerDb = median(double(finitePowerDb(:)));
lowerPowerDb = typicalPowerDb - typicalPowerColorPosition * powerRangeDb;
upperPowerDb = lowerPowerDb + powerRangeDb;
end
