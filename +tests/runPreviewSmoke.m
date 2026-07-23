function result = runPreviewSmoke(path)
%RUNPREVIEWSMOKE Validate metadata and Chunk-boundary invariance.

if nargin < 1
    path = '/home/lzkj/lzkj_workspace/DMR_signal/1.bvsp';
end

cfgA = wbsr.defaultConfig();
cfgA.runtime.maxDurationSec = 0.1;
cfgA.runtime.printProgress = false;
cfgA.io.chunkDurationSec = 0.010;
[overviewA, reportA] = wbsr.pipeline.previewFile(path, ...
    'Config', cfgA);

cfgB = cfgA;
cfgB.io.chunkDurationSec = 0.0073;
[overviewB, reportB] = wbsr.pipeline.previewFile(path, ...
    'Config', cfgB);

assert(reportA.capture.sampleRateHz == 61.44e6);
assert(reportA.capture.centerFrequencyHz == 430.999e6);
assert(reportA.capture.analogBandwidthHz == 52e6);
assert(reportA.capture.headerBytes == 112);
assert(isequal(overviewA.sourceSampleStart, ...
    overviewB.sourceSampleStart));
assert(isequal(overviewA.sourceSampleEnd, ...
    overviewB.sourceSampleEnd));
assert(isequal(overviewA.powerDb, overviewB.powerDb));

conflictCfg = cfgA;
conflictCfg.io.sampleRateHz = 48e6;
try
    wbsr.io.captureInfo(path, conflictCfg.io);
    error('tests:runPreviewSmoke:MissingConflict', ...
        'Expected a metadata-conflict error.');
catch exception
    assert(strcmp(exception.identifier, ...
        'wbsr:io:captureInfo:MetadataConflict'));
end

result = struct( ...
    'passed', true, ...
    'testedDurationSec', reportA.processedDurationSec, ...
    'frameCount', reportA.stftFrameCount, ...
    'chunkCountA', reportA.chunkCount, ...
    'chunkCountB', reportB.chunkCount, ...
    'maxChunkSplitDifferenceDb', 0);
end
