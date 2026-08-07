function [capture, processedSourceSampleCount, frequencySearch, report] = searchFile(sourcePath, cfg)
%SEARCHPSDCANDIDATESFILE 扫描一次完整录制并返回所有过门限频率候选。
%
% processedSourceSampleCount 是本次实际扫描的源复数样点数。函数只保留
% 一维平均 PSD，不保存逐帧频谱或完整宽带 IQ。

capture = sigproc.io.captureInfo(sourcePath, cfg.io);
processedSourceSampleCount = capture.sampleCount;
if isfinite(cfg.runtime.maxDurationSec)
    durationLimitedSampleCount = uint64(floor(cfg.runtime.maxDurationSec * capture.sampleRateHz));
    processedSourceSampleCount = min(processedSourceSampleCount, durationLimitedSampleCount);
end

fileSource = sigproc.io.fileSourceInit(capture, cfg.io, processedSourceSampleCount);
closeFileWhenDone = onCleanup(@() sigproc.io.fileSourceClose(fileSource));
psdState = sigproc.spectrum.wholeFilePsdInit(capture, cfg.frequencySearch);
processingTimer = tic;
nextProgressPercent = 10;
sourceEnded = false;

while ~sourceEnded
    [fileSource, iqChunk, sourceEnded] = sigproc.io.fileSourceRead(fileSource);
    if isempty(iqChunk)
        continue;
    end

    psdState = sigproc.spectrum.wholeFilePsdFeed(psdState, iqChunk);
    if cfg.runtime.printProgress
        nextProgressPercent = printProgress(iqChunk.sourceSampleEnd, processedSourceSampleCount, nextProgressPercent);
    end
end

[~, wholeFilePsd, psdReport] = sigproc.spectrum.wholeFilePsdFinish(psdState);
frequencySearch = sigproc.spectrum.findCandidates(capture, wholeFilePsd, cfg.search, cfg.frequencySearch);
frequencySearch.selectedCandidateRank = 0;

report.processedDurationSec = double(processedSourceSampleCount) / capture.sampleRateHz;
report.psdFrameCount = psdReport.frameCount;
report.psdNfft = psdReport.nfft;
report.psdOverlapSamples = psdReport.overlapSamples;
report.psdHopSamples = psdReport.hopSamples;
report.psdDiscardedTailSampleCount = psdReport.discardedTailSampleCount;
report.candidateCount = frequencySearch.candidateCount;
report.psdElapsedSec = toc(processingTimer);
end

function nextProgressPercent = printProgress(sourceSampleEnd, processedSourceSampleCount, nextProgressPercent)
% 进度只描述本次源文件遍历位置，不参与 PSD 状态。
processedPercent = floor(100 * double(sourceSampleEnd) / double(processedSourceSampleCount));
while processedPercent >= nextProgressPercent
    fprintf('PSD scan: %3d%%\n', nextProgressPercent);
    nextProgressPercent = nextProgressPercent + 10;
end
end
