function frontend = fskDiscriminator(iq, inputSampleRateHz, frequencyOffsetHz, cutoffHz, nominalDeviationHz)
%FSKDISCRIMINATOR 生成可供多个 4FSK 同步探针共用的鉴频波形。
%
% 因果 FIR、相邻 IQ 鉴频和一阶 DC blocker 都可直接改写成有状态的
% feed 接口；这里虽然一次输入离线向量，没有使用只能前后遍历的 filtfilt。

outputSampleRateHz = 48e3;
[resampleUp, resampleDown] = rationalRate(outputSampleRateHz, inputSampleRateHz);
if resampleUp == resampleDown
    resampledIq = double(iq(:));
else
    resampledIq = resample(double(iq(:)), resampleUp, resampleDown);
end

sampleIndex = (0:numel(resampledIq) - 1).';
frequencyCorrectedIq = resampledIq .* exp(-1j * 2 * pi * frequencyOffsetHz * sampleIndex / outputSampleRateHz);

filterTapCount = 151;
lowpassTaps = fir1(filterTapCount - 1, cutoffHz / (outputSampleRateHz / 2));
filteredIq = filter(lowpassTaps, 1, frequencyCorrectedIq);
frequencyDeviationHz = [0; angle(filteredIq(2:end) .* conj(filteredIq(1:end - 1)))] * outputSampleRateHz / (2 * pi);

% 5 Hz DC blocker 清除剩余中心误差，又不会改变 2.4/4.8 ksym/s 的
% 同步结构。该递推式后续可以原样保留状态并按 Chunk 处理。
dcBlockerPole = exp(-2 * pi * 5 / outputSampleRateHz);
frequencyDeviationHz = filter([1, -1], [1, -dcBlockerPole], frequencyDeviationHz);

frontend.sampleRateHz = outputSampleRateHz;
frontend.frequencyDeviationHz = frequencyDeviationHz;
frontend.normalizedLevels = 3 * frequencyDeviationHz / nominalDeviationHz;
frontend.resampleUp = resampleUp;
frontend.resampleDown = resampleDown;
frontend.filterTapCount = filterTapCount;
frontend.cutoffHz = cutoffHz;
frontend.nominalDeviationHz = nominalDeviationHz;
end

function [up, down] = rationalRate(outputSampleRateHz, inputSampleRateHz)
up = round(outputSampleRateHz);
down = round(inputSampleRateHz);
commonFactor = gcd(up, down);
up = up / commonFactor;
down = down / commonFactor;
end
