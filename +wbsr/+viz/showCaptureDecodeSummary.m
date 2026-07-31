function displayResult = showCaptureDecodeSummary(presentationReport)
%SHOWCAPTUREDECODESUMMARY 显示批次汇总表和每个采集包的宽带频谱。
%
% MATLAB Desktop使用原生汇总表。VS Code等Linux非Desktop进程使用
% Zenity HTML汇总表；两种环境的逐包频谱都使用MATLAB原生Figure。

displayResult.mode = 'unavailable';
displayResult.windowOpened = false;
displayResult.summaryWindowCount = 0;
displayResult.spectrumWindowCount = 0;
displayResult.exitCode = NaN;
displayResult.message = '';

packageSpectra = availablePackageSpectra(presentationReport);
if usejava('desktop')
    wbsr.viz.plotCaptureDecodeSummary(presentationReport);
    for spectrumIndex = 1:numel(packageSpectra)
        wbsr.viz.plotCapturePackageSpectrum(packageSpectra(spectrumIndex), 'on');
    end
    displayResult.mode = 'matlab_figures';
    displayResult.windowOpened = true;
    displayResult.summaryWindowCount = 1;
    displayResult.spectrumWindowCount = numel(packageSpectra);
    displayResult.exitCode = 0;
    return;
end

hasLinuxGraphicalSession = isunix && ~ismac && ...
    (~isempty(getenv('DISPLAY')) || ~isempty(getenv('WAYLAND_DISPLAY')));
if ~hasLinuxGraphicalSession
    displayResult.message = '当前MATLAB进程没有可用的图形会话，汇总结果仅保存到最终报告。';
    warning('wbsr:viz:showCaptureDecodeSummary:GraphicalSessionUnavailable', ...
        '%s', displayResult.message);
    return;
end

[zenityLookupExitCode, zenityPath] = system('command -v zenity');
zenityPath = strtrim(zenityPath);
if zenityLookupExitCode ~= 0 || isempty(zenityPath)
    displayResult.message = '当前Linux图形会话没有安装Zenity，无法创建批次结果窗口。';
    warning('wbsr:viz:showCaptureDecodeSummary:ZenityUnavailable', ...
        '%s', displayResult.message);
    return;
end

for spectrumIndex = 1:numel(packageSpectra)
    spectrumFigure = wbsr.viz.plotCapturePackageSpectrum( ...
        packageSpectra(spectrumIndex), 'on');
    displayResult.spectrumWindowCount = ...
        displayResult.spectrumWindowCount + isgraphics(spectrumFigure);
end

temporaryHtmlPath = [tempname '.html'];
deleteTemporaryHtml = onCleanup(@() deleteIfPresent(temporaryHtmlPath));
writeSummaryHtml(temporaryHtmlPath, presentationReport);

% MATLAB自带的旧版libstdc++与系统Zenity依赖的WebKitGTK不兼容，只为
% 弹窗子进程移除库路径，使动态链接器恢复使用系统运行库。
zenityCommand = sprintf([ ...
    'env -u LD_LIBRARY_PATH "%s" --text-info --html ', ...
    '--title="WBSR 采集识别与语音解码结果" ', ...
    '--filename="%s" --width=1700 --height=760 --ok-label="关闭"'], ...
    zenityPath, temporaryHtmlPath);
[zenityExitCode, zenityOutput] = system(zenityCommand);

displayResult.mode = 'zenity_html_with_matlab_spectra';
displayResult.exitCode = zenityExitCode;
displayResult.message = strtrim(zenityOutput);
benignWebKitWarning = contains(displayResult.message, ...
    'webkit_settings_set_enable_private_browsing is deprecated') && ...
    ~any(contains(displayResult.message, {'GLIBCXX', 'cannot open display', ...
    'error while loading shared libraries'}));
normalZenityExit = zenityExitCode == 0 || zenityExitCode == 1;
displayResult.windowOpened = normalZenityExit && ...
    (isempty(displayResult.message) || benignWebKitWarning);
if displayResult.windowOpened
    displayResult.summaryWindowCount = 1;
    if benignWebKitWarning
        displayResult.message = '';
    end
