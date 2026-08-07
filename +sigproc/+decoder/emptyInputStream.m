function stream = emptyInputStream()
%EMPTYINPUTSTREAM 创建一条尚未形成后端输入的统一数据流。
%
% samples 只保存鉴频 PCM sample；bits 只保存空口 hard bit。两者保持
% 独立字段，避免把 bit 数量、sample 数量和对应物理速率混为一谈。

stream.ready = false;
stream.candidateRank = 0;
stream.standard = 'UNKNOWN';
stream.streamType = '';
stream.backendHint = '';

stream.sampleFormat = '';
stream.sampleRateHz = 0;
stream.channelCount = 0;
stream.samples = int16(zeros(0, 1));
stream.sampleCount = uint64(0);

stream.bitFormat = '';
stream.externalBitFormat = '';
stream.bitRateHz = 0;
stream.bits = false(0, 1);
stream.bitCount = uint64(0);

stream.durationSec = 0;
stream.centerRfFrequencyHz = NaN;
stream.frequencyOffsetCorrectionHz = NaN;
stream.polarityInverted = false;
stream.sourceSampleStart = uint64(0);
stream.sourceSampleEnd = uint64(0);
stream.directPcmCompatible = false;
stream.transportHint = '';
stream.reason = 'not_built';
end
