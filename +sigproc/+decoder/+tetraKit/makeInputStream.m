function stream = makeInputStream(channelizedSignal, identification, tetraTmoHardDecision)
%MAKEINPUTSTREAM 将已确认TETRA TMO候选转换为tetra-kit hard-bit流。
%
% tetraTmoHardDecision 是识别阶段的独立第二输出。本适配器只包装已经
% 恢复并验证的bit，不重复执行symbol同步或协议识别。

stream = sigproc.decoder.emptyInputStream();
stream.candidateRank = channelizedSignal.candidateRank;
stream.standard = identification.standard;
stream.centerRfFrequencyHz = identification.estimatedCarrierRfFrequencyHz;
stream.frequencyOffsetCorrectionHz = tetraTmoHardDecision.frequencyOffsetHz;
stream.sourceSampleStart = channelizedSignal.sourceSampleStart;
stream.sourceSampleEnd = channelizedSignal.sourceSampleEnd;

stream.ready = true;
stream.streamType = 'hard_decision_bits';
stream.backendHint = 'tetra-kit';
stream.bitFormat = tetraTmoHardDecision.internalFormat;
stream.externalBitFormat = tetraTmoHardDecision.externalFormat;
stream.bitRateHz = tetraTmoHardDecision.bitRateHz;
stream.bits = tetraTmoHardDecision.bits;
stream.bitCount = tetraTmoHardDecision.bitCount;
stream.durationSec = double(stream.bitCount) / stream.bitRateHz;
stream.transportHint = 'write one numeric uint8 value 0 or 1 per bit and invoke tetra-kit decoder without -P';
stream.reason = '';
end
