function symbolView = fsk4800SymbolView(iq, inputSampleRateHz, frequencyOffsetHz, lowpassCutoffHz, nominalOuterDeviationHz)
%FSK4800SYMBOLVIEW 将窄带IQ转换为单条4.8 ksymbol/s软符号流。
%
% iq是完整时间范围的complex IQ，frequencyOffsetHz相对该IQ的0 Hz。
% softFrequencyDeviationHz每行对应一个恢复符号，仍保留Hz物理单位，
% 供DMR、P25 Phase 1和NXDN96分别使用自己的电平映射。

frontend = wbsr.recognition.fskDiscriminator(iq, inputSampleRateHz, frequencyOffsetHz, lowpassCutoffHz, nominalOuterDeviationHz);
symbolRateHz = 4800;
discriminatorSamplesPerSymbol = frontend.sampleRateHz / symbolRateHz;
nominalFrequencyStepHz = nominalOuterDeviationHz / 3;

% 相位跳变和空时隙噪声可让鉴频瞬时值远超四个有效电平。限幅只保护
% 定时环，不修改保留给DSD的原始鉴频波形。
normalizedWaveformLimit = 4;
normalizedFrequencyWaveform = frontend.frequencyDeviationHz / nominalFrequencyStepHz;
timingInputLevels = max(-normalizedWaveformLimit, min(normalizedWaveformLimit, normalizedFrequencyWaveform));

% 4FSK鉴频波形等价于四电平PAM。官方Zero-Crossing定时器直接处理
% 连续输入；DMR空时隙只产生无同步的软符号，不需要预先划分burst。
symbolSynchronizer = comm.SymbolSynchronizer('Modulation', 'PAM/PSK/QAM', 'TimingErrorDetector', 'Zero-Crossing (decision-directed)', 'SamplesPerSymbol', discriminatorSamplesPerSymbol);
[nominalNormalizedSoftLevels, timingErrorByDiscriminatorSample] = symbolSynchronizer(timingInputLevels);
release(symbolSynchronizer);

% symbolTimeSec是恢复符号流的近似时间坐标。官方定时器不返回插值所用
% 的原始样点编号，因此精确样点位置留到同步命中后的局部验证阶段。
symbolCount = numel(nominalNormalizedSoftLevels);
symbolTimeSec = (0:symbolCount - 1).' / symbolRateHz;

symbolView.symbolRateHz = symbolRateHz;
symbolView.softFrequencyDeviationHz = real(nominalNormalizedSoftLevels) * nominalFrequencyStepHz;
symbolView.nominalNormalizedSoftLevels = real(nominalNormalizedSoftLevels);
symbolView.symbolTimeSec = symbolTimeSec;
symbolView.discriminatorSampleRateHz = frontend.sampleRateHz;
symbolView.frequencyDeviationHz = frontend.frequencyDeviationHz;
symbolView.timingErrorByDiscriminatorSample = timingErrorByDiscriminatorSample;
symbolView.discriminatorSamplesPerSymbol = discriminatorSamplesPerSymbol;
symbolView.nominalFrequencyStepHz = nominalFrequencyStepHz;
symbolView.nominalOuterDeviationHz = nominalOuterDeviationHz;
symbolView.normalizedWaveformLimit = normalizedWaveformLimit;
end
