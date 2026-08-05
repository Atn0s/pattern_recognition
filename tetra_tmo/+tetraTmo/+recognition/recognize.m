function tetraResult = recognize(channelizedSignal, receiverConfig)
%RECOGNIZE 从主线兼容 channelizedSignal 快速确认一个 TETRA TMO 信号。
%
% 本入口依次完成硬判决和单个 SB/BSCH CRC 验证。首个有效 CRC 即返回，
% 不等待同步突发重复，也不解析普通突发、业务信道或语音。

hardDecision = tetraTmo.phy.recoverHardBits(channelizedSignal, receiverConfig);
tetraResult = tetraTmo.recognition.recognizeHardBits(hardDecision, receiverConfig);
end
