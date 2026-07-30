function [capturePath, report] = probeFiniteCapture(captureConfig, client)
%PROBEFINITECAPTURE 从CH9364接收一次有限长度IQ并直接流式写盘。
%
% 本函数只验证接收协议、传输时长和文件完整性，不生成完整内存IQ，也不
% 绘图。返回的capturePath只在全部payload写完后才从.part改名为.dat。
% 可选client是调用方持有的已连接TCP会话，用于多包采集时复用同一连接。

totalTimer = tic;
requestedSampleCount = uint64(round(captureConfig.capture.durationSec * captureConfig.receiver.sampleRateHz));
requestedPayloadBytes = uint64(4) * requestedSampleCount;

if requestedPayloadBytes > uint64(captureConfig.capture.maximumVerifiedRequestPayloadBytes)
    error('wbsr:capture:probeFiniteCapture:RequestExceedsVerifiedPayload', ...
        'Requested payload is %u bytes; the current verified device limit is %u bytes.', ...
        requestedPayloadBytes, ...
        uint64(captureConfig.capture.maximumVerifiedRequestPayloadBytes));
end

if ~isfolder(captureConfig.output.directory)
    mkdir(captureConfig.output.directory);
end

captureStartTime = datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS');
fileStem = sprintf('%s_%s_%uSamples', captureConfig.output.filePrefix, char(captureStartTime), requestedSampleCount);
capturePath = fullfile(captureConfig.output.directory, [fileStem '.dat']);
partialCapturePath = [capturePath '.part'];

if nargin < 2
    client = tcpclient( ...
        captureConfig.connection.deviceIpAddress, ...
        captureConfig.connection.devicePort, ...
        'ConnectTimeout', captureConfig.connection.connectTimeoutSec, ...
        'Timeout', captureConfig.connection.commandTimeoutSec, ...
        'EnableTransferDelay', false);
end
flush(client);

if captureConfig.receiver.applyConfig
    configureReceiver(client, captureConfig);
end

headerBytes = wbsr.capture.makeCh9364Header( ...
    captureConfig.output.headerTemplatePath, ...
    requestedPayloadBytes, ...
    captureConfig.receiver.sampleRateHz, ...
    captureConfig.receiver.analogBandwidthHz, ...
    captureConfig.receiver.centerFrequencyHz);

fileId = fopen(partialCapturePath, 'wb', 'ieee-le');
closeFileWhenDone = onCleanup(@() closeFile(fileId));
fwrite(fileId, headerBytes, 'uint8');

captureCommandTimer = tic;
sendCommandAndCheckEcho( ...
    client, ...
    'rx_total_length', ...
    sprintf('%u', requestedSampleCount), ...
    captureConfig.connection.commandTimeoutSec, ...
    captureConfig.capture.pollIntervalSec);
captureCommandAcknowledgementElapsedSec = toc(captureCommandTimer);

[receivedPayloadBytes, firstPayloadElapsedSec, receiveElapsedSec, maximumNoDataGapSec] = receivePayload( ...
    client, ...
    fileId, ...
    requestedPayloadBytes, ...
    captureCommandTimer, ...
    captureConfig);

remainingDeviceBytes = client.NumBytesAvailable;
clear closeFileWhenDone;
movefile(partialCapturePath, capturePath);

report.capturePath = capturePath;
report.partialCapturePath = partialCapturePath;
report.deviceIpAddress = captureConfig.connection.deviceIpAddress;
report.devicePort = captureConfig.connection.devicePort;
report.sampleRateHz = captureConfig.receiver.sampleRateHz;
report.centerFrequencyHz = captureConfig.receiver.centerFrequencyHz;
report.analogBandwidthHz = captureConfig.receiver.analogBandwidthHz;
report.requestedSampleCount = requestedSampleCount;
report.sourceSampleStart = uint64(0);
report.sourceSampleEnd = requestedSampleCount;
report.requestedPayloadBytes = requestedPayloadBytes;
report.receivedPayloadBytes = receivedPayloadBytes;
report.captureCommandAcknowledgementElapsedSec = captureCommandAcknowledgementElapsedSec;
report.firstPayloadElapsedSec = firstPayloadElapsedSec;
report.receiveElapsedSec = receiveElapsedSec;
report.averagePayloadRateBytesPerSec = double(receivedPayloadBytes) / receiveElapsedSec;
report.maximumNoDataGapSec = maximumNoDataGapSec;
report.remainingDeviceBytes = remainingDeviceBytes;
report.fileBytes = uint64(dir(capturePath).bytes);
report.elapsedSec = toc(totalTimer);

reportPath = [capturePath '.report.mat'];
save(reportPath, 'report');

if captureConfig.runtime.printProgress
    fprintf('CH9364 capture complete: %u samples, %.3f MB payload, %.3f s receive, %.3f MB/s\n', ...
        requestedSampleCount, ...
        double(receivedPayloadBytes) / 1e6, ...
        receiveElapsedSec, ...
        report.averagePayloadRateBytesPerSec / 1e6);
    fprintf('Capture file: %s\n', capturePath);
end
end

