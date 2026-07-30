function result = runCaptureHeaderSmoke()
%RUNCAPTUREHEADERSMOKE 验证流式采集头与现有CH9364文件读取契约一致。

projectRoot = fileparts(fileparts(mfilename('fullpath')));
headerTemplatePath = fullfile(projectRoot, 'legacy', 'capture', 'version.mat');
sourcePath = [tempname, '.dat'];
deleteSourceWhenDone = onCleanup(@() delete(sourcePath));

sampleRateHz = 1e6;
centerFrequencyHz = 431e6;
analogBandwidthHz = 800e3;
iCodes = [-2048; -1024; -1; 0; 1; 1024; 2047];
qCodes = [2047; 1024; 1; 0; -1; -1024; -2048];

% 每个复数sample按I、Q交织保存于16-bit容器，只有低12 bit属于有效码值。
interleavedCodes = zeros(2 * numel(iCodes), 1);
interleavedCodes(1:2:end) = iCodes;
interleavedCodes(2:2:end) = qCodes;
rawWords = uint16(mod(interleavedCodes, 4096));
payloadBytes = uint64(2 * numel(rawWords));

headerBytes = wbsr.capture.makeCh9364Header( ...
    headerTemplatePath, ...
    payloadBytes, ...
    sampleRateHz, ...
    analogBandwidthHz, ...
    centerFrequencyHz);

fileId = fopen(sourcePath, 'wb', 'ieee-le');
closeFileWhenDone = onCleanup(@() fclose(fileId));
fwrite(fileId, headerBytes, 'uint8');
fwrite(fileId, rawWords, 'uint16');
clear closeFileWhenDone;

cfg = wbsr.defaultConfig();
capture = wbsr.io.captureInfo(sourcePath, cfg.io);
source = wbsr.io.fileSourceInit(capture, cfg.io);
closeSourceWhenDone = onCleanup(@() wbsr.io.fileSourceClose(source));
[~, iqChunk, sourceEnded] = wbsr.io.fileSourceRead(source);

expectedIq = complex(single(iCodes / 2048), single(qCodes / 2048));
assert(capture.sampleRateHz == sampleRateHz);
assert(capture.centerFrequencyHz == centerFrequencyHz);
assert(capture.analogBandwidthHz == analogBandwidthHz);
assert(capture.sampleCount == uint64(numel(expectedIq)));
assert(sourceEnded);
assert(isequal(iqChunk.iq, expectedIq));
assertOversizedRequestRejected();

result.passed = true;
result.sampleCount = capture.sampleCount;
result.fileBytes = capture.fileBytes;
end

function assertOversizedRequestRejected()
% 已知会拖死设备的请求必须在建立TCP连接前由主机拒绝。
captureConfig = wbsr.capture.defaultProbeConfig();
captureConfig.capture.durationSec = 4;

wasRejected = false;
try
    wbsr.capture.probeFiniteCapture(captureConfig);
catch exception
    wasRejected = strcmp(exception.identifier, 'wbsr:capture:probeFiniteCapture:RequestExceedsVerifiedPayload');
end
assert(wasRejected);
end
