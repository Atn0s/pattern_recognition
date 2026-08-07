function state = directDdcInit(capture, candidate, ddcConfig)
%DIRECTDDCINIT 建立一个候选频带的连续数字下变频和降采样状态。
%
% candidate.centerFrequencyOffsetHz 相对 Capture 中心频率，单位 Hz。
% Direct DDC 将该频偏搬移到 0 Hz，并输出保持相位连续的窄带复数 IQ。

% 整数 decimationFactor 取不超过目标输出率的最大降采样倍数。实际
% 输出率通常接近但不强制等于 targetOutputSampleRateHz。
decimationFactor = max(1, floor(capture.sampleRateHz / ddcConfig.targetOutputSampleRateHz));
outputSampleRateHz = capture.sampleRateHz / decimationFactor;

% System object 锁定后要求每次输入长度一致。每个固定处理块产生 1024
% 个窄带样点，既避免逐样点调用，也与任意 I/O Chunk 大小解耦。
processingBlockOutputSampleCount = 1024;
processingBlockInputSampleCount = decimationFactor * processingBlockOutputSampleCount;

% 官方 DigitalDownConverter 使用连续 NCO、CIC、补偿 FIR 和末级 FIR。
% 0.1 dB 通带纹波与 80 dB 阻带衰减先作为可信提取基准，后续根据
% DSD 解码和邻道测试再决定是否放宽。
passbandRippleDb = 0.1;
stopbandAttenuationDb = 80;
converter = dsp.DigitalDownConverter('SampleRate', capture.sampleRateHz, 'CenterFrequency', candidate.centerFrequencyOffsetHz, 'DecimationFactor', decimationFactor, 'Bandwidth', ddcConfig.channelBandwidthHz, 'PassbandRipple', passbandRippleDb, 'StopbandAttenuation', stopbandAttenuationDb);

% ddcInputBufferIq 只保留不足一个降采样倍数的 complex single 输入。
% outputSampleCount 是从本次提取开始计算的零基窄带输出位置。
state.converter = converter;
state.inputSampleRateHz = capture.sampleRateHz;
state.outputSampleRateHz = outputSampleRateHz;
state.centerRfFrequencyHz = candidate.centerRfFrequencyHz;
state.centerFrequencyOffsetHz = candidate.centerFrequencyOffsetHz;
state.channelBandwidthHz = ddcConfig.channelBandwidthHz;
state.decimationFactor = decimationFactor;
state.processingBlockInputSampleCount = processingBlockInputSampleCount;
state.processingBlockOutputSampleCount = processingBlockOutputSampleCount;
state.passbandRippleDb = passbandRippleDb;
state.stopbandAttenuationDb = stopbandAttenuationDb;
state.ddcInputBufferIq = complex(single(zeros(0, 1)));
state.ddcInputBufferSourceSampleStart = uint64(0);
state.expectedChunkStart = uint64(0);
state.processedSourceSampleCount = uint64(0);
state.outputSampleCount = uint64(0);
end
