function result = emptyResult()
%EMPTYRESULT 创建一条尚未交给外部语音后端的统一结果记录。
%
% decodedWavPaths 和 rawAudioPaths 都是列 cell array；前者保存可交付的
% 8 kHz WAV，后者保存 tetra-kit 产生、可从 WAV 反向验证的原始 PCM。

result.candidateRank = 0;
result.standard = 'UNKNOWN';
result.centerRfFrequencyHz = NaN;
result.polarityInverted = false;
result.backend = '';
result.status = 'skipped';
result.started = false;
result.recorderStarted = false;
result.exitCode = NaN;
result.recorderExitCode = NaN;

result.decodedAudioReady = false;
result.decodedAudioNonzero = false;
result.decodedAudioFileCount = 0;
result.decodedSampleRateHz = 0;
result.decodedSampleCount = uint64(0);
result.decodedWavPath = '';
result.decodedWavPaths = cell(0, 1);
result.rawAudioPaths = cell(0, 1);

result.inputWavPath = '';
result.inputBitPath = '';
result.logPath = '';
result.decoderLogPath = '';
result.recorderLogPath = '';
result.protocolLogPath = '';
result.command = '';
result.recorderCommand = '';
result.udpPort = 0;

result.protocolMessageCount = 0;
result.tchSpeechMessageCount = 0;
result.unencryptedTchSpeechMessageCount = 0;
result.reason = 'stream_not_processed';
end
