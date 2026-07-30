function result = runSequentialCaptureSmoke()
%RUNSEQUENTIALCAPTURESMOKE 用本机模拟设备验证多包FIFO采集契约。
%
% 模拟服务只实现命令原样回显和rx_total_length payload发送。测试不依赖
% 外部采集设备，重点确认包序号、完整文件发布和CH9364文件头。

testRootDirectory = [tempname, '_capture_sequence'];
mkdir(testRootDirectory);
removeTestDirectoryWhenDone = onCleanup(@() rmdir(testRootDirectory, 's'));
sequenceDirectory = fullfile(testRootDirectory, 'sequence');

portReservation = javaObject('java.net.ServerSocket', 0);
mockServerPort = double(portReservation.getLocalPort());
portReservation.close();
mockServer = tcpserver('127.0.0.1', mockServerPort, 'Timeout', 5);
configureTerminator(mockServer, 'CR/LF');
mockState.requestCount = 0;
mockState.configurationCommandCount = 0;
mockState.requestedSampleCounts = uint64(zeros(0, 1));
mockServer.UserData = mockState;
configureCallback(mockServer, 'terminator', @handleMockCommand);
pause(0.1);

captureConfig = wbsr.capture.defaultProbeConfig();
captureConfig.connection.deviceIpAddress = '127.0.0.1';
captureConfig.connection.devicePort = mockServerPort;
captureConfig.connection.connectTimeoutSec = 2;
captureConfig.connection.commandTimeoutSec = 2;
captureConfig.receiver.sampleRateHz = 1e6;
captureConfig.receiver.analogBandwidthHz = 800e3;
captureConfig.capture.durationSec = 1024 / captureConfig.receiver.sampleRateHz;
captureConfig.capture.noDataTimeoutSec = 2;
captureConfig.output.filePrefix = 'mock_capture';
captureConfig.runtime.printProgress = false;
requestedPackageCount = 3;

[completedCaptures, sequenceReport] = wbsr.capture.runSequentialCapture( ...
    captureConfig, requestedPackageCount, sequenceDirectory);

expectedSampleCount = uint64(1024);
expectedPayloadBytes = uint64(4) * expectedSampleCount;
assert(numel(completedCaptures) == requestedPackageCount);
assert(sequenceReport.completedPackageCount == requestedPackageCount);
assert(isfile(sequenceReport.reportPath));
assert(isempty(dir(fullfile(sequenceDirectory, '*.part'))));
assert(mockServer.UserData.requestCount == requestedPackageCount);
assert(mockServer.UserData.configurationCommandCount == 5);
assert(all(mockServer.UserData.requestedSampleCounts == expectedSampleCount));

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
    assert(completedCapture.payloadBytes == expectedPayloadBytes);

    capture = wbsr.io.captureInfo(completedCapture.capturePath, defaultConfig.io);
    assert(capture.sampleCount == expectedSampleCount);
    assert(capture.fileBytes == expectedPayloadBytes + uint64(112));
    assert(capture.sampleRateHz == captureConfig.receiver.sampleRateHz);
    assert(capture.analogBandwidthHz == captureConfig.receiver.analogBandwidthHz);
end

assertInvalidPackageCountRejected(captureConfig);
configureCallback(mockServer, 'off');
clear mockServer;

result.passed = true;
result.packageCount = requestedPackageCount;
result.sampleCountPerPackage = expectedSampleCount;
result.payloadBytesPerPackage = expectedPayloadBytes;
end

function handleMockCommand(server, ~)
commandText = char(readline(server));
echoBytes = [uint8(commandText), uint8(13), uint8(10)];
write(server, echoBytes, 'uint8');

if ~startsWith(commandText, 'rx_total_length=')
    mockState = server.UserData;
    mockState.configurationCommandCount = mockState.configurationCommandCount + 1;
    server.UserData = mockState;
    return;
end

requestedSampleCount = uint64(str2double(extractAfter(commandText, 'rx_total_length=')));
mockState = server.UserData;
mockState.requestCount = mockState.requestCount + 1;
mockState.requestedSampleCounts(end + 1, 1) = requestedSampleCount;
server.UserData = mockState;

% 每包使用不同起始字节，保证模拟服务确实为每个请求单独生成payload。
payloadByteCount = double(uint64(4) * requestedSampleCount);
payloadBytes = uint8(mod((0:payloadByteCount - 1) + mockState.requestCount, 256));
write(server, payloadBytes, 'uint8');
end

function assertInvalidPackageCountRejected(captureConfig)
wasRejected = false;
try
    wbsr.capture.runSequentialCapture(captureConfig, 0);
catch exception
    wasRejected = strcmp(exception.identifier, 'wbsr:capture:runSequentialCapture:InvalidPackageCount');
end
assert(wasRejected);
end
