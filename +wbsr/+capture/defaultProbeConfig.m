function captureConfig = defaultProbeConfig()
%DEFAULTPROBECONFIG 返回CH9364有限采集诊断的默认配置。
%
% 默认采集时长沿用旧GUI的1,024,000个复数sample，只用于先验证设备
% 协议和流式落盘。调用方必须显式改成1秒或更长时长后再做压力测试。

projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));

% 设备通过独立千兆网卡直连。超时只约束建连和命令响应，不限制完整
% payload传输时长。
captureConfig.connection.deviceIpAddress = '192.178.1.10';
captureConfig.connection.devicePort = 5001;
captureConfig.connection.connectTimeoutSec = 5;
captureConfig.connection.commandTimeoutSec = 5;

% 以下参数只配置AD9364接收通道，不修改发射通道。中心频率以绝对RF Hz
% 表示；旧设备命令在发送边界转换为MHz文本。
captureConfig.receiver.applyConfig = true;
captureConfig.receiver.sampleRateHz = 61.44e6;
captureConfig.receiver.centerFrequencyHz = 431e6;
captureConfig.receiver.analogBandwidthHz = 56e6;
captureConfig.receiver.agcMode = 1;
captureConfig.receiver.gainDb = 45;

% durationSec决定本次请求的复数IQ sample数。读取Chunk只控制TCP读取和
% fwrite批量，不改变文件中的sample边界。
captureConfig.capture.durationSec = 1024000 / captureConfig.receiver.sampleRateHz;
captureConfig.capture.readChunkBytes = 4 * 1024 * 1024;
captureConfig.capture.pollIntervalSec = 0.001;
captureConfig.capture.noDataTimeoutSec = 15;

% 61.44 MS/s下2秒、491.52 MB payload已完成硬件实测；983.04 MB请求会使
% 当前设备采集服务离线。该上限限制请求payload，不限制文件队列总量。
captureConfig.capture.maximumVerifiedRequestPayloadBytes = 491520000;

% 完成前使用.part后缀，避免后续识别入口读取尚未写完的采集文件。
captureConfig.output.directory = fullfile(projectRoot, 'artifacts', 'capture_diagnostics');
captureConfig.output.filePrefix = 'ch9364_probe';
captureConfig.output.headerTemplatePath = fullfile(projectRoot, 'legacy', 'capture', 'version.mat');

captureConfig.runtime.printProgress = true;
end
