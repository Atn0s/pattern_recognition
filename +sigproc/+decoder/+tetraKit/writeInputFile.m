function report = writeInputFile(outputPath, stream)
%WRITEUNPACKEDHARDBITS 写出 tetra-kit 默认读取的 unpacked hard bits。
%
% stream.bits 是 B×1 logical 空口 bit。文件恰有 B Bytes，每字节保存
% 数值 0 或 1；它不是 ASCII，也没有把八个 bit 打包成一个字节。

outputDirectory = fileparts(outputPath);
if ~isempty(outputDirectory) && ~isfolder(outputDirectory)
    mkdir(outputDirectory);
end

outputBits = uint8(stream.bits(:));
fileId = fopen(outputPath, 'wb');
if fileId < 0
    error('sigproc:decoder:tetraKit:writeInputFile:OpenFailed', ...
        'Cannot open the unpacked hard-bit output file.');
end
fileCleanup = onCleanup(@() fclose(fileId));
writtenByteCount = fwrite(fileId, outputBits, 'uint8');
if writtenByteCount ~= numel(outputBits)
    error('sigproc:decoder:tetraKit:writeInputFile:ShortWrite', ...
        'The unpacked hard-bit output file is incomplete.');
end

report.outputPath = outputPath;
report.bitCount = uint64(numel(outputBits));
report.byteCount = uint64(writtenByteCount);
report.format = stream.externalBitFormat;
report.valueRange = uint8([0 1]);
clear fileCleanup;
end
