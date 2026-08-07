function report = scoreTrainingSequences(bits, maximumTrainingBitErrors)
%SCORETRAININGSEQUENCES 统计 TMO 下行训练序列的 hard-bit 匹配质量。
%
% bits 是 Bx1 logical 空口 bit。minimumBitErrors 是任意滑动位置的最小
% Hamming 距离；exactMatchCount 用于排除短 normal sequence 偶然匹配。

sequences = sigproc.recognition.tetra_tmo.trainingSequences();
report.sync = scoreOneSequence(bits, sequences.sync, maximumTrainingBitErrors);
report.normal1 = scoreOneSequence(bits, sequences.normal1, maximumTrainingBitErrors);
report.normal2 = scoreOneSequence(bits, sequences.normal2, maximumTrainingBitErrors);
report.normal3 = scoreOneSequence(bits, sequences.normal3, maximumTrainingBitErrors);
report.normalExactMatchCount = report.normal1.exactMatchCount + report.normal2.exactMatchCount + report.normal3.exactMatchCount;
end

function sequenceReport = scoreOneSequence(bits, templateBits, maximumTrainingBitErrors)
if numel(bits) < numel(templateBits)
    sequenceReport.minimumBitErrors = inf;
    sequenceReport.exactMatchCount = 0;
    sequenceReport.withinThresholdCount = 0;
    return;
end

bitValues = double(bits(:));
templateValues = double(templateBits(:));
templateBitCount = numel(templateValues);

% 该卷积形式同时计算全部滑动窗口的 Hamming 距离，避免为长录音
% 建立 BxN 显式窗口矩阵。
windowOneCount = conv(bitValues, ones(templateBitCount, 1), 'valid');
matchedOneCount = conv(bitValues, flipud(templateValues), 'valid');
bitErrors = round(windowOneCount + sum(templateValues) - 2 * matchedOneCount);

sequenceReport.minimumBitErrors = min(bitErrors);
sequenceReport.exactMatchCount = nnz(bitErrors == 0);
sequenceReport.withinThresholdCount = nnz(bitErrors <= maximumTrainingBitErrors);
end
