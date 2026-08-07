function channelizedSignal = readStereoIqWav(inputPath, centerRfFrequencyHz, channelBandwidthHz)
%READSTEREOIQWAV 将双通道 WAV 读成主线兼容的 channelizedSignal。
%
% WAV 第一通道解释为 I，第二通道解释为 Q。centerRfFrequencyHz 是
% 文件直流位置对应的绝对 RF 频率；channelBandwidthHz 是当前选中信道
% 的 DDC 双边通带宽度，两者单位均为 Hz。

[interleavedChannels, sampleRateHz] = audioread(inputPath, 'native');
if size(interleavedChannels, 2) ~= 2
    error('tetraTmo:io:readStereoIqWav:ChannelCount', 'A stereo WAV with separate I and Q channels is required.');
end

normalizedChannels = normalizePcm(interleavedChannels);
iq = complex(normalizedChannels(:, 1), normalizedChannels(:, 2));
sampleCount = uint64(size(normalizedChannels, 1));

% 字段名和单位与 sigproc DDC 输出保持一致，使该实验接收机可以直接
% 替换 WAV 边界为主线 channelizedSignal 而不改动硬判决接口。
channelizedSignal.candidateRank = 1;
channelizedSignal.candidatePowerAboveFloorDb = NaN;
channelizedSignal.candidatePeakPowerDb = NaN;
channelizedSignal.iq = complex(single(iq(:)));
channelizedSignal.sampleRateHz = double(sampleRateHz);
channelizedSignal.centerRfFrequencyHz = centerRfFrequencyHz;
channelizedSignal.channelBandwidthHz = channelBandwidthHz;
channelizedSignal.estimatedBandwidthHz = NaN;
channelizedSignal.sourceSampleStart = uint64(0);
channelizedSignal.sourceSampleEnd = sampleCount;
channelizedSignal.outputSampleCount = sampleCount;
channelizedSignal.durationSec = double(sampleCount) / double(sampleRateHz);
channelizedSignal.decimationFactor = 1;
end

function normalizedChannels = normalizePcm(interleavedChannels)
if isa(interleavedChannels, 'int16')
    normalizedChannels = single(interleavedChannels) / single(32768);
elseif isa(interleavedChannels, 'uint8')
    normalizedChannels = (single(interleavedChannels) - single(128)) / single(128);
elseif isa(interleavedChannels, 'int32')
    normalizedChannels = single(double(interleavedChannels) / 2147483648);
else
    normalizedChannels = single(interleavedChannels);
end
end
