function [overview, report] = previewFile(path, cfg, outputPath)
%PREVIEWFILE Read one IQ file and build a coarse time-frequency view.
%
% overview = wbsr.pipeline.previewFile(path)
% overview = wbsr.pipeline.previewFile(path, cfg)
% overview = wbsr.pipeline.previewFile(path, cfg, outputPath)

if nargin < 2
    cfg = wbsr.defaultConfig();
end
if nargin < 3
    outputPath = '';
end

capture = wbsr.io.captureInfo(path, cfg.io);

sampleCount = capture.sampleCount;
if isfinite(cfg.runtime.maxDurationSec)
    requestedSamples = uint64( ...
        floor(cfg.runtime.maxDurationSec * capture.sampleRateHz));
    sampleCount = min(sampleCount, requestedSamples);
end

source = wbsr.io.fileSourceInit(capture, cfg.io, sampleCount);
% MATLAB's onCleanup plays the same role as an RAII file guard in C++.
closeFileWhenDone = onCleanup(@() wbsr.io.fileSourceClose(source));

stft = wbsr.spectrum.coarseStftInit(capture, cfg.spectrum);
noise = wbsr.noise.noiseModelInit(capture, stft, cfg.noise);
overviewState = wbsr.spectrum.overviewInit( ...
    capture, stft, cfg.spectrum, sampleCount);

timer = tic;
chunkCount = uint64(0);
nextProgressPercent = 10;
done = false;

while ~done
    [source, chunk, done] = wbsr.io.fileSourceRead(source);
    if isempty(chunk)
        continue;
    end

    [stft, frames] = wbsr.spectrum.coarseStftFeed(stft, chunk);
    [noise, noiseFrames] = wbsr.noise.noiseModelFeed(noise, frames);
    overviewState = wbsr.spectrum.overviewAppend( ...
        overviewState, frames, noiseFrames);
    chunkCount = chunkCount + uint64(1);

    if cfg.runtime.printProgress
        percent = floor(100 * double(chunk.sourceSampleEnd) ...
            / double(sampleCount));
        while percent >= nextProgressPercent
            fprintf('WBSR preview: %3d%%\n', nextProgressPercent);
            nextProgressPercent = nextProgressPercent + 10;
        end
    end
end

[stft, flushReport] = wbsr.spectrum.coarseStftFlush(stft);
overview = wbsr.spectrum.overviewFinalize(overviewState);
elapsedSec = toc(timer);

shouldPlot = cfg.display.showFigure || ~isempty(outputPath);
if shouldPlot
    fig = wbsr.viz.plotSpectrumOverview( ...
        overview, cfg.display, outputPath);
    if ~cfg.display.showFigure
        close(fig);
    end
end

processedDurationSec = double(sampleCount) / capture.sampleRateHz;
report = struct( ...
    'capture', capture, ...
    'processedSamples', sampleCount, ...
    'processedDurationSec', processedDurationSec, ...
    'chunkCount', chunkCount, ...
    'stftFrameCount', stft.frameCount, ...
    'overviewTimeBins', numel(overview.timeSec), ...
    'overviewFrequencyBins', numel(overview.rfFrequencyHz), ...
    'noiseWindowBins', noise.windowBins, ...
    'noiseConfidence', noise.confidence, ...
    'discardedTailSamples', flushReport.discardedTailSamples, ...
    'elapsedSec', elapsedSec, ...
    'processingToSignalRatio', elapsedSec / processedDurationSec, ...
    'figureDisplayed', cfg.display.showFigure, ...
    'outputPath', outputPath);
end
