function result = emptyDecoderResult()
%EMPTYDECODERRESULT 创建一条尚未交给外部 DSD 后端的结果记录。

result.candidateRank = 0;
result.standard = 'UNKNOWN';
result.centerRfFrequencyHz = NaN;
result.polarityInverted = false;
result.backend = '';
result.status = 'skipped';
result.started = false;
result.exitCode = NaN;
result.decodedAudioReady = false;
result.decodedAudioNonzero = false;
result.decodedSampleRateHz = 0;
result.decodedSampleCount = uint64(0);
result.inputWavPath = '';
result.decodedWavPath = '';
result.logPath = '';
result.command = '';
result.reason = 'stream_not_processed';
end
