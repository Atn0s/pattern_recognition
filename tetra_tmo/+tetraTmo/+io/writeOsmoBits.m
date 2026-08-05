function report = writeOsmoBits(outputPath, hardDecision)
%WRITEOSMOBITS 写出 Osmocom/tetra-kit 默认的 unpacked bitstream。
%
% hardDecision.bits 是 B×1 logical 空口 bit。输出文件恰有 B 个字节，
% 每个字节保存数值 0 或 1；不使用 ASCII，也不把八个 bit 打包成一字节。

outputDirectory = fileparts(outputPath);
if ~isempty(outputDirectory) && ~isfolder(outputDirectory)
    mkdir(outputDirectory);
end

outputBits = uint8(hardDecision.bits(:));
if any(outputBits > 1)
    error('tetraTmo:io:writeOsmoBits:BitRange', 'Unpacked bit values must be numeric zero or one.');
end

fileId = fopen(outputPath, 'wb');
if fileId < 0
    error('tetraTmo:io:writeOsmoBits:OpenFailed', 'Cannot open the unpacked bitstream output file.');
end
fileCleanup = onCleanup(@() fclose(fileId));
writtenByteCount = fwrite(fileId, outputBits, 'uint8');
if writtenByteCount ~= numel(outputBits)
    error('tetraTmo:io:writeOsmoBits:ShortWrite', 'The unpacked bitstream output file is incomplete.');
end

report.outputPath = outputPath;
report.bitCount = uint64(numel(outputBits));
report.byteCount = uint64(writtenByteCount);
report.format = 'uint8_one_bit_per_byte';
report.valueRange = uint8([0 1]);
clear fileCleanup;
end
