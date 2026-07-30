function result = runSequentialCaptureHardwareSmoke()
%RUNSEQUENTIALCAPTUREHARDWARESMOKE 用两个短包验证CH9364串行FIFO发布。
%
% 本测试需要192.178.1.10:5001设备在线，因此不加入普通离线runAll。

testRootDirectory = [tempname, '_capture_sequence'];
mkdir(testRootDirectory);
removeTestDirectoryWhenDone = onCleanup(@() rmdir(testRootDirectory, 's'));
sequenceDirectory = fullfile(testRootDirectory, 'sequence');

captureConfig = wbsr.capture.defaultProbeConfig();
captureConfig.receiver.sampleRateHz = 15.36e6;
captureConfig.receiver.analogBandwidthHz = 15.36e6;
captureConfig.capture.durationSec = 1024000 / captureConfig.receiver.sampleRateHz;
captureConfig.output.filePrefix = 'hardware_smoke';
captureConfig.runtime.printProgress = false;
requestedPackageCount = 2;

[completedCaptures, sequenceReport] = wbsr.capture.runSequentialCapture( ...
    captureConfig, requestedPackageCount, sequenceDirectory);

expectedSampleCount = uint64(1024000);
assert(numel(completedCaptures) == requestedPackageCount);
assert(sequenceReport.requestedPackageCount == requestedPackageCount);
assert(sequenceReport.completedPackageCount == requestedPackageCount);
assert(isfile(sequenceReport.reportPath));
assert(isempty(dir(fullfile(sequenceDirectory, '*.part'))));

queueFiles = dir(sequenceReport.queueFilePattern);
[~, queueOrder] = sort({queueFiles.name});
queueFiles = queueFiles(queueOrder);
assert(numel(queueFiles) == requestedPackageCount);

defaultConfig = wbsr.defaultConfig();
for packageIndex = 1:requestedPackageCount
    completedCapture = completedCaptures(packageIndex);
    assert(completedCapture.packageIndex == packageIndex);
    assert(strcmp(completedCapture.status, 'ready'));
    assert(isfile(completedCapture.capturePath));
    assert(isfile(completedCapture.captureReportPath));
    assert(contains(queueFiles(packageIndex).name, sprintf('package_%06d', packageIndex)));
    assert(completedCapture.sourceSampleStart == uint64(0));
    assert(completedCapture.sourceSampleEnd == expectedSampleCount);
    assert(completedCapture.payloadBytes == uint64(4) * expectedSampleCount);

    capture = wbsr.io.captureInfo(completedCapture.capturePath, defaultConfig.io);
    assert(capture.sampleCount == expectedSampleCount);
    assert(capture.sampleRateHz == captureConfig.receiver.sampleRateHz);
    assert(capture.analogBandwidthHz == captureConfig.receiver.analogBandwidthHz);
end

result.passed = true;
result.packageCount = requestedPackageCount;
result.sampleCountPerPackage = expectedSampleCount;
result.payloadBytesPerPackage = completedCaptures(1).payloadBytes;
result.elapsedSec = sequenceReport.elapsedSec;
end
