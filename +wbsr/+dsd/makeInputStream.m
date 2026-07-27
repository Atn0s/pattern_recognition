function stream = makeInputStream(channelizedSignal, identification)
%MAKEINPUTSTREAM 将已确认候选转换为后续 DSD 适配器的内存数据契约。
%
% 4FSK 制式输出 48 kHz 单声道 int16 鉴频音频，可直接写 WAV、FIFO
% 或 stdin。TETRA 输出 72 kS/s complex single IQ，仍需对应解码器的
% IQ 传输适配器；本函数不启动外部进程。

stream = emptyStream();
stream.candidateRank = channelizedSignal.candidateRank;
stream.standard = identification.standard;
stream.centerRfFrequencyHz = identification.estimatedCarrierRfFrequencyHz;
stream.frequencyOffsetCorrectionHz = identification.residualFrequencyOffsetHz;
stream.sourceSampleStart = channelizedSignal.sourceSampleStart;
stream.sourceSampleEnd = channelizedSignal.sourceSampleEnd;

if ~strcmp(identification.status, 'confirmed')
    stream.reason = 'protocol_not_confirmed';
    return;
end

definitions = wbsr.recognition.protocolDefinitions();
definitionIndex = find(strcmp({definitions.standard}, identification.standard), 1);
definition = definitions(definitionIndex);

if any(strcmp(identification.standard, {'DMR', 'P25_PHASE1', 'dPMR', 'NXDN96'}))
    frontend = wbsr.recognition.fskDiscriminator(channelizedSignal.iq, channelizedSignal.sampleRateHz, identification.residualFrequencyOffsetHz, ...
        definition.frontendCutoffHz, definition.nominalDeviationHz);

    % 标称最外层频偏映射到 PCM 满量程的 80%，给瞬态和频偏估计误差
    % 留出余量。最终饱和只发生在模块边界，内部仍保留 Hz 物理量。
    normalizedAudio = 0.80 * frontend.frequencyDeviationHz / definition.nominalDeviationHz;
    normalizedAudio = max(-0.98, min(0.98, normalizedAudio));
    stream.samples = int16(round(32767 * normalizedAudio));
    stream.sampleRateHz = frontend.sampleRateHz;
    stream.sampleFormat = 'signed_int16_native';
    stream.streamType = 'fm_discriminator_audio';
    stream.channelCount = 1;
    stream.directPcmCompatible = true;
    stream.transportHint = 'write as 48 kHz mono signed 16-bit PCM to WAV, FIFO, or stdin';
else
    [resampleUp, resampleDown] = rationalRate(definition.decoderSampleRateHz, channelizedSignal.sampleRateHz);
    if resampleUp == resampleDown
        resampledIq = double(channelizedSignal.iq(:));
    else
        resampledIq = resample(double(channelizedSignal.iq(:)), resampleUp, resampleDown);
    end
    sampleIndex = (0:numel(resampledIq) - 1).';
    correctedIq = resampledIq .* exp(-1j * 2 * pi * identification.residualFrequencyOffsetHz * sampleIndex / definition.decoderSampleRateHz);
    stream.samples = complex(single(correctedIq));
    stream.sampleRateHz = definition.decoderSampleRateHz;
    stream.sampleFormat = 'complex_float32';
    stream.streamType = 'complex_baseband_iq';
    stream.channelCount = 1;
    stream.directPcmCompatible = false;
    stream.transportHint = 'requires an IQ-capable TETRA decoder adapter; do not write as discriminator PCM';
end

stream.ready = true;
stream.sampleCount = uint64(numel(stream.samples));
stream.durationSec = double(stream.sampleCount) / stream.sampleRateHz;
stream.reason = '';
end

function stream = emptyStream()
stream.ready = false;
stream.candidateRank = 0;
stream.standard = 'UNKNOWN';
stream.streamType = '';
stream.sampleFormat = '';
stream.sampleRateHz = 0;
stream.channelCount = 0;
stream.samples = int16(zeros(0, 1));
stream.sampleCount = uint64(0);
stream.durationSec = 0;
stream.centerRfFrequencyHz = NaN;
stream.frequencyOffsetCorrectionHz = NaN;
stream.sourceSampleStart = uint64(0);
stream.sourceSampleEnd = uint64(0);
stream.directPcmCompatible = false;
stream.transportHint = '';
stream.reason = 'not_built';
end

function [up, down] = rationalRate(outputSampleRateHz, inputSampleRateHz)
up = round(outputSampleRateHz);
down = round(inputSampleRateHz);
commonFactor = gcd(up, down);
up = up / commonFactor;
down = down / commonFactor;
end
