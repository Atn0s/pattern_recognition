function figureHandle = plotRecognitionPreview(identifications, dsdStreams)
%PLOTRECOGNITIONPREVIEW 弹出所有频率候选的制式证据和最终判定。
%
% 热图每行对应一个 PSD 候选，每列对应一个制式探针；分数是证据强度
% 排序值而不是统计概率。下图汇总每个候选的最终状态和 DSD 流就绪情况。

figureHandle = figure('Name', 'WBSR lightweight recognition', 'Color', 'w');
layout = tiledlayout(figureHandle, 2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');

evidenceAxes = nexttile(layout);
if isempty(identifications)
    text(evidenceAxes, 0.5, 0.5, 'No PSD candidate exceeded the threshold', 'HorizontalAlignment', 'center');
    axis(evidenceAxes, 'off');
    finalAxes = nexttile(layout);
    text(finalAxes, 0.5, 0.5, 'No recognition result or DSD stream', 'HorizontalAlignment', 'center');
    axis(finalAxes, 'off');
    drawnow;
    return;
end

candidateCount = numel(identifications);
probeCount = numel(identifications(1).probeResults);
confidenceMatrix = zeros(candidateCount, probeCount);
candidateLabels = cell(candidateCount, 1);
for candidateIndex = 1:candidateCount
    confidenceMatrix(candidateIndex, :) = [identifications(candidateIndex).probeResults.confidence];
    dsdLabel = '';
    if dsdStreams(candidateIndex).ready
        dsdLabel = ' / DSD ready';
    end
    candidateLabels{candidateIndex} = sprintf('#%d  %.6f MHz  %s/%s%s', identifications(candidateIndex).candidateRank, ...
        identifications(candidateIndex).estimatedCarrierRfFrequencyHz / 1e6, identifications(candidateIndex).status, identifications(candidateIndex).standard, dsdLabel);
end

imagesc(evidenceAxes, confidenceMatrix);
clim(evidenceAxes, [0, 1]);
colormap(evidenceAxes, turbo);
colorbar(evidenceAxes);
xticks(evidenceAxes, 1:probeCount);
xticklabels(evidenceAxes, {identifications(1).probeResults.standard});
yticks(evidenceAxes, 1:candidateCount);
yticklabels(evidenceAxes, candidateLabels);
evidenceAxes.TickLabelInterpreter = 'none';
xlabel(evidenceAxes, 'Protocol probe');
ylabel(evidenceAxes, 'PSD candidate');
title(evidenceAxes, 'Probe evidence score (heuristic ranking score, not probability)');

for candidateIndex = 1:candidateCount
    for probeIndex = 1:probeCount
        textColor = 'w';
        if confidenceMatrix(candidateIndex, probeIndex) > 0.65
            textColor = 'k';
        end
        text(evidenceAxes, probeIndex, candidateIndex, sprintf('%.2f', confidenceMatrix(candidateIndex, probeIndex)), ...
            'HorizontalAlignment', 'center', 'Color', textColor);
    end
end

finalAxes = nexttile(layout);
finalConfidence = [identifications.confidence];
finalBars = bar(finalAxes, finalConfidence, 'FaceColor', 'flat');
barColors = repmat([0.45, 0.50, 0.55], candidateCount, 1);
candidateMask = strcmp({identifications.status}, 'candidate');
confirmedMask = strcmp({identifications.status}, 'confirmed');
barColors(candidateMask, :) = repmat([0.95, 0.65, 0.10], nnz(candidateMask), 1);
barColors(confirmedMask, :) = repmat([0.15, 0.65, 0.35], nnz(confirmedMask), 1);
finalBars.CData = barColors;
xticks(finalAxes, 1:candidateCount);
xticklabels(finalAxes, arrayfun(@(item) sprintf('#%d %s', item.candidateRank, item.standard), identifications, 'UniformOutput', false));
finalAxes.TickLabelInterpreter = 'none';
ylim(finalAxes, [0, 1]);
xlabel(finalAxes, 'PSD candidate and final standard');
ylabel(finalAxes, 'Final evidence score');
title(finalAxes, sprintf('Final results: %d confirmed, %d DSD streams ready', nnz(confirmedMask), nnz([dsdStreams.ready])));
grid(finalAxes, 'on');
drawnow;
end
