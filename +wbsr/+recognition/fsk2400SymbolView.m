function symbolView = fsk2400SymbolView(iq, inputSampleRateHz, frequencyOffsetHz, lowpassCutoffHz, nominalOuterDeviationHz)
%FSK2400SYMBOLVIEW 将窄带IQ转换为2.4 ksymbol/s四电平软符号。
%
% iq是完整时间范围的complex IQ，frequencyOffsetHz相对该IQ的0 Hz。
% softFrequencyDeviationHz每行对应一个恢复符号，单位仍为Hz。

frontend = wbsr.recognition.fskDiscriminator(iq, inputSampleRateHz, frequencyOffsetHz, lowpassCutoffHz, nominalOuterDeviationHz);
symbolRateHz = 2400;
discriminatorSamplesPerSymbol = frontend.sampleRateHz / symbolRateHz;
nominalFrequencyStepHz = nominalOuterDeviationHz / 3;

% 鉴频瞬态可能远超四个有效电平。限幅只保护定时环，不修改后续
% DSD适配器重新生成的鉴频波形。
normalizedWaveformLimit = 4;
normalizedFrequencyWaveform = frontend.frequencyDeviationHz / nominalFrequencyStepHz;
timingInputLevels = max(-normalizedWaveformLimit, min(normalizedWaveformLimit, normalizedFrequencyWaveform));

symbolSynchronizer = comm.SymbolSynchronizer('Modulation', 'PAM/PSK/QAM', 'TimingErrorDetector', 'Zero-Crossing (decision-directed)', 'SamplesPerSymbol', discriminatorSamplesPerSymbol);
[normalizedSoftLevels, timingErrorByDiscriminatorSample] = symbolSynchronizer(timingInputLevels);
release(symbolSynchronizer);

symbolCount = numel(normalizedSoftLevels);
symbolView.symbolRateHz = symbolRateHz;
symbolView.softFrequencyDeviationHz = real(normalizedSoftLevels) * nominalFrequencyStepHz;
symbolView.symbolTimeSec = (0:symbolCount - 1).' / symbolRateHz;
symbolView.discriminatorSampleRateHz = frontend.sampleRateHz;
symbolView.frequencyDeviationHz = frontend.frequencyDeviationHz;
symbolView.timingErrorByDiscriminatorSample = timingErrorByDiscriminatorSample;
symbolView.discriminatorSamplesPerSymbol = discriminatorSamplesPerSymbol;
symbolView.nominalFrequencyStepHz = nominalFrequencyStepHz;
symbolView.nominalOuterDeviationHz = nominalOuterDeviationHz;
end
