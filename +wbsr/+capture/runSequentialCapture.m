function [completedCaptures, sequenceReport] = runSequentialCapture(captureConfig, requestedPackageCount, sequenceDirectory)
%RUNSEQUENTIALCAPTURE 串行采集多个CH9364包并按FIFO顺序发布完整文件。
%
% captureConfig描述每个包的采样率、RF参数、持续时间和单包输出设置。
% requestedPackageCount是本批次需要尝试采集的包数。sequenceDirectory是
% 本批次的独立目录；省略时在captureConfig.output.directory下自动创建。
%
% 每个包完全接收后才从.part改名为.dat。包序号写入文件名前缀，因此
% 后续消费者只需忽略.part并按.dat文件名排序，即可得到持久化FIFO队列。

if ~isnumeric(requestedPackageCount) || ~isscalar(requestedPackageCount) || ...
        ~isfinite(requestedPackageCount) || requestedPackageCount < 1 || requestedPackageCount ~= floor(requestedPackageCount)
    error('wbsr:capture:runSequentialCapture:InvalidPackageCount', ...
        'requestedPackageCount must be a positive integer.');
end

sequenceTimer = tic;
sequenceStartedAt = datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS');
if nargin < 3
    sequenceName = ['sequence_' char(sequenceStartedAt)];
    sequenceDirectory = fullfile(captureConfig.output.directory, sequenceName);
end
if isfolder(sequenceDirectory)
    error('wbsr:capture:runSequentialCapture:SequenceDirectoryExists', ...
        'The sequence directory already exists: %s', sequenceDirectory);
end
mkdir(sequenceDirectory);

completedCaptures = repmat(emptyCompletedCapture(), requestedPackageCount, 1);
packageReportCells = cell(requestedPackageCount, 1);
client = tcpclient( ...
    captureConfig.connection.deviceIpAddress, ...
    captureConfig.connection.devicePort, ...
    'ConnectTimeout', captureConfig.connection.connectTimeoutSec, ...
    'Timeout', captureConfig.connection.commandTimeoutSec, ...
    'EnableTransferDelay', false);
flush(client);

for packageIndex = 1:requestedPackageCount
    packageConfig = captureConfig;
    packageConfig.output.directory = sequenceDirectory;
    packageConfig.output.filePrefix = sprintf('%s_package_%06d', captureConfig.output.filePrefix, packageIndex);
    packageConfig.receiver.applyConfig = captureConfig.receiver.applyConfig && packageIndex == 1;

    if captureConfig.runtime.printProgress
        fprintf('CH9364 sequence: starting package %d of %d\n', packageIndex, requestedPackageCount);
    end

    [capturePath, packageReport] = wbsr.capture.probeFiniteCapture(packageConfig, client);
    completedCapture = makeCompletedCapture(packageIndex, capturePath, packageReport);
    completedCaptures(packageIndex) = completedCapture;
    packageReportCells{packageIndex} = packageReport;

    if captureConfig.runtime.printProgress
        fprintf('CH9364 sequence: package %d ready for FIFO consumption\n', packageIndex);
    end
end
clear client;

sequenceReport.sequenceDirectory = sequenceDirectory;
sequenceReport.queueFilePattern = fullfile(sequenceDirectory, [captureConfig.output.filePrefix '_package_*.dat']);
sequenceReport.sequenceStartedAt = char(sequenceStartedAt);
sequenceReport.requestedPackageCount = requestedPackageCount;
sequenceReport.completedPackageCount = numel(completedCaptures);
sequenceReport.completedCaptures = completedCaptures;
sequenceReport.packageReports = vertcat(packageReportCells{:});
sequenceReport.elapsedSec = toc(sequenceTimer);
sequenceReport.reportPath = fullfile(sequenceDirectory, 'sequence_report.mat');
save(sequenceReport.reportPath, 'sequenceReport');
end

function completedCapture = makeCompletedCapture(packageIndex, capturePath, packageReport)
% 每个描述只保存文件和RF元数据，避免在进程队列中复制整段IQ。
completedCapture = emptyCompletedCapture();
completedCapture.packageIndex = packageIndex;
completedCapture.capturePath = capturePath;
completedCapture.captureReportPath = [capturePath '.report.mat'];
completedCapture.sampleRateHz = packageReport.sampleRateHz;
completedCapture.centerFrequencyHz = packageReport.centerFrequencyHz;
completedCapture.analogBandwidthHz = packageReport.analogBandwidthHz;
completedCapture.sourceSampleStart = uint64(0);
completedCapture.sourceSampleEnd = packageReport.requestedSampleCount;
completedCapture.payloadBytes = packageReport.receivedPayloadBytes;
completedCapture.readyAt = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS'));
completedCapture.status = 'ready';
end

function completedCapture = emptyCompletedCapture()
completedCapture.packageIndex = 0;
completedCapture.capturePath = '';
completedCapture.captureReportPath = '';
completedCapture.sampleRateHz = 0;
completedCapture.centerFrequencyHz = 0;
completedCapture.analogBandwidthHz = 0;
completedCapture.sourceSampleStart = uint64(0);
completedCapture.sourceSampleEnd = uint64(0);
completedCapture.payloadBytes = uint64(0);
completedCapture.readyAt = '';
completedCapture.status = 'pending';
end
