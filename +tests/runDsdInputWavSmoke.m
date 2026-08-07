function result = runDsdInputWavSmoke()
%RUNDSDINPUTWAVSMOKE 验证 DSD 内存流写出的 WAV 物理格式。
%
% 该测试不启动外部DSD后端，只确认FME输入适配边界是
% 48 kHz、单声道、16-bit PCM，避免外部程序路径影响普通算法回归。

outputDirectory = tempname;
mkdir(outputDirectory);

stream.candidateRank = 2;
stream.standard = 'DMR';
stream.centerRfFrequencyHz = 432.234110e6;
stream.sampleRateHz = 48e3;
stream.samples = int16(repmat([-24000; -8000; 8000; 24000], 120, 1));

inputWavPath = sigproc.decoder.dsd.writeInputWav(stream, outputDirectory);
wavInfo = audioinfo(inputWavPath);
[readSamples, readSampleRateHz] = audioread(inputWavPath, 'native');

assert(wavInfo.SampleRate == 48e3);
assert(wavInfo.NumChannels == 1);
assert(wavInfo.BitsPerSample == 16);
assert(wavInfo.TotalSamples == numel(stream.samples));
assert(readSampleRateHz == stream.sampleRateHz);
assert(isa(readSamples, 'int16'));

result.passed = true;
result.inputWavPath = inputWavPath;
result.sampleCount = wavInfo.TotalSamples;
end
