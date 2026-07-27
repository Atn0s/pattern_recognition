function result = runPreviewSmoke(sourcePath)
%RUNPREVIEWSMOKE 验证 BVSP 元数据和 Chunk 切分不变性。

if nargin < 1
    sourcePath = '/home/lzkj/lzkj_workspace/DMR_signal/1.bvsp';
end

referenceConfig = wbsr.defaultConfig();
referenceConfig.runtime.maxDurationSec = 0.1;
referenceConfig.runtime.printProgress = false;
referenceConfig.display.showFigure = false;
referenceConfig.io.chunkDurationSec = 0.010;
[referenceOverview, referenceReport] = wbsr.pipeline.previewFile(sourcePath, referenceConfig);

% 第二次只改变 I/O Chunk 大小；所有算法 Frame 和数值结果都应相同。
alternateChunkConfig = referenceConfig;
alternateChunkConfig.io.chunkDurationSec = 0.0073;
[alternateChunkOverview, alternateChunkReport] = wbsr.pipeline.previewFile(sourcePath, alternateChunkConfig);

assert(referenceReport.capture.sampleRateHz == 61.44e6);
assert(referenceReport.capture.centerFrequencyHz == 430.999e6);
assert(referenceReport.capture.analogBandwidthHz == 52e6);
assert(referenceReport.capture.headerBytes == 112);
assert(isequal(referenceOverview.sourceSampleStart, alternateChunkOverview.sourceSampleStart));
assert(isequal(referenceOverview.sourceSampleEnd, alternateChunkOverview.sourceSampleEnd));
assert(isequal(referenceOverview.powerDb, alternateChunkOverview.powerDb));
assert(isequaln(referenceOverview.powerAboveCfarThresholdDb, alternateChunkOverview.powerAboveCfarThresholdDb));
assert(isequal(referenceOverview.frameRegionMask, alternateChunkOverview.frameRegionMask));
assert(isequal(referenceOverview.qualifiedTrackMask, alternateChunkOverview.qualifiedTrackMask));
assert(referenceReport.cfarDetectionCellCount == alternateChunkReport.cfarDetectionCellCount);
assert(referenceReport.frameRegionCount == alternateChunkReport.frameRegionCount);
assert(referenceReport.maximumRegionCountPerFrame == alternateChunkReport.maximumRegionCountPerFrame);
assert(referenceReport.totalTrackCount == alternateChunkReport.totalTrackCount);
assert(referenceReport.qualifiedTrackCount == alternateChunkReport.qualifiedTrackCount);
assert(referenceReport.rejectedTrackCount == alternateChunkReport.rejectedTrackCount);
assert(isequaln(referenceReport.qualifiedTracks, alternateChunkReport.qualifiedTracks));
assert(referenceReport.stftOverlapSamples == round(referenceReport.stftNfft * 0.2));

result = struct( ...
    'passed', true, ...
    'testedDurationSec', referenceReport.processedDurationSec, ...
    'frameCount', referenceReport.stftFrameCount, ...
    'referenceChunkCount', referenceReport.inputChunkCount, ...
    'alternateChunkCount', alternateChunkReport.inputChunkCount, ...
    'maxChunkSplitDifferenceDb', 0, ...
    'cfarDetectionCellCount', referenceReport.cfarDetectionCellCount, ...
    'frameRegionCount', referenceReport.frameRegionCount, ...
    'qualifiedTrackCount', referenceReport.qualifiedTrackCount);
end
