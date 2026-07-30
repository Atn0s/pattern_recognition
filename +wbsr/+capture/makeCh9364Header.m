function headerBytes = makeCh9364Header(headerTemplatePath, payloadBytes, sampleRateHz, analogBandwidthHz, centerFrequencyHz)
%MAKECH9364HEADER 由旧采集模板生成一个完整的112字节CH9364文件头。
%
% payloadBytes是不含文件头的交织I/Q字节数。sampleRateHz和
% analogBandwidthHz使用Hz；centerFrequencyHz使用绝对RF Hz。

template = load(headerTemplatePath);
headerBytes = template.version(:);
fileBytes = uint64(numel(headerBytes)) + uint64(payloadBytes);

% 这些偏移来自旧creatEngineFile.m。预先写入最终长度后仍使用.part文件名，
% 只有payload完整落盘后才改名为可供分析的.dat。
headerBytes(9:16) = typecast(fileBytes, 'uint8');
headerBytes(49:52) = typecast(uint32(sampleRateHz), 'uint8');
headerBytes(53:56) = typecast(uint32(analogBandwidthHz), 'uint8');
headerBytes(57:60) = typecast(uint32(round(centerFrequencyHz / 1e3)), 'uint8');
end