else
    warning('wbsr:viz:showCaptureDecodeSummary:ZenityFailed', ...
        'Zenity result windows failed: %s', displayResult.message);
end
clear deleteTemporaryHtml;
end

function packageSpectra = availablePackageSpectra(presentationReport)
if ~isfield(presentationReport, 'packageSpectra')
    packageSpectra = repmat(wbsr.pipeline.emptyCapturePackageSpectrum(), 0, 1);
    return;
end

readyMask = strcmp({presentationReport.packageSpectra.status}, 'ready');
packageSpectra = presentationReport.packageSpectra(readyMask);
end

function writeSummaryHtml(temporaryHtmlPath, presentationReport)
fileId = fopen(temporaryHtmlPath, 'w', 'n', 'UTF-8');
closeFileWhenDone = onCleanup(@() fclose(fileId));
writeHtmlStart(fileId, 'WBSR 采集识别与语音解码结果');

fprintf(fileId, '%s\n', '<h1>采集识别与语音解码结果</h1>');
fprintf(fileId, '%s\n', '<div class="metrics">');
writeMetric(fileId, '处理包数', presentationReport.processedPackageCount);
writeMetric(fileId, '处理失败包', presentationReport.failedPackageCount);
writeMetric(fileId, '过门限信号', presentationReport.thresholdSignalCount);
writeMetric(fileId, '制式确认', presentationReport.confirmedSignalCount);
writeMetric(fileId, '语音解码完成', presentationReport.decodedVoiceCount);
fprintf(fileId, '%s\n', '</div>');
fprintf(fileId, '<p><strong>检测门限：</strong>高出底噪 %.2f dB</p>\n', ...
    presentationReport.minimumPowerAboveFloorDb);
fprintf(fileId, '<p><strong>语音目录：</strong><code>%s</code></p>\n', ...
    escapeHtml(presentationReport.audioDirectory));

fprintf(fileId, '%s\n', '<div class="table-wrap"><table>');
fprintf(fileId, '%s\n', ['<thead><tr>', ...
    '<th>包号</th><th>信号号</th><th>最终标记</th>', ...
    '<th>高出底噪<br>(dB)</th><th>高出门限<br>(dB)</th>', ...
    '<th>载频RF<br>(MHz)</th><th>带宽<br>(kHz)</th>', ...
    '<th>制式</th><th>业务</th><th>同步类型</th>', ...
    '<th>同步分数</th><th>同步误码</th><th>校验错误</th>', ...
    '<th>解码状态</th><th>语音文件</th><th>结果说明</th>', ...
    '</tr></thead><tbody>']);

for signalIndex = 1:numel(presentationReport.signalResults)
    signalResult = presentationReport.signalResults(signalIndex);
    fprintf(fileId, '<tr class="%s">', resultCssClass(signalResult));
    writeNumberCell(fileId, '%d', signalResult.packageIndex);
    writeNumberCell(fileId, '%d', signalResult.candidateRank);
    fprintf(fileId, '<td><span class="badge">%s</span></td>', ...
        escapeHtml(signalResult.resultLabel));
    writeNumberCell(fileId, '%.2f', signalResult.candidatePowerAboveFloorDb);
    writeNumberCell(fileId, '%.2f', signalResult.powerAboveThresholdDb);
    writeNumberCell(fileId, '%.6f', signalResult.carrierRfFrequencyHz / 1e6);
    writeNumberCell(fileId, '%.2f', signalResult.estimatedBandwidthHz / 1e3);
    writeTextCell(fileId, signalResult.standard, 'center');
    writeTextCell(fileId, signalResult.trafficType, 'center');
    writeTextCell(fileId, signalResult.syncType, 'center');
    writeNumberCell(fileId, '%.4f', signalResult.syncScore);
    writeNumberCell(fileId, '%.0f', signalResult.syncBitErrors);
    writeNumberCell(fileId, '%.0f', signalResult.validationErrorCount);
    writeTextCell(fileId, signalResult.decoderStatus, 'center');
    writeTextCell(fileId, signalResult.decodedAudioFileName, 'file');
    writeTextCell(fileId, resultReason(signalResult), 'reason');
    fprintf(fileId, '%s\n', '</tr>');
