function fig = plotSpectrumOverview(overview, cfg, outputPath)
%PLOTSPECTRUMOVERVIEW Display spectrum and noise maps, then optionally save.

if nargin < 3
    outputPath = '';
end

visibility = 'off';
if cfg.showFigure
    visibility = 'on';
end

fig = figure( ...
    'Visible', visibility, ...
    'Color', 'w', ...
    'Position', [100, 60, 1400, 900], ...
    'Name', 'WBSR Spectrum and Noise Overview');
layout = tiledlayout(fig, 3, 1, ...
    'TileSpacing', 'compact', ...
    'Padding', 'compact');

[lowerPowerDb, upperPowerDb] = displayLimits( ...
    overview.powerDb, cfg.dynamicRangeDb);

powerAxes = nexttile(layout);
imagesc(powerAxes, overview.timeSec, ...
    overview.rfFrequencyHz / 1e6, overview.powerDb);
axis(powerAxes, 'xy');
ylabel(powerAxes, 'RF (MHz)');
title(powerAxes, 'Measured coarse spectrum');
clim(powerAxes, [lowerPowerDb, upperPowerDb]);
powerColorbar = colorbar(powerAxes);
powerColorbar.Label.String = 'Power (dBFS/Hz)';

noiseAxes = nexttile(layout);
noiseImage = imagesc(noiseAxes, overview.timeSec, ...
    overview.rfFrequencyHz / 1e6, overview.noiseDb);
noiseImage.AlphaData = isfinite(overview.noiseDb);
noiseAxes.Color = [0.85, 0.85, 0.85];
axis(noiseAxes, 'xy');
ylabel(noiseAxes, 'RF (MHz)');
title(noiseAxes, 'Estimated noise floor');
clim(noiseAxes, [lowerPowerDb, upperPowerDb]);
noiseColorbar = colorbar(noiseAxes);
noiseColorbar.Label.String = 'Noise (dBFS/Hz)';

excessAxes = nexttile(layout);
excessImage = imagesc(excessAxes, overview.timeSec, ...
    overview.rfFrequencyHz / 1e6, overview.excessDb);
excessImage.AlphaData = isfinite(overview.excessDb);
excessAxes.Color = [0.85, 0.85, 0.85];
axis(excessAxes, 'xy');
xlabel(excessAxes, 'Time (s)');
ylabel(excessAxes, 'RF (MHz)');
title(excessAxes, 'Power above estimated noise');
clim(excessAxes, cfg.excessRangeDb);
excessColorbar = colorbar(excessAxes);
excessColorbar.Label.String = 'Excess power (dB)';

colormap(fig, turbo(256));
linkaxes([powerAxes, noiseAxes, excessAxes], 'xy');
title(layout, sprintf('WBSR NoiseModel: %s', overview.captureId), ...
    'Interpreter', 'none');

description = sprintf( ...
    'NFFT %d | frame period %.3f ms | %d x %d bins | confidence %.0f%%', ...
    overview.nfft, ...
    1000 * overview.hopSamples / overview.sampleRateHz, ...
    numel(overview.rfFrequencyHz), numel(overview.timeSec), ...
    100 * overview.noiseConfidence(end));
text(powerAxes, 0.99, 0.97, description, ...
    'Units', 'normalized', ...
    'HorizontalAlignment', 'right', ...
    'VerticalAlignment', 'top', ...
    'FontSize', 8, ...
    'Color', 'k', ...
    'BackgroundColor', 'w', ...
    'Margin', 2, ...
    'Interpreter', 'none');

if ~isempty(outputPath)
    outputDirectory = fileparts(outputPath);
    if ~isempty(outputDirectory) && ~isfolder(outputDirectory)
        mkdir(outputDirectory);
    end
    exportgraphics(fig, outputPath, 'Resolution', cfg.resolutionDpi);
end
end

function [lowerLimit, upperLimit] = displayLimits(powerDb, dynamicRangeDb)
values = powerDb(isfinite(powerDb));

maxSamples = 200000;
if numel(values) > maxSamples
    indices = round(linspace(1, numel(values), maxSamples));
    values = values(indices);
end

values = sort(double(values(:)));
upperIndex = max(1, ceil(0.995 * numel(values)));
upperLimit = values(upperIndex);
lowerLimit = upperLimit - dynamicRangeDb;
end
