function inspection = inspectDecodedWav(decodedWavPath)
%INSPECTDECODEDWAV 检查外部 DSD 后端是否写出了非零语音样点。
%
% sampleCount 与 audioinfo.TotalSamples 一致，表示每个声道的时间样点数。
% 按一秒一批扫描可避免长录制的解码语音被一次性读入内存。

decodedAudioInfo = audioinfo(decodedWavPath);
inspection.sampleRateHz = decodedAudioInfo.SampleRate;
inspection.sampleCount = uint64(decodedAudioInfo.TotalSamples);
inspection.channelCount = decodedAudioInfo.NumChannels;
inspection.hasNonzeroSamples = false;

scanChunkSamples = max(1, round(decodedAudioInfo.SampleRate));
for firstSampleIndex = 1:scanChunkSamples:decodedAudioInfo.TotalSamples
    lastSampleIndex = min(decodedAudioInfo.TotalSamples, firstSampleIndex + scanChunkSamples - 1);
    decodedSamples = audioread(decodedWavPath, [firstSampleIndex, lastSampleIndex], 'native');
    if any(decodedSamples(:) ~= 0)
        inspection.hasNonzeroSamples = true;
        break;
    end
end
end
