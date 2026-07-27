function figureHandles = plotPsdDdcPreview(capture, frequencySearch, channelizedSignal, displayConfig)
%PLOTPSDDDCPREVIEW 弹出全部 PSD 候选和一个详细候选的窄带时间预览。

widebandFigure = figure('Name', 'WBSR fast frequency search', 'Color', 'w');
widebandAxes = axes(widebandFigure);
hold(widebandAxes, 'on');
plot(widebandAxes, frequencySearch.rfFrequencyHz / 1e6, frequencySearch.averagePowerDb, 'Color', [0.10, 0.35, 0.75], 'DisplayName', 'Whole-file average PSD');
yline(widebandAxes, frequencySearch.searchFloorDb, '--', 'Search floor', 'Color', [0.35, 0.35, 0.35], 'DisplayName', 'Median floor');
yline(widebandAxes, frequencySearch.detectionThresholdDb, '--', 'Detection threshold', 'Color', [0.85, 0.25, 0.15], 'DisplayName', 'Detection threshold');

for candidateIndex = 1:frequencySearch.candidateCount
    candidate = frequencySearch.candidates(candidateIndex);
    markerColor = [0.85, 0.25, 0.15];
    markerSize = 6;
    if candidate.rank == frequencySearch.selectedCandidateRank
        markerColor = [0.95, 0.65, 0.05];
        markerSize = 10;
    end
    plot(widebandAxes, candidate.peakRfFrequencyHz / 1e6, candidate.peakPowerDb, 'o', 'MarkerFaceColor', markerColor, 'MarkerEdgeColor', 'k', 'MarkerSize', markerSize, 'HandleVisibility', 'off');
    text(widebandAxes, candidate.peakRfFrequencyHz / 1e6, candidate.peakPowerDb, sprintf('  #%d', candidate.rank), 'VerticalAlignment', 'bottom');
end

validHalfBandwidthHz = capture.analogBandwidthHz / 2;
xlim(widebandAxes, (capture.centerFrequencyHz + [-validHalfBandwidthHz, validHalfBandwidthHz]) / 1e6);
xlabel(widebandAxes, 'RF frequency (MHz)');
ylabel(widebandAxes, 'Average PSD (dBFS/Hz)');
title(widebandAxes, sprintf('Whole-file frequency search: %d candidates, detail preview rank %d', frequencySearch.candidateCount, frequencySearch.selectedCandidateRank));
grid(widebandAxes, 'on');
legend(widebandAxes, 'Location', 'best');
hold(widebandAxes, 'off');
figureHandles = widebandFigure;

if isempty(channelizedSignal.iq)
    drawnow;
    return;
end

narrowbandFigure = figure('Name', 'WBSR Direct DDC output', 'Color', 'w');
layout = tiledlayout(narrowbandFigure, 2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');

% 1 ms 移动功率保留 DMR 时隙轮廓，同时抑制逐样点调制起伏。绘图最多
% 取 5000 点，不改变返回给后续识别的完整窄带 IQ。
powerWindowSamples = max(1, round(channelizedSignal.sampleRateHz * 1e-3));
powerEnvelopeLinear = movmean(abs(channelizedSignal.iq).^2, powerWindowSamples);
powerEnvelopeDb = pow2db(max(powerEnvelopeLinear, realmin('single')));
displaySampleIndices = unique(round(linspace(1, numel(channelizedSignal.iq), min(5000, numel(channelizedSignal.iq)))));
displayTimeSec = (displaySampleIndices - 1) / channelizedSignal.sampleRateHz;

powerAxes = nexttile(layout);
plot(powerAxes, displayTimeSec, powerEnvelopeDb(displaySampleIndices), 'Color', [0.10, 0.35, 0.75]);
xlabel(powerAxes, 'Time (s)');
ylabel(powerAxes, '1 ms power (dBFS)');
title(powerAxes, sprintf('Detail preview candidate: %.6f MHz, output %.3f kS/s', channelizedSignal.centerRfFrequencyHz / 1e6, channelizedSignal.sampleRateHz / 1e3));
grid(powerAxes, 'on');

% 窄带时频图只在已经降到约 96 kS/s 的候选上计算，因此可以保留完整
% 时间序列并用较高频率分辨率观察是否成功居中、滤波和降采样。
nfft = min(1024, 2 ^ floor(log2(numel(channelizedSignal.iq))));
analysisWindow = single(hann(nfft, 'periodic'));
overlapSamples = round(0.75 * nfft);
[~, frequencyOffsetHz, timeSec, powerLinear] = spectrogram(channelizedSignal.iq, analysisWindow, overlapSamples, nfft, channelizedSignal.sampleRateHz, 'centered', 'psd');
powerDb = pow2db(max(powerLinear, realmin('single')));
typicalPowerDb = median(powerDb(:));
colorRangeLowerDb = typicalPowerDb - displayConfig.typicalPowerColorPosition * displayConfig.powerRangeDb;
colorLimitsDb = [colorRangeLowerDb, colorRangeLowerDb + displayConfig.powerRangeDb];

spectrumAxes = nexttile(layout);
imagesc(spectrumAxes, timeSec, (channelizedSignal.centerRfFrequencyHz + frequencyOffsetHz) / 1e6, powerDb);
axis(spectrumAxes, 'xy');
clim(spectrumAxes, colorLimitsDb);
colormap(spectrumAxes, turbo);
colorbar(spectrumAxes);
xlabel(spectrumAxes, 'Time (s)');
ylabel(spectrumAxes, 'RF frequency (MHz)');
title(spectrumAxes, sprintf('Direct DDC spectrogram: %.1f kHz passband, decimation %d', channelizedSignal.channelBandwidthHz / 1e3, channelizedSignal.decimationFactor));
linkaxes([powerAxes, spectrumAxes], 'x');
drawnow;

figureHandles = [figureHandles; narrowbandFigure];
end
