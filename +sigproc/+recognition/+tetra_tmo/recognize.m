function [tetraResult, hardDecision] = recognize(channelizedSignal, frequencyOffsetHz, receiverConfig)
%RECOGNIZE 从主线 channelizedSignal 快速确认 TETRA TMO。
%
% hardDecision 独立于轻量 identification 返回，使后续 tetra-kit 输入
% 可以复用同一次符号同步结果，而不把完整 bit 流写入协议元数据。

hardDecision = sigproc.recognition.tetra_tmo.recoverHardBits(channelizedSignal, frequencyOffsetHz, receiverConfig);
tetraResult = sigproc.recognition.tetra_tmo.recognizeHardBits(hardDecision, receiverConfig);
end
