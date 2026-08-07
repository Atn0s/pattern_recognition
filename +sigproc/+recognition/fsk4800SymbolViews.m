function symbolViews = fsk4800SymbolViews(iq, inputSampleRateHz, frequencyOffsetHz, lowpassCutoffHz)
%FSK4800SYMBOLVIEWS 将窄带IQ转换为完整的4.8 ksymbol/s整数相位组。
%
% iq是完整时间范围的complex IQ，frequencyOffsetHz相对该IQ的0 Hz。
% inputSampleRateHz和lowpassCutoffHz分别是输入复数sample率和前端低通截止频率。
% 每个symbolView覆盖一个0-based鉴频sample相位；softFrequencyDeviationHz
% 每行对应一个恢复符号，并保留Hz物理单位。

frontend = sigproc.recognition.fskDiscriminator(iq, inputSampleRateHz, frequencyOffsetHz, lowpassCutoffHz);
symbolRateHz = 4800;
discriminatorSamplesPerSymbol = frontend.sampleRateHz / symbolRateHz;
timingPhaseCount = round(discriminatorSamplesPerSymbol);
symbolViews = repmat(emptySymbolView(), timingPhaseCount, 1);

% 0.5秒TDMA实录中的长空时隙会让自由运行定时环在噪声上插入或丢弃
% symbol。穷举一个symbol内全部整数sample相位，使每个突发独立依靠
% 协议同步选择相位，并保持后续C++实现所需的确定性sample坐标。
for timingPhaseIndex = 1:timingPhaseCount
    timingPhaseDiscriminatorSamples = timingPhaseIndex - 1;
    firstDiscriminatorSampleIndex = timingPhaseDiscriminatorSamples + 1;
    softFrequencyDeviationHz = frontend.frequencyDeviationHz( ...
        firstDiscriminatorSampleIndex:discriminatorSamplesPerSymbol:end);

    symbolView = emptySymbolView();
    symbolView.symbolRateHz = symbolRateHz;
    symbolView.softFrequencyDeviationHz = softFrequencyDeviationHz;
    symbolView.timingPhaseDiscriminatorSamples = timingPhaseDiscriminatorSamples;
    symbolView.timingPhaseSec = timingPhaseDiscriminatorSamples / frontend.sampleRateHz;
    symbolView.discriminatorSampleRateHz = frontend.sampleRateHz;
    symbolView.discriminatorSamplesPerSymbol = discriminatorSamplesPerSymbol;
    symbolViews(timingPhaseIndex) = symbolView;
end
end

function symbolView = emptySymbolView()
symbolView.symbolRateHz = NaN;
symbolView.softFrequencyDeviationHz = zeros(0, 1);
symbolView.timingPhaseDiscriminatorSamples = NaN;
symbolView.timingPhaseSec = NaN;
symbolView.discriminatorSampleRateHz = NaN;
symbolView.discriminatorSamplesPerSymbol = NaN;
end