end

fprintf(fileId, '%s\n', '</tbody></table></div>');
writeHtmlEnd(fileId);
clear closeFileWhenDone;
end

function writeHtmlStart(fileId, titleText)
fprintf(fileId, '%s\n', '<!doctype html><html><head><meta charset="utf-8">');
fprintf(fileId, '<title>%s</title>\n', escapeHtml(titleText));
fprintf(fileId, '%s\n', ['<style>', ...
    'html,body{margin:0;background:#f4f6f8;color:#17202a;', ...
    'font-family:"Noto Sans CJK SC","Microsoft YaHei",sans-serif;}', ...
    'body{padding:20px;}h1{font-size:24px;margin:0 0 14px;}', ...
    'p{margin:8px 0 14px;}code{font-family:monospace;word-break:break-all;}', ...
    '.metrics{display:flex;gap:10px;flex-wrap:wrap;margin:0 0 16px;}', ...
    '.metric{background:white;border:1px solid #d5dbe1;border-radius:6px;', ...
    'padding:8px 14px;min-width:110px;}', ...
    '.metric-label{color:#5d6d7e;font-size:12px;}', ...
    '.metric-value{font-size:20px;font-weight:700;margin-top:2px;}', ...
    '.table-wrap{background:white;border:1px solid #ccd3da;', ...
    'max-height:610px;overflow:auto;}', ...
    'table{border-collapse:separate;border-spacing:0;min-width:100%;font-size:13px;}', ...
    'th,td{padding:7px 9px;border-right:1px solid #dfe4e8;', ...
    'border-bottom:1px solid #dfe4e8;vertical-align:middle;}', ...
    'th{position:sticky;top:0;background:#eaf0f6;text-align:center;', ...
    'white-space:nowrap;z-index:1;}', ...
    'td.num{text-align:right;font-family:"DejaVu Sans Mono",monospace;', ...
    'font-variant-numeric:tabular-nums;white-space:nowrap;}', ...
    'td.center{text-align:center;white-space:nowrap;}', ...
    'td.file{max-width:300px;word-break:break-all;}', ...
    'td.reason{min-width:240px;word-break:break-word;}', ...
    'tr:nth-child(even){background:#f8fafb;}', ...
    'tr.voice{background:#e9f8ee;}', ...
    'tr.confirmed{background:#fff7df;}', ...
    '.badge{font-weight:700;white-space:nowrap;}', ...
    '</style></head><body>']);
end

function writeHtmlEnd(fileId)
fprintf(fileId, '%s\n', '</body></html>');
end

function writeMetric(fileId, label, value)
fprintf(fileId, ['<div class="metric"><div class="metric-label">%s</div>', ...
    '<div class="metric-value">%d</div></div>\n'], escapeHtml(label), value);
end

function writeNumberCell(fileId, numberFormat, value)
if isfinite(value)
    valueText = sprintf(numberFormat, value);
else
    valueText = '—';
end
fprintf(fileId, '<td class="num">%s</td>', valueText);
end

function writeTextCell(fileId, valueText, cssClass)
if isempty(valueText)
    valueText = '—';
end
fprintf(fileId, '<td class="%s">%s</td>', cssClass, escapeHtml(valueText));
end

function cssClass = resultCssClass(signalResult)
if signalResult.voiceDecoded
    cssClass = 'voice';
elseif signalResult.validationPassed
    cssClass = 'confirmed';
else
    cssClass = 'threshold';
end
end

function reason = resultReason(signalResult)
reason = signalResult.recognitionReason;
if ~isempty(signalResult.decoderReason)
    reason = [reason ' | ' signalResult.decoderReason];
end
end

function escapedText = escapeHtml(text)
escapedText = char(text);
escapedText = strrep(escapedText, '&', '&amp;');
escapedText = strrep(escapedText, '<', '&lt;');
escapedText = strrep(escapedText, '>', '&gt;');
escapedText = strrep(escapedText, '"', '&quot;');
escapedText = strrep(escapedText, '''', '&#39;');
end

function deleteIfPresent(filePath)
if isfile(filePath)
    delete(filePath);
end
end
