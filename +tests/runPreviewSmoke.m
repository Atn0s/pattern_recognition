function result = runPreviewSmoke(path)
%RUNPREVIEWSMOKE Validate metadata and Chunk-boundary invariance.

if nargin < 1
    path = '/home/lzkj/lzkj_workspace/DMR_signal/1.bvsp';
end

cfgA = wbsr.defaultConfig();
cfgA.runtime.maxDurationSec = 0.1;
cfgA.runtime.printProgress = false;
cfgA.display.showFigure = false;
cfgA.io.chunkDurationSec = 0.010;
[overviewA, reportA] = wbsr.pipeline.previewFile(path, cfgA);

cfgB = cfgA;
cfgB.io.chunkDurationSec = 0.0073;
[overviewB, reportB] = wbsr.pipeline.previewFile(path, cfgB);

assert(reportA.capture.sampleRateHz == 61.44e6);
assert(reportA.capture.centerFrequencyHz == 430.999e6);
assert(reportA.capture.analogBandwidthHz == 52e6);
assert(reportA.capture.headerBytes == 112);
assert(isequal(overviewA.sourceSampleStart, ...
    overviewB.sourceSampleStart));
assert(isequal(overviewA.sourceSampleEnd, ...
    overviewB.sourceSampleEnd));
assert(isequal(overviewA.powerDb, overviewB.powerDb));
assert(isequaln(overviewA.noiseDb, overviewB.noiseDb));
assert(isequaln(overviewA.excessDb, overviewB.excessDb));
assert(isequal(overviewA.noiseConfidence, ...
    overviewB.noiseConfidence));

result = struct( ...
    'passed', true, ...
    'testedDurationSec', reportA.processedDurationSec, ...
    'frameCount', reportA.stftFrameCount, ...
    'chunkCountA', reportA.chunkCount, ...
    'chunkCountB', reportB.chunkCount, ...
    'maxChunkSplitDifferenceDb', 0, ...
    'noiseConfidence', reportA.noiseConfidence);
end
