function inputWavPath = writeInputWav(stream, outputDirectory)
%WRITEINPUTWAV 将一条 DSD PCM 内存流写成 48 kHz 单声道 16-bit WAV。
%
% stream.samples 是有符号 int16 鉴频样点，不是解码后的人声。文件名
% 保留候选排名、绝对 RF 频率和制式，便于与 DSD-Neo 输出逐项对应。

if ~isfolder(outputDirectory)
    mkdir(outputDirectory);
end

fileName = sprintf('candidate_%02d_%.0fHz_%s_input.wav', stream.candidateRank, stream.centerRfFrequencyHz, stream.standard);
inputWavPath = fullfile(outputDirectory, fileName);

% audiowrite 的浮点输入使用 [-1, 1] 坐标；除以 32768 只改变 MATLAB
% 表示方式，写出的文件仍是 DSD-Neo 要求的原始 16-bit PCM 量化。
audio = double(stream.samples) / 32768;
audiowrite(inputWavPath, audio, stream.sampleRateHz, 'BitsPerSample', 16);
end