function configureReceiver(client, captureConfig)
% 只设置本次文件头能够准确记录的接收参数，避免诊断修改发射通道。
sendCommandAndCheckEcho(client, 'rx_lo_freq', sprintf('%.12g', captureConfig.receiver.centerFrequencyHz / 1e6), captureConfig.connection.commandTimeoutSec, captureConfig.capture.pollIntervalSec);
sendCommandAndCheckEcho(client, 'rx_samp_freq', sprintf('%.0f', captureConfig.receiver.sampleRateHz), captureConfig.connection.commandTimeoutSec, captureConfig.capture.pollIntervalSec);
sendCommandAndCheckEcho(client, 'rx_rf_bandwidth', sprintf('%.0f', captureConfig.receiver.analogBandwidthHz), captureConfig.connection.commandTimeoutSec, captureConfig.capture.pollIntervalSec);
sendCommandAndCheckEcho(client, 'rx1_gc_mode', sprintf('%d', captureConfig.receiver.agcMode), captureConfig.connection.commandTimeoutSec, captureConfig.capture.pollIntervalSec);
sendCommandAndCheckEcho(client, 'rx1_rf_gain', sprintf('%.0f', captureConfig.receiver.gainDb), captureConfig.connection.commandTimeoutSec, captureConfig.capture.pollIntervalSec);
end

function sendCommandAndCheckEcho(client, parameterName, parameterValue, timeoutSec, pollIntervalSec)
commandText = [parameterName '=' parameterValue];
commandBytes = [uint8(commandText), uint8(13), uint8(10)];
write(client, commandBytes, 'uint8');

echoBytes = readExactBytes(client, numel(commandBytes), timeoutSec, pollIntervalSec);
if ~isequal(echoBytes, commandBytes)
    error('wbsr:capture:probeFiniteCapture:CommandEchoMismatch', 'CH9364 did not echo command "%s" exactly.', commandText);
end
end

function bytes = readExactBytes(client, byteCount, timeoutSec, pollIntervalSec)
bytes = zeros(1, byteCount, 'uint8');
writtenByteCount = 0;
waitTimer = tic;

while writtenByteCount < byteCount
    availableBytes = client.NumBytesAvailable;
    if availableBytes > 0
        readByteCount = min(availableBytes, byteCount - writtenByteCount);
        newBytes = read(client, readByteCount, 'uint8');
        outputIndices = writtenByteCount + (1:readByteCount);
        bytes(outputIndices) = newBytes;
        writtenByteCount = writtenByteCount + readByteCount;
        continue;
    end

    if toc(waitTimer) >= timeoutSec
        error('wbsr:capture:probeFiniteCapture:CommandTimeout', 'Timed out while waiting for a CH9364 command echo.');
    end
    pause(pollIntervalSec);
end
end

function [receivedPayloadBytes, firstPayloadElapsedSec, receiveElapsedSec, maximumNoDataGapSec] = receivePayload(client, fileId, requestedPayloadBytes, captureCommandTimer, captureConfig)
receivedPayloadBytes = uint64(0);
firstPayloadElapsedSec = NaN;
maximumNoDataGapSec = 0;
nextProgressPercent = 10;
receiveTimer = tic;
noDataTimer = tic;

while receivedPayloadBytes < requestedPayloadBytes
    availableBytes = client.NumBytesAvailable;
    if availableBytes > 0
        noDataGapSec = toc(noDataTimer);
        maximumNoDataGapSec = max(maximumNoDataGapSec, noDataGapSec);

        remainingPayloadBytes = requestedPayloadBytes - receivedPayloadBytes;
        readByteCount = min([ ...
            uint64(availableBytes), ...
            uint64(captureConfig.capture.readChunkBytes), ...
            remainingPayloadBytes]);
        payloadChunkBytes = read(client, double(readByteCount), 'uint8');
        writtenByteCount = fwrite(fileId, payloadChunkBytes, 'uint8');
        if writtenByteCount ~= double(readByteCount)
            error('wbsr:capture:probeFiniteCapture:ShortFileWrite', 'The capture file accepted fewer bytes than the device provided.');
        end

        if isnan(firstPayloadElapsedSec)
            firstPayloadElapsedSec = toc(captureCommandTimer);
        end

        receivedPayloadBytes = receivedPayloadBytes + readByteCount;
        noDataTimer = tic;

        if captureConfig.runtime.printProgress
            nextProgressPercent = printProgress(receivedPayloadBytes, requestedPayloadBytes, nextProgressPercent);
        end
        continue;
    end

    if toc(noDataTimer) >= captureConfig.capture.noDataTimeoutSec
        error('wbsr:capture:probeFiniteCapture:PayloadTimeout', ...
            'No CH9364 payload arrived for %.1f seconds after receiving %u of %u bytes. Partial file: %s', ...
            captureConfig.capture.noDataTimeoutSec, ...
            receivedPayloadBytes, ...
            requestedPayloadBytes, ...
            fopen(fileId));
    end
    pause(captureConfig.capture.pollIntervalSec);
end

receiveElapsedSec = toc(receiveTimer);
end

function nextProgressPercent = printProgress(receivedPayloadBytes, requestedPayloadBytes, nextProgressPercent)
receivedPercent = floor(100 * double(receivedPayloadBytes) / double(requestedPayloadBytes));
while receivedPercent >= nextProgressPercent
    fprintf('CH9364 receive: %3d%%\n', nextProgressPercent);
    nextProgressPercent = nextProgressPercent + 10;
end
end

function closeFile(fileId)
if any(fopen('all') == fileId)
    fclose(fileId);
end
end
