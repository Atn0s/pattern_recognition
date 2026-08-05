function stream = makeInputStream(channelizedSignal, identification, tetraTmoHardDecision)
%MAKEINPUTSTREAM 将确认结果转换为对应外部后端的统一内存数据流。
%
% 四种 4FSK 制式形成鉴频 PCM sample；TETRA TMO 形成 logical hard
% bit。tetraTmoHardDecision 是识别阶段的独立第二输出，不重复恢复 symbol。

if ~strcmp(identification.status, 'confirmed') || ~strcmp(identification.standard, 'TETRA_TMO')
    stream = wbsr.dsd.makeInputStream(channelizedSignal, identification);
    return;
end

stream = wbsr.decoder.emptyInputStream();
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
