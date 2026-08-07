function [channelizedSignals, report] = extractFile(capture, processedSourceSampleCount, candidates, cfg)
%EXTRACTPSDCANDIDATESFILE 一次读取源文件，同时提取所有 PSD 频率候选。
%
% candidates 是按功率排序的频带结构数组。channelizedSignals 与它逐项
% 对应，每个元素保存该候选完整时间范围的 complex single 窄带 IQ。

candidateCount = numel(candidates);
if candidateCount == 0
    channelizedSignals = repmat(emptyChannelizedSignal(), 0, 1);
    report.candidateCount = 0;
    report.inputPassCount = 0;
    report.candidateReports = repmat(struct(), 0, 1);
    report.candidateProcessingElapsedSec = zeros(0, 1);
    report.elapsedSec = 0;
    return;
end

% 每个候选拥有独立 NCO、滤波器状态和跨 Chunk IQ。源文件只读取一次，
% 因而候选数量增加不会重复 I/O 或重新计算宽带 PSD。
ddcStates = cell(candidateCount, 1);
outputIqByCandidate = cell(candidateCount, 1);
writtenOutputSampleCount = zeros(candidateCount, 1);
candidateProcessingElapsedSec = zeros(candidateCount, 1);
for candidateIndex = 1:candidateCount
    ddcStates{candidateIndex} = sigproc.extraction.directDdcInit(capture, candidates(candidateIndex), cfg.ddc);
    expectedOutputSampleCount = floor(double(processedSourceSampleCount) / ddcStates{candidateIndex}.decimationFactor);
    outputIqByCandidate{candidateIndex} = complex(single(zeros(expectedOutputSampleCount, 1)));
end

fileSource = sigproc.io.fileSourceInit(capture, cfg.io, processedSourceSampleCount);
closeFileWhenDone = onCleanup(@() sigproc.io.fileSourceClose(fileSource));
totalTimer = tic;
nextProgressPercent = 10;
sourceEnded = false;

while ~sourceEnded
    [fileSource, iqChunk, sourceEnded] = sigproc.io.fileSourceRead(fileSource);
    if isempty(iqChunk)
        continue;
    end

    for candidateIndex = 1:candidateCount
        candidateTimer = tic;
        [ddcStates{candidateIndex}, channelizedChunk] = sigproc.extraction.directDdcFeed(ddcStates{candidateIndex}, iqChunk);
        candidateProcessingElapsedSec(candidateIndex) = candidateProcessingElapsedSec(candidateIndex) + toc(candidateTimer);

        newOutputSampleCount = numel(channelizedChunk.iq);
        outputIndices = writtenOutputSampleCount(candidateIndex) + (1:newOutputSampleCount);
        outputIqByCandidate{candidateIndex}(outputIndices) = channelizedChunk.iq;
        writtenOutputSampleCount(candidateIndex) = writtenOutputSampleCount(candidateIndex) + newOutputSampleCount;
    end

    if cfg.runtime.printProgress
        nextProgressPercent = printProgress(iqChunk.sourceSampleEnd, processedSourceSampleCount, candidateCount, nextProgressPercent);
    end
end

channelizedSignalCells = cell(candidateCount, 1);
ddcReportCells = cell(candidateCount, 1);
for candidateIndex = 1:candidateCount
    candidateTimer = tic;
    [~, channelizedTail, ddcReport] = sigproc.extraction.directDdcFlush(ddcStates{candidateIndex});
    candidateProcessingElapsedSec(candidateIndex) = candidateProcessingElapsedSec(candidateIndex) + toc(candidateTimer);

    tailOutputSampleCount = numel(channelizedTail.iq);
    tailOutputIndices = writtenOutputSampleCount(candidateIndex) + (1:tailOutputSampleCount);
    outputIqByCandidate{candidateIndex}(tailOutputIndices) = channelizedTail.iq;
    writtenOutputSampleCount(candidateIndex) = writtenOutputSampleCount(candidateIndex) + tailOutputSampleCount;
    outputIq = outputIqByCandidate{candidateIndex}(1:writtenOutputSampleCount(candidateIndex));

    channelizedSignalCells{candidateIndex} = makeChannelizedSignal(outputIq, candidates(candidateIndex), ddcReport);
    ddcReportCells{candidateIndex} = ddcReport;
end

channelizedSignals = vertcat(channelizedSignalCells{:});
report.candidateCount = candidateCount;
report.inputPassCount = 1;
report.candidateReports = vertcat(ddcReportCells{:});
report.candidateProcessingElapsedSec = candidateProcessingElapsedSec;
report.elapsedSec = toc(totalTimer);
end

function signal = makeChannelizedSignal(outputIq, candidate, ddcReport)
% 候选排名和检测功率随 IQ 一起传递，后续结果不再依赖数组隐式顺序。
signal.candidateRank = candidate.rank;
signal.candidatePowerAboveFloorDb = candidate.powerAboveFloorDb;
signal.candidatePeakPowerDb = candidate.peakPowerDb;
signal.iq = outputIq;
signal.sampleRateHz = ddcReport.outputSampleRateHz;
signal.centerRfFrequencyHz = candidate.centerRfFrequencyHz;
signal.channelBandwidthHz = ddcReport.channelBandwidthHz;
signal.estimatedBandwidthHz = candidate.estimatedBandwidthHz;
signal.sourceSampleStart = uint64(0);
signal.sourceSampleEnd = ddcReport.processedSourceSampleCount;
signal.outputSampleCount = ddcReport.outputSampleCount;
signal.durationSec = double(ddcReport.outputSampleCount) / ddcReport.outputSampleRateHz;
signal.decimationFactor = ddcReport.decimationFactor;
end

function signal = emptyChannelizedSignal()
signal.candidateRank = 0;
signal.candidatePowerAboveFloorDb = NaN;
signal.candidatePeakPowerDb = NaN;
signal.iq = complex(single(zeros(0, 1)));
signal.sampleRateHz = 0;
signal.centerRfFrequencyHz = NaN;
signal.channelBandwidthHz = 0;
signal.estimatedBandwidthHz = NaN;
signal.sourceSampleStart = uint64(0);
signal.sourceSampleEnd = uint64(0);
signal.outputSampleCount = uint64(0);
signal.durationSec = 0;
signal.decimationFactor = 0;
end

function nextProgressPercent = printProgress(sourceSampleEnd, processedSourceSampleCount, candidateCount, nextProgressPercent)
processedPercent = floor(100 * double(sourceSampleEnd) / double(processedSourceSampleCount));
while processedPercent >= nextProgressPercent
    fprintf('Direct DDC x%d: %3d%%\n', candidateCount, nextProgressPercent);
    nextProgressPercent = nextProgressPercent + 10;
end
end
