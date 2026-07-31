function cleanupReport = cleanupCaptureDecodeIntermediates(sequenceDirectory)
%CLEANUPCAPTUREDECODEINTERMEDIATES 删除可由原始DAT重建的批次中间产物。
%
% 该函数只处理sequenceDirectory正下方的固定报告文件、逐包采集报告，
% 以及本流水线创建的decoder_output和decode_reports目录。原始.dat、
% decoded_audio、spectra、最终汇总报告和其他文件均不删除。

cleanupReport.removedFilePaths = cell(0, 1);
cleanupReport.removedDirectoryPaths = cell(0, 1);

intermediateDirectoryNames = {'decoder_output'; 'decode_reports'};
for directoryIndex = 1:numel(intermediateDirectoryNames)
    directoryPath = fullfile(sequenceDirectory, intermediateDirectoryNames{directoryIndex});
    if isfolder(directoryPath)
        rmdir(directoryPath, 's');
        cleanupReport.removedDirectoryPaths{end + 1, 1} = directoryPath;
    end
end

captureReportFiles = dir(fullfile(sequenceDirectory, '*.dat.report.mat'));
for fileIndex = 1:numel(captureReportFiles)
    filePath = fullfile(captureReportFiles(fileIndex).folder, captureReportFiles(fileIndex).name);
    delete(filePath);
    cleanupReport.removedFilePaths{end + 1, 1} = filePath;
end

intermediateFileNames = {'sequence_report.mat'; 'decode_sequence_report.mat'};
for fileIndex = 1:numel(intermediateFileNames)
    filePath = fullfile(sequenceDirectory, intermediateFileNames{fileIndex});
    if isfile(filePath)
        delete(filePath);
        cleanupReport.removedFilePaths{end + 1, 1} = filePath;
    end
end

cleanupReport.removedFileCount = numel(cleanupReport.removedFilePaths);
cleanupReport.removedDirectoryCount = numel(cleanupReport.removedDirectoryPaths);
cleanupReport.completedAt = char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss.SSS'));
end
