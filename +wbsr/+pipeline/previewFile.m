function [overview, report] = previewFile(path, varargin)
%PREVIEWFILE Build a bounded coarse-STFT overview from one IQ file.
%
% [overview, report] = wbsr.pipeline.previewFile(path)
% [overview, report] = wbsr.pipeline.previewFile(path, ...
%     'Config', cfg, 'OutputPath', '/tmp/preview.png')
%
% This is an A0/A1 preview path. It does not perform noise estimation,
% CFAR, candidate tracking, channel extraction, or protocol recognition.

p = inputParser;
p.addRequired('path', @mustBeTextScalar);
p.addParameter('Config', wbsr.defaultConfig(), ...
    @(x) isstruct(x) && isscalar(x));
p.addParameter('OutputPath', '', @mustBeTextScalar);
p.parse(path, varargin{:});

cfg = p.Results.Config;
capture = wbsr.io.captureInfo(path, cfg.io);
maxSamples = resolveMaxSamples(capture, cfg.runtime.maxDurationSec);

source = wbsr.io.fileSourceInit(capture, cfg.io, maxSamples);
sourceCleanup = onCleanup(@() closeSource(source));
stft = wbsr.spectrum.coarseStftInit(capture, cfg.search.spectrum);
overviewState = wbsr.spectrum.overviewInit( ...
    capture, stft, cfg.search.spectrum, maxSamples);

runTimer = tic;
chunkCount = uint64(0);
lastPrintedDecile = -1;
done = false;
while ~done
    [source, chunk, done] = wbsr.io.fileSourceRead(source);
    if ~isempty(chunk)
        [stft, frames] = wbsr.spectrum.coarseStftFeed(stft, chunk);
        overviewState = wbsr.spectrum.overviewAppend( ...
            overviewState, frames);
        chunkCount = chunkCount + uint64(1);
        if cfg.runtime.printProgress
            fraction = double(chunk.sourceSampleEnd) / double(maxSamples);
            decile = min(10, floor(10 * fraction));
            if decile > lastPrintedDecile
                fprintf('WBSR preview: %3.0f%% (%u/%u samples)\n', ...
                    100 * fraction, chunk.sourceSampleEnd, maxSamples);
                lastPrintedDecile = decile;
            end
        end
    end
end

[stft, tailFrames, flushReport] = ...
    wbsr.spectrum.coarseStftFlush(stft);
overviewState = wbsr.spectrum.overviewAppend( ...
    overviewState, tailFrames);
[overview, overviewState] = ...
    wbsr.spectrum.overviewFinalize(overviewState); %#ok<ASGLU>
elapsedSec = toc(runTimer);

outputPath = char(p.Results.OutputPath);
if ~isempty(outputPath)
    fig = wbsr.viz.plotSpectrumOverview(overview, ...
        'Visible', cfg.output.figureVisible, ...
        'DynamicRangeDb', cfg.output.dynamicRangeDb, ...
        'OutputPath', outputPath, ...
        'ResolutionDpi', cfg.output.figureResolutionDpi);
    if strcmpi(cfg.output.figureVisible, 'off')
        close(fig);
    end
end

processedDurationSec = double(maxSamples) / capture.sampleRateHz;
report = struct( ...
    'schemaVersion', '0.1', ...
    'capture', capture, ...
    'processedSamples', maxSamples, ...
    'processedDurationSec', processedDurationSec, ...
    'chunkCount', chunkCount, ...
    'stftFrameCount', stft.frameCount, ...
    'overviewTimeBins', numel(overview.timeSec), ...
    'overviewFrequencyBins', numel(overview.rfFrequencyHz), ...
    'discardedTailSamples', flushReport.discardedTailSamples, ...
    'elapsedSec', elapsedSec, ...
    'processingToSignalRatio', elapsedSec / processedDurationSec, ...
    'outputPath', outputPath, ...
    'scope', ['coarse spectrum preview only; no CFAR, candidate ' ...
              'tracking, extraction, or recognition']);
end

function maxSamples = resolveMaxSamples(capture, maxDurationSec)
validateattributes(maxDurationSec, {'numeric'}, ...
    {'scalar', 'real', 'positive'}, mfilename, ...
    'cfg.runtime.maxDurationSec');
if isinf(maxDurationSec)
    maxSamples = capture.sampleCount;
else
    requested = uint64(floor( ...
        maxDurationSec * capture.sampleRateHz));
    maxSamples = min(capture.sampleCount, requested);
end
if maxSamples == 0
    error('wbsr:pipeline:previewFile:EmptyDuration', ...
        'Configured maxDurationSec selects no input samples.');
end
end

function closeSource(source)
if ~source.closed
    wbsr.io.fileSourceClose(source);
end
end
