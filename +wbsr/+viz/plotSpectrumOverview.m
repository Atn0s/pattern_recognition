function fig = plotSpectrumOverview(overview, varargin)
%PLOTSPECTRUMOVERVIEW Plot and optionally save a coarse time-frequency map.

p = inputParser;
p.addRequired('overview', @(x) isstruct(x) && isscalar(x));
p.addParameter('Visible', 'on', ...
    @(x) any(strcmpi(char(x), {'on', 'off'})));
p.addParameter('DynamicRangeDb', 80, ...
    @(x) isnumeric(x) && isscalar(x) && isfinite(x) && x > 0);
p.addParameter('OutputPath', '', @mustBeTextScalar);
p.addParameter('ResolutionDpi', 160, ...
    @(x) isnumeric(x) && isscalar(x) && isfinite(x) && x > 0);
p.parse(overview, varargin{:});

if isempty(overview.timeSec) || isempty(overview.rfFrequencyHz)
    error('wbsr:viz:plotSpectrumOverview:Empty', ...
        'SpectrumOverview contains no display bins.');
end

fig = figure( ...
    'Visible', char(p.Results.Visible), ...
    'Color', 'w', ...
    'Name', 'WBSR Coarse Spectrum Overview');
ax = axes(fig);
imagesc(ax, overview.timeSec, ...
    overview.rfFrequencyHz ./ 1e6, overview.powerDb);
axis(ax, 'xy');
xlabel(ax, 'Time (s)');
ylabel(ax, 'RF frequency (MHz)');
annotationText = sprintf( ...
    'NFFT %d | frame period %.3f ms | %d x %d display bins', ...
    overview.nfft, ...
    1000 * overview.hopSamples / overview.sampleRateHz, ...
    numel(overview.rfFrequencyHz), numel(overview.timeSec));
title(ax, sprintf('Coarse STFT overview: %s', ...
    overview.captureId), 'Interpreter', 'none');
grid(ax, 'off');
colormap(ax, turbo(256));
colorbarHandle = colorbar(ax);
colorbarHandle.Label.String = 'Power spectral density (dBFS/Hz)';

[lowerLimit, upperLimit] = displayLimits( ...
    overview.powerDb, p.Results.DynamicRangeDb);
clim(ax, [lowerLimit, upperLimit]);
text(ax, 0.99, 0.985, annotationText, ...
    'Units', 'normalized', ...
    'HorizontalAlignment', 'right', ...
    'VerticalAlignment', 'top', ...
    'FontSize', 8, ...
    'Color', 'k', ...
    'BackgroundColor', 'w', ...
    'Margin', 2, ...
    'Interpreter', 'none');

outputPath = char(p.Results.OutputPath);
if ~isempty(outputPath)
    outputDir = fileparts(outputPath);
    if ~isempty(outputDir) && exist(outputDir, 'dir') ~= 7
        mkdir(outputDir);
    end
    exportgraphics(fig, outputPath, ...
        'Resolution', p.Results.ResolutionDpi);
end
end

function [lowerLimit, upperLimit] = displayLimits(powerDb, dynamicRangeDb)
finiteValues = powerDb(isfinite(powerDb));
if isempty(finiteValues)
    lowerLimit = -dynamicRangeDb;
    upperLimit = 0;
    return;
end

maxSamples = 200000;
if numel(finiteValues) > maxSamples
    indices = round(linspace(1, numel(finiteValues), maxSamples));
    finiteValues = finiteValues(indices);
end
finiteValues = sort(double(finiteValues(:)));
upperIndex = max(1, ceil(0.995 * numel(finiteValues)));
upperLimit = finiteValues(upperIndex);
lowerLimit = upperLimit - dynamicRangeDb;
if lowerLimit == upperLimit
    lowerLimit = upperLimit - 1;
end
end
