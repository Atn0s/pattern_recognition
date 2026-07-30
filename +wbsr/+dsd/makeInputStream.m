function stream = makeInputStream(channelizedSignal, identification)
%MAKEINPUTSTREAM 将已确认候选转换为后续 DSD 适配器的内存数据契约。
%
% 四种4FSK制式输出48 kHz单声道int16鉴频音频，可直接写WAV、FIFO
% 或stdin。TETRA DMO在当前项目中只确认制式，不生成DSD输入。

stream = emptyStream();
stream.candidateRank = channelizedSignal.candidateRank;
stream.standard = identification.standard;
stream.centerRfFrequencyHz = identification.estimatedCarrierRfFrequencyHz;
stream.frequencyOffsetCorrectionHz = identification.residualFrequencyOffsetHz;
stream.sourceSampleStart = channelizedSignal.sourceSampleStart;
stream.sourceSampleEnd = channelizedSignal.sourceSampleEnd;

if ~strcmp(identification.status, 'confirmed')
    stream.reason = identification.reason;
    return;
end

if strcmp(identification.standard, 'TETRA_DMO')
    stream.reason = 'tetra_dmo_has_no_dsd_decoder';
    stream.transportHint = 'classification stops after TETRA DMO protocol validation';
    return;
end
if ~any(strcmp(identification.standard, {'DMR', 'P25_PHASE1', 'dPMR', 'NXDN96'}))
    stream.reason = 'standard_is_not_supported_by_dsd_input_adapter';
    return;
end

% polarityInverted只描述鉴频频率轴相对协议dibit映射的方向。PCM保留接收
% 到的方向，由FME的制式专用选项校正，避免在MATLAB和后端各翻转一次。
if strcmp(identification.standard, 'dPMR')
    stream.polarityInverted = identification.protocolParameters.polarityInverted;
end

frontend = wbsr.recognition.fskDiscriminator(channelizedSignal.iq, channelizedSignal.sampleRateHz, ...
    identification.residualFrequencyOffsetHz, identification.decoderLowpassCutoffHz);

% 标称最外层频偏映射到PCM满量程的80%，给瞬态和频偏估计误差
% 留出余量。最终饱和只发生在模块边界，内部仍保留Hz物理量。
normalizedAudio = 0.80 * frontend.frequencyDeviationHz / identification.nominalDeviationHz;
normalizedAudio = max(-0.98, min(0.98, normalizedAudio));
stream.samples = int16(round(32767 * normalizedAudio));
stream.sampleRateHz = frontend.sampleRateHz;
stream.sampleFormat = 'signed_int16_native';
stream.streamType = 'fm_discriminator_audio';
stream.channelCount = 1;
stream.directPcmCompatible = true;
stream.transportHint = 'write as 48 kHz mono signed 16-bit PCM to WAV, FIFO, or stdin';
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
stream.polarityInverted = false;
stream.sourceSampleStart = uint64(0);
stream.sourceSampleEnd = uint64(0);
stream.directPcmCompatible = false;
stream.transportHint = '';
stream.reason = 'not_built';
end
