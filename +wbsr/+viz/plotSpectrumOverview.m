function figureHandle = plotSpectrumOverview(overview, displayConfig, outputPath)
%PLOTSPECTRUMOVERVIEW 弹出粗频谱、CFAR 和逐帧 Region 三联图。
%
% overview 中所有矩阵的行对应 RF 频率，列对应时间。outputPath 为空时不保存文件；showFigure 为 false 时创建隐藏 Figure 供导出使用。

if nargin < 3
    outputPath = '';
end

figureVisibility = 'off';
if displayConfig.showFigure
    figureVisibility = 'on';
end

figureHandle = figure('Visible', figureVisibility, 'Color', 'w', ...
    'Position', [100, 80, 1400, 850], ...
    'Name', 'WBSR Spectrum, CFAR, and Region Overview');
layout = tiledlayout(figureHandle, 3, 1, 'TileSpacing', 'compact', 'Padding', 'compact');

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

cfarAxes = nexttile(layout);
cfarImage = imagesc(cfarAxes, overview.timeSec, ...
    overview.rfFrequencyHz / 1e6, overview.powerAboveCfarThresholdDb);
cfarImage.AlphaData = isfinite(overview.powerAboveCfarThresholdDb);
cfarAxes.Color = [0.85, 0.85, 0.85];
axis(cfarAxes, 'xy');
ylabel(cfarAxes, 'RF (MHz)');
title(cfarAxes, 'Power above CFAR threshold (detection > 0 dB)');
clim(cfarAxes, displayConfig.powerAboveCfarThresholdRangeDb);
cfarColorbar = colorbar(cfarAxes);
cfarColorbar.Label.String = 'Power above CFAR (dB)';

regionAxes = nexttile(layout);
imagesc(regionAxes, overview.timeSec, overview.rfFrequencyHz / 1e6, overview.frameRegionMask);
axis(regionAxes, 'xy');
xlabel(regionAxes, 'Time (s)');
ylabel(regionAxes, 'RF (MHz)');
title(regionAxes, 'Frame regions (frequency grouping only; not tracked signals)');
clim(regionAxes, [0, 1]);
regionColorbar = colorbar(regionAxes);
regionColorbar.Ticks = [0, 1];
regionColorbar.TickLabels = {'No region', 'Region'};

colormap(figureHandle, turbo(256));
colormap(regionAxes, [0.12, 0.14, 0.18; 1.00, 0.82, 0.10]);
linkaxes([powerAxes, cfarAxes, regionAxes], 'xy');
title(layout, sprintf('WBSR CFAR and Region: %s', overview.captureId), 'Interpreter', 'none');

description = sprintf('NFFT %d | overlap %.0f%% | frame hop %.3f ms | %d x %d bins | frame regions %d | qualified tracks %d, rejected %d', ...
    overview.nfft, 100 * overview.overlapSamples / overview.nfft, ...
    1000 * overview.hopSamples / overview.sampleRateHz, ...
    numel(overview.rfFrequencyHz), numel(overview.timeSec), ...
    overview.frameRegionCount, overview.qualifiedTrackCount, overview.rejectedTrackCount);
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
