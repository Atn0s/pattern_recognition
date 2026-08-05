function cfg = defaultConfig()
%DEFAULTCONFIG 返回当前 TMO 硬判决 Golden Reference 使用的参数。

% TETRA π/4-DQPSK 的固定空口速率；每个 symbol 按时间顺序产生两个 bit。
cfg.symbolRateHz = 18e3;
cfg.bitsPerSymbol = 2;

% 接收前端统一到 4 sample/symbol。72 kS/s 兼顾 RRC 和定时同步精度，
% 同时与主线现有 TETRA DMO 识别支路保持一致。
cfg.frontendSamplesPerSymbol = 4;
cfg.frontendSampleRateHz = cfg.symbolRateHz * cfg.frontendSamplesPerSymbol;

% 相对 channelizedSignal 直流位置的残余载频，单位 Hz。零表示由差分相位
% 公共偏移估计吸收小频偏；已知主线精细频偏时应在这里显式传入。
cfg.frequencyOffsetHz = 0;

% TETRA 空口成形 roll-off 为 0.35。10-symbol span 先作为离线可信基线，
% 后续流式实现必须保留并明确补偿对应滤波状态和群时延。
cfg.rrcRollOff = 0.35;
cfg.rrcSpanSymbols = 10;

% Gardner 非数据辅助定时不依赖未知业务 bit。以下环路参数采用 MATLAB
% 官方 QPSK 示例附近的稳定基线，后续用更多真实录音标定。
cfg.symbolTiming.dampingFactor = 1;
cfg.symbolTiming.normalizedLoopBandwidth = 0.01;
cfg.symbolTiming.detectorGain = 2.7;

% 该门限只统计训练序列附近的候选质量。当前 verified 状态仍要求至少
% 出现一个 38-bit TMO 下行同步训练序列的零误码匹配。
cfg.maximumTrainingBitErrors = 2;

% 单次识别最多尝试的 SB 候选数。真正的 TMO 在首个可靠 SB 即通过
% BSCH CRC；限制失败候选数可以避免 DMO 等共用训练序列占用过多时间。
cfg.maximumBschCandidateCount = 40;
end
