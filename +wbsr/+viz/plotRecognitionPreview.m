function figureHandle = plotRecognitionPreview(identifications, decoderStreams)
%PLOTRECOGNITIONPREVIEW 弹出所有候选的信道参数和当前处理状态。
%
% 每行对应一个PSD候选。sync score只属于最终通过验证的同步模板，
% 不参与跨制式排名；最终状态由硬同步和最短协议字段验证决定。

figureHandle = figure('Name', 'WBSR protocol recognition', 'Color', 'w', 'Position', [80, 180, 1500, 420]);
if isempty(identifications)
    uicontrol(figureHandle, 'Style', 'text', 'String', 'No PSD candidate exceeded the threshold', 'Units', 'normalized', 'Position', [0.1, 0.42, 0.8, 0.12], 'BackgroundColor', 'w', 'FontSize', 12);
    drawnow;
    return;
end

candidateCount = numel(identifications);
tableData = cell(candidateCount, 13);
for candidateIndex = 1:candidateCount
    identification = identifications(candidateIndex);
    tableData(candidateIndex, :) = {identification.candidateRank, identification.candidatePowerAboveFloorDb, ...
        identification.estimatedCarrierRfFrequencyHz / 1e6, identification.refinedEstimatedBandwidthHz / 1e3, ...
        identification.status, identification.standard, identification.trafficType, identification.syncType, ...
        identification.syncScore, identification.syncBitErrors, identification.validationErrorCount, ...
        decoderStreams(candidateIndex).ready, identification.reason};
end

dmrCount = nnz(strcmp({identifications.standard}, 'DMR'));
p25Count = nnz(strcmp({identifications.standard}, 'P25_PHASE1'));
dpmrCount = nnz(strcmp({identifications.standard}, 'dPMR'));
nxdnCount = nnz(strcmp({identifications.standard}, 'NXDN96'));
tetraDmoCount = nnz(strcmp({identifications.standard}, 'TETRA_DMO'));
tetraTmoCount = nnz(strcmp({identifications.standard}, 'TETRA_TMO'));
summaryText = sprintf('%d candidates | DMR %d | P25 %d | dPMR %d | NXDN96 %d | TETRA DMO %d | TMO %d | input ready %d', ...
    candidateCount, dmrCount, p25Count, dpmrCount, nxdnCount, tetraDmoCount, tetraTmoCount, nnz([decoderStreams.ready]));
uicontrol(figureHandle, 'Style', 'text', 'String', summaryText, 'Units', 'normalized', 'Position', [0.02, 0.90, 0.96, 0.07], 'BackgroundColor', 'w', 'FontSize', 11, 'HorizontalAlignment', 'left');
columnNames = {'Rank', 'Power/floor (dB)', 'Carrier RF (MHz)', 'Bandwidth (kHz)', 'Status', 'Standard', 'Traffic', 'Sync type', 'Sync score', 'Sync errors', 'Validation errors', 'Input ready', 'Reason'};
columnWidths = {45, 95, 115, 105, 80, 85, 85, 125, 80, 75, 90, 70, 250};
uitable(figureHandle, 'Data', tableData, 'ColumnName', columnNames, 'ColumnWidth', columnWidths, 'RowName', [], 'Units', 'normalized', 'Position', [0.02, 0.05, 0.96, 0.84]);
drawnow;
end
